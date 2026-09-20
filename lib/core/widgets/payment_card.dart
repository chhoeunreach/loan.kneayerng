import 'package:flutter/material.dart';
import 'app_card.dart';
import '../theme/app_colors.dart';

class PaymentCard extends StatelessWidget {
  final String date;
  final String amount;
  final String method;
  final VoidCallback onTap;

  const PaymentCard({
    super.key,
    required this.date,
    required this.amount,
    required this.method,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(date, style: const TextStyle(fontWeight: FontWeight.bold)),
              Text(method, style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
            ],
          ),
          Text(
            amount,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 18,
              color: AppColors.success,
            ),
          ),
        ],
      ),
    );
  }
}
