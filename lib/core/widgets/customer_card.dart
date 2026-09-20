import 'package:flutter/material.dart';
import '../utils/string_safety.dart';
import 'app_card.dart';
import 'status_badge.dart';

class CustomerCard extends StatelessWidget {
  final String name;
  final String phone;
  final String status;
  final Color statusColor;
  final VoidCallback? onTap;

  const CustomerCard({
    super.key,
    required this.name,
    required this.phone,
    required this.status,
    required this.statusColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final displayName = safeDisplayText(name, 'Unknown customer');
    final initial = safeInitial(displayName, fallback: 'U');
    return AppCard(
      onTap: onTap,
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: Colors.blue.shade100,
            child: Text(initial),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  displayName,
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 16),
                ),
                Text(phone, style: TextStyle(color: Colors.grey.shade600)),
              ],
            ),
          ),
          StatusBadge(text: status, color: statusColor),
        ],
      ),
    );
  }
}
