import 'package:flutter/material.dart';

class FileMessageWidget extends StatelessWidget {
  const FileMessageWidget({
    super.key,
    required this.name,
    required this.sizeLabel,
    required this.onOpen,
    this.isOwn = false,
  });

  final String name;
  final String sizeLabel;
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
          Icon(Icons.insert_drive_file_outlined, color: fg),
          const SizedBox(width: 10),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name.isEmpty ? 'File' : name, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: fg)),
                if (sizeLabel.isNotEmpty) Text(sizeLabel, style: TextStyle(color: sub, fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

