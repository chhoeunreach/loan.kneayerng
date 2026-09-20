import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

class ScheduleTile extends StatelessWidget {
  final String date;
  final String amount;
  final bool isPaid;

  const ScheduleTile({
    super.key,
    required this.date,
    required this.amount,
    required this.isPaid,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: isPaid ? AppColors.success.withAlpha(26) : Colors.grey.shade100,
        child: Icon(
          isPaid ? Icons.check : Icons.calendar_today,
          color: isPaid ? AppColors.success : Colors.grey,
        ),
      ),
      title: Text(date, style: const TextStyle(fontWeight: FontWeight.bold)),
      trailing: Text(
        amount,
        style: TextStyle(
          fontWeight: FontWeight.bold,
          color: isPaid ? AppColors.success : AppColors.textPrimary,
        ),
      ),
    );
  }
}
