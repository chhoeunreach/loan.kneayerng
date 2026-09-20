import 'package:flutter/material.dart';

class VoiceRecordButton extends StatelessWidget {
  const VoiceRecordButton({
    super.key,
    required this.isRecording,
    required this.onStart,
    required this.onStop,
    this.onCancel,
  });

  final bool isRecording;
  final VoidCallback onStart;
  final VoidCallback onStop;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final color = isRecording ? Colors.red : const Color(0xFF2AABEE);
    return GestureDetector(
      onLongPressStart: (_) => onStart(),
      onLongPressEnd: (_) => onStop(),
      onLongPressCancel: onCancel,
      child: Container(
        width: 50,
        height: 50,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
        ),
        child: Icon(
          isRecording ? Icons.mic : Icons.mic_rounded,
          color: Colors.white,
        ),
      ),
    );
  }
}
