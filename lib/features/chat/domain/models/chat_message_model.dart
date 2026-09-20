import '../../../../core/utils/parsers.dart';
import 'chat_file_model.dart';
import 'chat_location_model.dart';

class ChatMessageModel {
  const ChatMessageModel({
    required this.id,
    required this.threadId,
    required this.senderType,
    required this.senderId,
    required this.senderName,
    required this.senderAvatarUrl,
    required this.message,
    required this.messageType,
    required this.file,
    required this.location,
    required this.audioDurationSeconds,
    required this.createdAt,
    required this.isOwn,
    required this.deliveredAt,
    required this.readAt,
    required this.reaction,
    required this.replyToMessageId,
  });

  final int id;
  final int threadId;
  final String senderType;
  final int senderId;
  final String senderName;
  final String senderAvatarUrl;
  final String message;
  final String messageType; // text/image/file/audio/location/system
  final ChatFileModel? file;
  final ChatLocationModel? location;
  final int? audioDurationSeconds;
  final String createdAt;
  final bool isOwn;
  final String deliveredAt;
  final String readAt;
  final String reaction;
  final int? replyToMessageId;

  ChatMessageModel copyWith({
    int? id,
    int? threadId,
    String? senderType,
    int? senderId,
    String? senderName,
    String? senderAvatarUrl,
    String? message,
    String? messageType,
    ChatFileModel? file,
    ChatLocationModel? location,
    int? audioDurationSeconds,
    String? createdAt,
    bool? isOwn,
    String? deliveredAt,
    String? readAt,
    String? reaction,
    int? replyToMessageId,
  }) {
    return ChatMessageModel(
      id: id ?? this.id,
      threadId: threadId ?? this.threadId,
      senderType: senderType ?? this.senderType,
      senderId: senderId ?? this.senderId,
      senderName: senderName ?? this.senderName,
      senderAvatarUrl: senderAvatarUrl ?? this.senderAvatarUrl,
      message: message ?? this.message,
      messageType: messageType ?? this.messageType,
      file: file ?? this.file,
      location: location ?? this.location,
      audioDurationSeconds: audioDurationSeconds ?? this.audioDurationSeconds,
      createdAt: createdAt ?? this.createdAt,
      isOwn: isOwn ?? this.isOwn,
      deliveredAt: deliveredAt ?? this.deliveredAt,
      readAt: readAt ?? this.readAt,
      reaction: reaction ?? this.reaction,
      replyToMessageId: replyToMessageId ?? this.replyToMessageId,
    );
  }

  factory ChatMessageModel.fromJson(dynamic json) {
    final map = parseMap(json);
    final fileMap = parseMap(map['file']);
    var locationMap = parseMap(map['location']);
    if (locationMap.isEmpty &&
        (map['latitude'] != null || map['longitude'] != null)) {
      locationMap = {
        'latitude': map['latitude'],
        'longitude': map['longitude'],
        'address': map['location_address'] ?? map['address'],
      };
    }
    final senderName = parseString(map['sender_name']);
    return ChatMessageModel(
      id: parseInt(map['id']),
      threadId: parseInt(map['thread_id']),
      senderType: parseString(map['sender_type']),
      senderId: parseInt(map['sender_id']),
      senderName: senderName.isNotEmpty ? senderName : 'Unknown',
      senderAvatarUrl: parseString(map['sender_avatar_url'] ??
          map['sender']?['avatar_url'] ??
          map['sender']?['photo_url']),
      message: parseString(map['message']),
      messageType: parseString(map['message_type']),
      file: fileMap.isEmpty ? null : ChatFileModel.fromJson(fileMap),
      location:
          locationMap.isEmpty ? null : ChatLocationModel.fromJson(locationMap),
      audioDurationSeconds: map['audio_duration_seconds'] == null
          ? null
          : parseInt(map['audio_duration_seconds']),
      createdAt: parseString(map['created_at']),
      isOwn: parseBool(map['is_own']),
      deliveredAt: parseString(map['delivered_at']),
      readAt: parseString(map['read_at']),
      reaction: parseString(map['reaction']),
      replyToMessageId: map['reply_to_message_id'] == null
          ? null
          : parseInt(map['reply_to_message_id']),
    );
  }
}
