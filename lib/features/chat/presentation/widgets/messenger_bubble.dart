import 'package:flutter/material.dart';

class MessengerBubble extends StatelessWidget {
  const MessengerBubble({
    super.key,
    required this.isOwn,
    required this.child,
    required this.timeLabel,
    this.showTail = true,
    this.showTime = false,
    this.onTap,
  });

  final bool isOwn;
  final Widget child;
  final String timeLabel;
  final bool showTail;
  final bool showTime;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final bubbleColor = isOwn ? const Color(0xFFE9FFD8) : Colors.white;
    const textColor = Color(0xFF111827);
    final shadowColor = Colors.black.withValues(alpha: 0.08);

    final radius = BorderRadius.only(
      topLeft: const Radius.circular(18),
      topRight: const Radius.circular(18),
      bottomLeft: Radius.circular(isOwn ? 18 : (showTail ? 4 : 18)),
      bottomRight: Radius.circular(isOwn ? (showTail ? 4 : 18) : 18),
    );

    return Column(
      crossAxisAlignment:
          isOwn ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: bubbleColor,
              borderRadius: radius,
              boxShadow: [
                BoxShadow(
                  color: shadowColor,
                  blurRadius: 5,
                  offset: const Offset(0, 1),
                ),
              ],
            ),
            child: DefaultTextStyle.merge(
              style: const TextStyle(
                color: textColor,
                fontSize: 15,
                height: 1.25,
              ),
              child: child,
            ),
          ),
        ),
        if (showTime && timeLabel.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              timeLabel,
              style: TextStyle(fontSize: 11, color: Colors.grey.shade700),
            ),
          ),
      ],
    );
  }
}
