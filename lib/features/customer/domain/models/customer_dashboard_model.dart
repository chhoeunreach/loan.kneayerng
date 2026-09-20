import '../../../../core/utils/parsers.dart';

class CustomerDashboardModel {
  CustomerDashboardModel({
    required this.activeLoans,
    required this.totalBalance,
    required this.totalPaid,
    required this.lateAmount,
    required this.nextDueDate,
    required this.lastPaymentAmount,
    required this.lastPaymentDate,
    required this.unreadChats,
  });

  final int activeLoans;
  final double totalBalance;
  final double totalPaid;
  final double lateAmount;
  final String nextDueDate;
  final double lastPaymentAmount;
  final String lastPaymentDate;
  final int unreadChats;

  factory CustomerDashboardModel.fromJson(Map<String, dynamic> json) {
    final summary = parseMap(json['summary']);
    return CustomerDashboardModel(
      activeLoans: parseInt(summary['active_loans'] ?? json['active_loans']),
      totalBalance: parseDouble(summary['total_balance'] ?? json['total_balance']),
      totalPaid: parseDouble(summary['total_paid'] ?? json['total_paid']),
      lateAmount: parseDouble(summary['late_amount'] ?? json['late_amount']),
      nextDueDate: parseString(summary['next_due_date'] ?? json['next_due_date']),
      lastPaymentAmount: parseDouble(summary['last_payment_amount'] ?? json['last_payment_amount']),
      lastPaymentDate: parseString(summary['last_payment_date'] ?? json['last_payment_date']),
      unreadChats: parseInt(summary['unread_chats'] ?? json['unread_chats']),
    );
  }
}
