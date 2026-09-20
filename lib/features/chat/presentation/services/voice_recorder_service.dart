import 'dart:async';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

class VoiceRecorderService {
  AudioRecorder? _recorder;
  String? _currentPath;
  DateTime? _startedAt;
  int _lastDurationSeconds = 0;

  Future<bool> requestPermission() async {
    final recorder = AudioRecorder();
    try {
      return await recorder.hasPermission();
    } finally {
      await recorder.dispose();
    }
  }

  Future<void> startRecording() async {
    await cancelRecording();
    final hasPermission = await requestPermission();
    if (!hasPermission) {
      throw 'Microphone permission denied';
    }

    final dir = await getTemporaryDirectory();
    final now = DateTime.now();
    final filename =
        'voice_${now.year.toString().padLeft(4, '0')}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}_${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}${now.second.toString().padLeft(2, '0')}.m4a';
    final filePath = '${dir.path}/$filename';

    final recorder = AudioRecorder();
    final ok = await recorder.hasPermission();
    if (!ok) {
      await recorder.dispose();
      throw 'Microphone permission denied';
    }

    await recorder.start(
      const RecordConfig(
        encoder: AudioEncoder.aacLc,
        bitRate: 128000,
        sampleRate: 44100,
      ),
      path: filePath,
    );

    _recorder = recorder;
    _currentPath = filePath;
    _startedAt = DateTime.now();
  }

  Future<String?> stopRecording() async {
    final recorder = _recorder;
    _recorder = null;
    try {
      _lastDurationSeconds = getDurationSeconds();
      final path = await recorder?.stop();
      return path ?? _currentPath;
    } finally {
      await recorder?.dispose();
      _startedAt = null;
    }
  }

  Future<void> cancelRecording() async {
    final recorder = _recorder;
    _recorder = null;
    try {
      await recorder?.stop();
    } catch (_) {
      // ignore
    } finally {
      await recorder?.dispose();
      final path = _currentPath;
      _currentPath = null;
      _startedAt = null;
      if (path != null) {
        try {
          final f = File(path);
          if (await f.exists()) {
            await f.delete();
          }
        } catch (_) {}
      }
    }
  }

  int getDurationSeconds() {
    final s = _startedAt;
    if (s == null) return 0;
    return DateTime.now().difference(s).inSeconds;
  }

  int getLastDurationSeconds() => _lastDurationSeconds;

  Future<void> dispose() async {
    await cancelRecording();
  }
}
