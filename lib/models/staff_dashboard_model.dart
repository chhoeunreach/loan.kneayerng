import '../core/utils/parsers.dart';

class StaffDashboardModel {
  StaffDashboardModel({
    required this.activeCustomers,
    required this.todayNewCustomers,
    required this.todayNewCustomerPayments,
    required this.todayNewCustomerDate,
    required this.lateCustomers,
    required this.activeLoans,
    required this.todayCollection,
    required this.monthlyCollection,
    required this.unreadChats,
  });

  final int activeCustomers;
  final int todayNewCustomers;
  final double todayNewCustomerPayments;
  final String todayNewCustomerDate;
  final int lateCustomers;
  final int activeLoans;
  final double todayCollection;
  final double monthlyCollection;
  final int unreadChats;

  factory StaffDashboardModel.fromJson(Map<String, dynamic> json) {
    return StaffDashboardModel(
      activeCustomers:
          parseInt(json['active_customers'] ?? json['active_loans']),
      todayNewCustomers: parseInt(json['today_new_customers']),
      todayNewCustomerPayments: parseDouble(
        json['today_new_customer_payments'],
      ),
      todayNewCustomerDate: parseString(json['today_new_customer_date']),
      lateCustomers: parseInt(json['late_customers']),
      activeLoans: parseInt(json['active_loans']),
      todayCollection: parseDouble(json['today_collection']),
      monthlyCollection: parseDouble(json['monthly_collection']),
      unreadChats: parseInt(json['unread_chats']),
    );
  }

  Map<String, dynamic> toJson() => {
        'active_customers': activeCustomers,
        'today_new_customers': todayNewCustomers,
        'today_new_customer_payments': todayNewCustomerPayments,
        'today_new_customer_date': todayNewCustomerDate,
        'late_customers': lateCustomers,
        'active_loans': activeLoans,
        'today_collection': todayCollection,
        'monthly_collection': monthlyCollection,
        'unread_chats': unreadChats,
      };
}
