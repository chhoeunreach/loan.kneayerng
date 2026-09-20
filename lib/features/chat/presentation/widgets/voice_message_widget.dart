import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

class VoiceMessageWidget extends StatefulWidget {
  const VoiceMessageWidget({
    super.key,
    required this.player,
    required this.url,
    required this.durationSeconds,
    required this.isOwn,
    required this.playingUrl,
    required this.onChangePlayingUrl,
  });

  final AudioPlayer player;
  final String url;
  final int? durationSeconds;
  final bool isOwn;
  final String? playingUrl;
  final ValueChanged<String?> onChangePlayingUrl;

  @override
  State<VoiceMessageWidget> createState() => _VoiceMessageWidgetState();
}

class _VoiceMessageWidgetState extends State<VoiceMessageWidget> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final fg = widget.isOwn ? Colors.white : const Color(0xFF111827);
    final sub = widget.isOwn ? Colors.white70 : Colors.grey.shade700;
    final isCurrent = widget.playingUrl == widget.url;

    return StreamBuilder<PlayerState>(
      stream: widget.player.playerStateStream,
      builder: (context, snap) {
        final playing = isCurrent && (snap.data?.playing == true);
        final icon = _busy
            ? Icons.hourglass_top
            : (playing ? Icons.pause_circle_outline : Icons.play_circle_outline);
        return InkWell(
          onTap: _busy ? null : () => _toggle(playing: playing),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: fg, size: 26),
              const SizedBox(width: 10),
              Text(
                'Voice${widget.durationSeconds == null ? '' : ' • ${widget.durationSeconds}s'}',
                style: TextStyle(color: fg, fontWeight: FontWeight.w600),
              ),
              const SizedBox(width: 10),
              Icon(Icons.graphic_eq, color: sub, size: 18),
            ],
          ),
        );
      },
    );
  }

  Future<void> _toggle({required bool playing}) async {
    final url = widget.url.trim();
    if (url.isEmpty) return;
    setState(() => _busy = true);
    try {
      if (!playing) {
        widget.onChangePlayingUrl(url);
        await widget.player.setUrl(url);
        await widget.player.play();
      } else {
        await widget.player.pause();
      }
    } catch (_) {
      // Best-effort: avoid crashing chat UI on codec/network issues.
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}

