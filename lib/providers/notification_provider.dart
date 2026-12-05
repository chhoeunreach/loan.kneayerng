import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/utils/parsers.dart';
import '../features/notifications/data/notification_repository.dart';
import '../features/notifications/domain/models/loan_notification_model.dart';

class NotificationProvider extends ChangeNotifier {
  NotificationProvider(this._repo);

  NotificationRepository _repo;

  bool loading = false;
  String? error;
  int unreadCount = 0;
  List<LoanNotificationModel> items = const [];

  LoanNotificationModel? _activeAlert;
  final Set<int> _shownAlertIds = <int>{};
  String? _authKey;
  bool _isCustomer = true;
  Timer? _pollTimer;

  LoanNotificationModel? get activeAlert => _activeAlert;

  void updateRepository(NotificationRepository repo) {
    _repo = repo;
  }

  void syncAuthSession({String? authKey, required bool isCustomer}) {
    if (_authKey == authKey && _isCustomer == isCustomer) return;
    _authKey = authKey;
    _isCustomer = isCustomer;
    _pollTimer?.cancel();
    _pollTimer = null;

    if (authKey == null || authKey.isEmpty) {
      reset();
      return;
    }

    unawaited(refresh(isCustomer: isCustomer));
    _pollTimer = Timer.periodic(
      const Duration(seconds: 15),
      (_) => unawaited(refresh(isCustomer: _isCustomer, silent: true)),
    );
  }

  void ingestForegroundPush({
    required String title,
    required String body,
    Map<String, dynamic> data = const {},
  }) {
    final category = parseString(data['category']).toLowerCase();
    final threadId = parseInt(
        data['thread_id'] ?? data['chat_thread_id'] ?? data['threadId']);
    final isAlertPush = category == 'admin_alert' ||
        parseBool(data['is_alert']) ||
        (category == 'chat' && threadId > 0);
    if (!isAlertPush && title.trim().isEmpty && body.trim().isEmpty) return;

    if (isAlertPush) {
      final rawId = parseInt(data['notification_id']);
      if (rawId > 0 && _shownAlertIds.contains(rawId)) return;
      _activeAlert = LoanNotificationModel(
        id: rawId,
        category: category.isEmpty ? (threadId > 0 ? 'chat' : 'admin_alert') : category,
        title: title.isEmpty
            ? (threadId > 0 ? 'New Support Message' : 'Notice')
            : title,
        body: body,
        data: Map<String, dynamic>.from(data),
        isRead: false,
        createdAt: DateTime.now().toIso8601String(),
      );
      unreadCount += 1;
      notifyListeners();
    } else if (_authKey != null) {
      unawaited(refresh(isCustomer: _isCustomer, silent: true));
    }
  }

  void dismissAlert({bool? isCustomer}) {
    final current = _activeAlert;
    if (current == null) return;
    if (current.id > 0) {
      _shownAlertIds.add(current.id);
      unawaited(
        markRead(
          isCustomer: isCustomer ?? _isCustomer,
          notificationId: current.id,
        ),
      );
    }
    _activeAlert = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> refresh({
    required bool isCustomer,
    bool silent = false,
  }) async {
    if (!silent) {
      loading = true;
      error = null;
      notifyListeners();
    }
    try {
      final result = await _repo.fetchNotifications(isCustomer: isCustomer);
      unreadCount = result.unreadCount;
      items = result.items;
      _capturePendingAlert(result.items);
    } catch (e) {
      error = e.toString();
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  void _capturePendingAlert(List<LoanNotificationModel> list) {
    if (_activeAlert != null) return;
    for (final item in list) {
      if (item.isAlert && !item.isRead && !_shownAlertIds.contains(item.id)) {
        _activeAlert = item;
        break;
      }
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
    _pollTimer?.cancel();
    _pollTimer = null;
    unreadCount = 0;
    items = const [];
    _activeAlert = null;
    _shownAlertIds.clear();
    error = null;
    notifyListeners();
  }
}
