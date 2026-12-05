import '../../../../core/utils/parsers.dart';

class LoanNotificationModel {
  const LoanNotificationModel({
    required this.id,
    required this.category,
    required this.title,
    required this.body,
    required this.data,
    required this.isRead,
    required this.createdAt,
  });

  final int id;
  final String category; // chat | payment | reminder | location_request | system
  final String title;
  final String body;
  final Map<String, dynamic> data;
  final bool isRead;
  final String createdAt;

  bool get isAlert =>
      category == 'admin_alert' || parseBool(data['is_alert']);

  int? get threadId {
    final id = parseInt(
        data['thread_id'] ?? data['chat_thread_id'] ?? data['threadId']);
    return id > 0 ? id : null;
  }

  bool get isChatMessage => category == 'chat' && threadId != null;

  String get severity {
    final raw = parseString(data['severity']).toLowerCase();
    return raw.isEmpty ? 'info' : raw;
  }

  LoanNotificationModel copyWith({bool? isRead}) => LoanNotificationModel(
        id: id,
        category: category,
        title: title,
        body: body,
        data: data,
        isRead: isRead ?? this.isRead,
        createdAt: createdAt,
      );

  factory LoanNotificationModel.fromJson(Map<String, dynamic> json) =>
      LoanNotificationModel(
        id: parseInt(json['id']),
        category: parseString(json['category']),
        title: parseString(json['title']),
        body: parseString(json['body']),
        data: parseMap(json['data']),
        isRead: parseBool(json['is_read']),
        createdAt: parseString(json['created_at']),
      );
}
