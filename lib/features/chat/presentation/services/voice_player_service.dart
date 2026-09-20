import 'dart:async';

import 'package:just_audio/just_audio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../../core/constants/storage_keys.dart';

class VoicePlayerService {
  VoicePlayerService._();
  static final VoicePlayerService instance = VoicePlayerService._();

  final AudioPlayer _player = AudioPlayer();
  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  String? _currentSource;

  Stream<Duration> get positionStream => _player.positionStream;
  Stream<PlayerState> get playerStateStream => _player.playerStateStream;
  Stream<Duration?> get durationStream => _player.durationStream;

  String? get currentSource => _currentSource;
  bool get isPlaying => _player.playing;

  Future<void> play(String urlOrPath) async {
    final source = urlOrPath.trim();
    if (source.isEmpty) return;
    if (_currentSource != source) {
      _currentSource = source;
      if (source.startsWith('http://') || source.startsWith('https://')) {
        final token = (await _storage.read(key: StorageKeys.token))?.trim();
        await _player.setAudioSource(
          AudioSource.uri(
            Uri.parse(source),
            headers: token == null || token.isEmpty
                ? null
                : {'Authorization': 'Bearer $token'},
          ),
        );
      } else {
        await _player.setFilePath(source);
      }
    }
    await _player.play();
  }

  Future<void> pause() => _player.pause();

  Future<void> stop() async {
    await _player.stop();
    _currentSource = null;
  }

  Future<void> seek(Duration position) => _player.seek(position);

  Future<void> dispose() => _player.dispose();
}
