import 'package:flutter/material.dart';

import '../services/voice_player_service.dart';
import 'waveform_placeholder.dart';

class VoiceMessageBubble extends StatelessWidget {
  const VoiceMessageBubble({
    super.key,
    required this.isOwn,
    required this.urlOrPath,
    required this.durationSeconds,
  });

  final bool isOwn;
  final String urlOrPath;
  final int durationSeconds;

  @override
  Widget build(BuildContext context) {
    final service = VoicePlayerService.instance;
    final messenger = ScaffoldMessenger.of(context);
    final playColor = isOwn ? const Color(0xFF61C96F) : const Color(0xFF2AABEE);
    final waveColor = isOwn ? const Color(0xFF9BD89C) : const Color(0xFFD8DEE5);
    final sub = isOwn ? const Color(0xFF6C9265) : Colors.grey.shade600;

    return StreamBuilder(
      stream: service.playerStateStream,
      builder: (context, _) {
        final isCurrent = service.currentSource == urlOrPath;
        final playing = isCurrent && service.isPlaying;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            InkWell(
              onTap: () async {
                try {
                  if (playing) {
                    await service.pause();
                  } else {
                    await service.play(urlOrPath);
                  }
                } catch (_) {
                  messenger.showSnackBar(
                      const SnackBar(content: Text('Failed to play audio')));
                }
              },
              borderRadius: BorderRadius.circular(999),
              child: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: playColor,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  playing ? Icons.pause : Icons.play_arrow,
                  color: Colors.white,
                  size: 30,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                WaveformPlaceholder(
                  height: 22,
                  width: 150,
                  color: waveColor,
                ),
                const SizedBox(height: 6),
                Text(
                  _format(durationSeconds),
                  style: TextStyle(color: sub, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  String _format(int s) {
    if (s < 0) s = 0;
    final m = (s ~/ 60).toString().padLeft(1, '0');
    final sec = (s % 60).toString().padLeft(2, '0');
    return '$m:$sec';
  }
}
