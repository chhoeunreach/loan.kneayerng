import 'dart:io';

import 'package:flutter/material.dart';

import '../services/voice_player_service.dart';
import 'waveform_placeholder.dart';

class VoicePreviewBar extends StatelessWidget {
  const VoicePreviewBar({
    super.key,
    required this.audioFile,
    required this.durationSeconds,
    required this.onDelete,
    required this.onSend,
  });

  final File audioFile;
  final int durationSeconds;
  final VoidCallback onDelete;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final service = VoicePlayerService.instance;
    final messenger = ScaffoldMessenger.of(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          StreamBuilder(
            stream: service.playerStateStream,
            builder: (context, _) {
              final playing = service.isPlaying && service.currentSource == audioFile.path;
              return InkWell(
                onTap: () async {
                  try {
                    if (playing) {
                      await service.pause();
                    } else {
                      await service.play(audioFile.path);
                    }
                  } catch (_) {
                    messenger.showSnackBar(const SnackBar(content: Text('Failed to play preview')));
                  }
                },
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: const Color(0xFF1877F2).withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(playing ? Icons.pause : Icons.play_arrow, color: const Color(0xFF1877F2)),
                ),
              );
            },
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const WaveformPlaceholder(height: 18, width: 160, color: Color(0xFF6B7280)),
                const SizedBox(height: 6),
                Text(_format(durationSeconds), style: TextStyle(color: Colors.grey.shade700, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
          IconButton(onPressed: onDelete, icon: const Icon(Icons.delete_outline)),
          IconButton(onPressed: onSend, icon: const Icon(Icons.send_rounded, color: Color(0xFF1877F2))),
        ],
      ),
    );
  }

  String _format(int s) {
    if (s < 0) s = 0;
    final m = (s ~/ 60).toString().padLeft(1, '0');
    final sec = (s % 60).toString().padLeft(2, '0');
    return '$m:$sec';
  }
}
