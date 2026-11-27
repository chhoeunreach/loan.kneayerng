import '../../../../core/utils/parsers.dart';

class ChatThreadModel {
  const ChatThreadModel({
    required this.id,
    required this.threadNumber,
    this.businessId,
    this.locationId,
    required this.customerId,
    required this.customerName,
    required this.customerPhone,
    required this.customerPhotoUrl,
    required this.staffId,
    required this.staffName,
    required this.staffEmail,
    required this.staffPhotoUrl,
    required this.loanId,
    required this.loanNumber,
    required this.invoiceNo,
    required this.subject,
    required this.type,
    required this.status,
    required this.priority,
    required this.lastMessage,
    required this.lastMessageType,
    required this.lastMessageAt,
    required this.unreadCount,
    required this.displayName,
    required this.displaySubtitle,
    required this.avatarUrl,
    required this.isOnline,
    required this.isPinned,
    required this.isMuted,
    required this.typing,
    required this.messageCount,
    required this.canDelete,
  });

  final int id;
  final String threadNumber;
  final int? businessId;
  final int? locationId;
  final int? customerId;
  final String customerName;
  final String customerPhone;
  final String customerPhotoUrl;
  final int? staffId;
  final String staffName;
  final String staffEmail;
  final String staffPhotoUrl;
  final int? loanId;
  final String loanNumber;
  final String invoiceNo;
  final String subject;
  final String type;
  final String status;
  final String priority;
  final String lastMessage;
  final String lastMessageType;
  final String lastMessageAt;
  final int unreadCount;
  final String displayName;
  final String displaySubtitle;
  final String avatarUrl;
  final bool isOnline;
  final bool isPinned;
  final bool isMuted;
  final bool typing;
  final int messageCount;
  final bool canDelete;

  factory ChatThreadModel.fromJson(dynamic json) {
    final map = parseMap(json);
    final customerName =
        parseString(map['customer_name'] ?? map['customer']?['name']);
    final staffName = parseString(map['staff_name'] ?? map['staff']?['name']);
    final displayName = parseString(map['display_name']);
    final loanNumber = parseString(map['loan_number'] ??
        map['loan']?['loan_number'] ??
        map['loan']?['loanNumber']);
    final avatarUrl = parseString(map['avatar_url']);

    return ChatThreadModel(
      id: parseInt(map['id']),
      threadNumber: parseString(map['thread_number']),
      businessId:
          map['business_id'] == null ? null : parseInt(map['business_id']),
      locationId:
          map['location_id'] == null ? null : parseInt(map['location_id']),
      customerId:
          map['customer_id'] == null ? null : parseInt(map['customer_id']),
      customerName: customerName,
      customerPhone:
          parseString(map['customer_phone'] ?? map['customer']?['phone']),
      customerPhotoUrl: parseString(map['customer_photo_url'] ??
          map['customer_photo'] ??
          map['customer']?['photo_url']),
      staffId: map['staff_id'] == null ? null : parseInt(map['staff_id']),
      staffName: staffName,
      staffEmail: parseString(map['staff_email'] ?? map['staff']?['email']),
      staffPhotoUrl: parseString(map['staff_photo_url'] ??
          map['staff_photo'] ??
          map['staff']?['photo_url']),
      loanId: map['loan_id'] == null ? null : parseInt(map['loan_id']),
      loanNumber: loanNumber,
      invoiceNo: parseString(map['invoice_no'] ?? map['invoice_number']),
      subject: parseString(map['subject']),
      type: parseString(map['type']),
      status: parseString(map['status']),
      priority: parseString(map['priority']),
      lastMessage: parseString(map['last_message']),
      lastMessageType: parseString(map['last_message_type']),
      lastMessageAt: parseString(map['last_message_at']),
      unreadCount: parseInt(map['unread_count']),
      displayName: displayName.isNotEmpty
          ? displayName
          : (customerName.isNotEmpty
              ? customerName
              : (staffName.isNotEmpty ? staffName : 'Chat')),
      displaySubtitle: parseString(map['display_subtitle']).isNotEmpty
          ? parseString(map['display_subtitle'])
          : (loanNumber.isNotEmpty ? 'Loan: $loanNumber' : ''),
      avatarUrl: avatarUrl.isNotEmpty
          ? avatarUrl
          : (parseString(map['customer']?['avatar_url']).isNotEmpty
              ? parseString(map['customer']?['avatar_url'])
              : (parseString(map['staff']?['avatar_url']).isNotEmpty
                  ? parseString(map['staff']?['avatar_url'])
                  : (parseString(map['customer_avatar_url']).isNotEmpty
                      ? parseString(map['customer_avatar_url'])
                      : (parseString(map['staff_avatar_url']).isNotEmpty
                          ? parseString(map['staff_avatar_url'])
                          : (parseString(map['customer_photo_url']).isNotEmpty
                              ? parseString(map['customer_photo_url'])
                              : parseString(map['staff_photo_url'])))))),
      isOnline: parseBool(map['is_online']),
      isPinned: parseBool(map['is_pinned']),
      isMuted: parseBool(map['is_muted']),
      typing: parseBool(map['typing']),
      messageCount: parseInt(map['message_count']),
      canDelete: parseBool(map['can_delete']),
    );
  }
}
