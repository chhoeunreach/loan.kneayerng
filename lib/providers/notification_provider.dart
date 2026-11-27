import 'package:flutter/foundation.dart';

import '../features/notifications/data/notification_repository.dart';
import '../features/notifications/domain/models/loan_notification_model.dart';

class NotificationProvider extends ChangeNotifier {
  NotificationProvider(this._repo);

  final NotificationRepository _repo;

  bool loading = false;
  String? error;
  int unreadCount = 0;
  List<LoanNotificationModel> items = const [];

  Future<void> refresh({required bool isCustomer}) async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      final result = await _repo.fetchNotifications(isCustomer: isCustomer);
      unreadCount = result.unreadCount;
      items = result.items;
    } catch (e) {
      error = e.toString();
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> markRead({
    required bool isCustomer,
    required int notificationId,
  }) async {
    try {
      await _repo.markRead(
          isCustomer: isCustomer, notificationId: notificationId);
      items = items
          .map((item) =>
              item.id == notificationId ? item.copyWith(isRead: true) : item)
          .toList();
      unreadCount = items.where((item) => !item.isRead).length;
      notifyListeners();
    } catch (_) {}
  }

  Future<void> markAllRead({required bool isCustomer}) async {
    try {
      await _repo.markAllRead(isCustomer: isCustomer);
      items = items.map((item) => item.copyWith(isRead: true)).toList();
      unreadCount = 0;
      notifyListeners();
    } catch (_) {}
  }

  void reset() {
    unreadCount = 0;
    items = const [];
    error = null;
    notifyListeners();
  }
}
