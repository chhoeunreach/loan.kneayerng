import 'package:flutter/material.dart';

class LocationMessageWidget extends StatelessWidget {
  const LocationMessageWidget({
    super.key,
    required this.title,
    required this.subtitle,
    required this.onOpen,
    this.isOwn = false,
  });

  final String title;
  final String subtitle;
  final VoidCallback? onOpen;
  final bool isOwn;

  @override
  Widget build(BuildContext context) {
    final fg = isOwn ? Colors.white : const Color(0xFF111827);
    final sub = isOwn ? Colors.white70 : Colors.grey.shade700;
    return InkWell(
      onTap: onOpen,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.location_on_outlined, color: fg),
          const SizedBox(width: 10),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title.isEmpty ? 'Location' : title, style: TextStyle(color: fg, fontWeight: FontWeight.w600)),
                if (subtitle.isNotEmpty) Text(subtitle, style: TextStyle(color: sub, fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

