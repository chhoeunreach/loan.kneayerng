import 'package:flutter/material.dart';
import 'app_card.dart';
import 'status_badge.dart';
import '../theme/app_colors.dart';

class LoanCard extends StatelessWidget {
  final String loanId;
  final String amount;
  final String balance;
  final String status;
  final Color statusColor;
  final VoidCallback onTap;

  const LoanCard({
    super.key,
    required this.loanId,
    required this.amount,
    required this.balance,
    required this.status,
    required this.statusColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Loan ID: $loanId',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              StatusBadge(text: status, color: statusColor),
            ],
          ),
          const Divider(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildColumn('Amount', amount),
              _buildColumn('Balance', balance, color: AppColors.primary),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildColumn(String label, String value, {Color? color}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
        Text(
          value,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 16,
            color: color,
          ),
        ),
      ],
    );
  }
}
