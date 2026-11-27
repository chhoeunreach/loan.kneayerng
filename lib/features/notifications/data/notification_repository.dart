import '../../../core/network/api_response.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/utils/parsers.dart';
import '../domain/models/loan_notification_model.dart';

class NotificationFeedResult {
  const NotificationFeedResult({
    required this.unreadCount,
    required this.items,
  });

  final int unreadCount;
  final List<LoanNotificationModel> items;
}

class NotificationRepository {
  NotificationRepository(this._client);

  final DioClient _client;

  String _prefix(bool isCustomer) => isCustomer ? '/customer' : '';

  Future<NotificationFeedResult> fetchNotifications({
    required bool isCustomer,
    int limit = 50,
  }) async {
    final res = await _client.get<dynamic>(
      '${_prefix(isCustomer)}/notifications',
      queryParameters: {'limit': limit},
    );
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to load notifications' : api.message;
    }
    final data = parseMap(api.data);
    final items = parseList(
      data['items'],
      (e) => LoanNotificationModel.fromJson(parseMap(e)),
    );
    return NotificationFeedResult(
      unreadCount: parseInt(data['unread_count']),
      items: items,
    );
  }

  Future<void> markRead({
    required bool isCustomer,
    required int notificationId,
  }) async {
    await _client.post<dynamic>(
      '${_prefix(isCustomer)}/notifications/$notificationId/read',
    );
  }

  Future<void> markAllRead({required bool isCustomer}) async {
    await _client.post<dynamic>('${_prefix(isCustomer)}/notifications/read-all');
  }

  Future<void> registerDeviceToken({
    required bool isCustomer,
    required String fcmToken,
    String? deviceId,
    String platform = 'android',
  }) async {
    await _client.post<dynamic>(
      '${_prefix(isCustomer)}/device-tokens',
      data: {
        'fcm_token': fcmToken,
        if (deviceId != null) 'device_id': deviceId,
        'platform': platform,
      },
    );
  }
}
