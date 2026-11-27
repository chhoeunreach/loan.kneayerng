import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/network/api_response.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/utils/parsers.dart';
import '../domain/models/chat_channel.dart';
import '../domain/models/chat_message_model.dart';
import '../domain/models/chat_thread_model.dart';

class ChatDetailModel {
  ChatDetailModel({required this.thread, required this.messages});
  final ChatThreadModel thread;
  final List<ChatMessageModel> messages;
}

class ChatRepository {
  ChatRepository(this._client);
  final DioClient _client;

  // BaseURL is already `{baseUrl}{apiPrefix}` where apiPrefix defaults to `/api/loan-management`.
  // Endpoints (per backend contract):
  // - Customer: /customer/chats...
  // - Staff: /chats...
  String _base(bool isCustomer, ChatChannel channel) {
    if (channel == ChatChannel.telegram) return '/telegram';
    return isCustomer ? '/customer' : '';
  }

  Future<List<ChatThreadModel>> getCustomerChats({
    ChatChannel channel = ChatChannel.live,
  }) =>
      _getChats(isCustomer: true, channel: channel);
  Future<List<ChatThreadModel>> getStaffChats({
    ChatChannel channel = ChatChannel.live,
    int? locationId,
    String? scope,
  }) =>
      _getChats(
        isCustomer: false,
        channel: channel,
        locationId: locationId,
        scope: scope,
      );

  // Alias for requested API.
  Future<List<ChatThreadModel>> getChats({
    required bool isCustomer,
    ChatChannel channel = ChatChannel.live,
    int? locationId,
    String? scope,
  }) =>
      _getChats(
        isCustomer: isCustomer,
        channel: channel,
        locationId: locationId,
        scope: scope,
      );

  Future<List<ChatThreadModel>> _getChats({
    required bool isCustomer,
    ChatChannel channel = ChatChannel.live,
    int? locationId,
    String? scope,
  }) async {
    final res = await _client.get<dynamic>(
      '${_base(isCustomer, channel)}/chats',
      queryParameters: {
        if (!isCustomer && locationId != null && locationId > 0)
          'location_id': locationId,
        if (!isCustomer && scope != null && scope.isNotEmpty) 'scope': scope,
      },
    );
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to load chats' : api.message;
    }
    return parseList(
        api.data, (e) => ChatThreadModel.fromJson(_normalizeThreadMap(e)));
  }

  Future<ChatThreadModel> createCustomerChat({
    int? loanId,
    int? staffId,
    int? locationId,
    String? subject,
    required String type,
    String? priority,
  }) =>
      _createChat(
          isCustomer: true,
          loanId: loanId,
          staffId: staffId,
          locationId: locationId,
          subject: subject,
          type: type,
          priority: priority);

  Future<ChatThreadModel> createStaffChat({
    int? customerId,
    int? loanId,
    int? staffId,
    int? locationId,
    String? subject,
    required String type,
    String? priority,
    ChatChannel channel = ChatChannel.live,
  }) =>
      _createChat(
        isCustomer: false,
        channel: channel,
        customerId: customerId,
        loanId: loanId,
        staffId: staffId,
        locationId: locationId,
        subject: subject,
        type: type,
        priority: priority,
      );

  // Alias for requested API.
  Future<ChatThreadModel> createChat({
    required bool isCustomer,
    ChatChannel channel = ChatChannel.live,
    int? customerId,
    int? loanId,
    int? staffId,
    int? locationId,
    String? subject,
    required String type,
    String? priority,
  }) =>
      _createChat(
        isCustomer: isCustomer,
        channel: channel,
        customerId: customerId,
        loanId: loanId,
        staffId: staffId,
        locationId: locationId,
        subject: subject,
        type: type,
        priority: priority,
      );

  Future<ChatThreadModel> _createChat({
    required bool isCustomer,
    ChatChannel channel = ChatChannel.live,
    int? customerId,
    int? loanId,
    int? staffId,
    int? locationId,
    String? subject,
    required String type,
    String? priority,
  }) async {
    final res = await _client.post<dynamic>(
      '${_base(isCustomer, channel)}/chats',
      data: {
        if (customerId != null) 'customer_id': customerId,
        if (loanId != null) 'loan_id': loanId,
        if (staffId != null) 'staff_id': staffId,
        if (locationId != null && locationId > 0) 'location_id': locationId,
        if (subject != null) 'subject': subject,
        'type': type,
        if (priority != null) 'priority': priority,
      },
    );
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to create chat' : api.message;
    }
    return ChatThreadModel.fromJson(_normalizeThreadMap(api.data));
  }

  Future<ChatDetailModel> getCustomerChatDetail(
    int threadId, {
    ChatChannel channel = ChatChannel.live,
  }) =>
      _getChatDetail(threadId, isCustomer: true, channel: channel);
  Future<ChatDetailModel> getStaffChatDetail(
    int threadId, {
    ChatChannel channel = ChatChannel.live,
  }) =>
      _getChatDetail(threadId, isCustomer: false, channel: channel);

  // Alias for requested API.
  Future<ChatDetailModel> getChatDetail(
    int threadId, {
    required bool isCustomer,
    ChatChannel channel = ChatChannel.live,
  }) =>
      _getChatDetail(threadId, isCustomer: isCustomer, channel: channel);

  Future<ChatDetailModel> _getChatDetail(
    int threadId, {
    required bool isCustomer,
    ChatChannel channel = ChatChannel.live,
  }) async {
    final res = await _client.get<dynamic>(
      '${_base(isCustomer, channel)}/chats/$threadId',
    );
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to load chat' : api.message;
    }

    final data = parseMap(api.data);
    final wrappedThread = parseMap(data['thread']);
    final threadMap = wrappedThread.isNotEmpty
        ? wrappedThread
        : (Map<String, dynamic>.from(data)..remove('messages'));
    final thread = ChatThreadModel.fromJson(_normalizeThreadMap(threadMap));
    final messages = parseList(data['messages'],
        (e) => _normalizeMessageUrls(ChatMessageModel.fromJson(parseMap(e))));
    return ChatDetailModel(thread: thread, messages: messages);
  }

  Future<ChatMessageModel> sendTextMessage(
    int threadId,
    String text, {
    required bool isCustomer,
    ChatChannel channel = ChatChannel.live,
  }) async {
    final res = await _client.post<dynamic>(
      '${_base(isCustomer, channel)}/chats/$threadId/messages',
      data: {'message_type': 'text', 'message': text},
    );
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to send message' : api.message;
    }
    return _normalizeMessageUrls(ChatMessageModel.fromJson(parseMap(api.data)));
  }

  // Alias for requested API.
  Future<ChatMessageModel> sendText(
    int threadId,
    String text, {
    required bool isCustomer,
    ChatChannel channel = ChatChannel.live,
  }) =>
      sendTextMessage(threadId, text, isCustomer: isCustomer, channel: channel);

  Future<ChatMessageModel> sendImageMessage(
    int threadId,
    File image, {
    String? message,
    required bool isCustomer,
    ChatChannel channel = ChatChannel.live,
  }) async {
    return _sendFile(threadId, image,
        messageType: 'image',
        message: message,
        isCustomer: isCustomer,
        channel: channel);
  }

  Future<ChatMessageModel> sendFileMessage(
    int threadId,
    File file, {
    String? message,
    required bool isCustomer,
    ChatChannel channel = ChatChannel.live,
  }) async {
    return _sendFile(threadId, file,
        messageType: 'file',
        message: message,
        isCustomer: isCustomer,
        channel: channel);
  }

  Future<ChatMessageModel> sendAudioMessage(
    int threadId,
    File audio, {
    required int durationSeconds,
    required bool isCustomer,
    ChatChannel channel = ChatChannel.live,
    String? localUuid,
  }) async {
    return _sendFile(
      threadId,
      audio,
      messageType: 'audio',
      isCustomer: isCustomer,
      channel: channel,
      fields: {
        channel == ChatChannel.telegram
            ? 'duration_seconds'
            : 'audio_duration_seconds': durationSeconds,
        if (localUuid != null && localUuid.trim().isNotEmpty)
          'local_uuid': localUuid.trim(),
      },
    );
  }

  Future<ChatMessageModel> _sendFile(
    int threadId,
    File file, {
    required String messageType,
    String? message,
    required bool isCustomer,
    ChatChannel channel = ChatChannel.live,
    Map<String, dynamic> fields = const {},
  }) async {
    final form = FormData.fromMap({
      'message_type': messageType,
      if (message != null && message.trim().isNotEmpty)
        'message': message.trim(),
      ...fields,
      'file': await MultipartFile.fromFile(file.path,
          filename: file.path.split('/').last),
    });
    final res = await _client.post<dynamic>(
      '${_base(isCustomer, channel)}/chats/$threadId/messages',
      data: form,
      options: Options(contentType: 'multipart/form-data'),
    );
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to send attachment' : api.message;
    }
    return _normalizeMessageUrls(ChatMessageModel.fromJson(parseMap(api.data)));
  }

  // Aliases for requested API.
  Future<ChatMessageModel> sendImage(int threadId, File image,
          {String? message,
          required bool isCustomer,
          ChatChannel channel = ChatChannel.live}) =>
      sendImageMessage(threadId, image,
          message: message, isCustomer: isCustomer, channel: channel);
  Future<ChatMessageModel> sendFile(int threadId, File file,
          {String? message,
          required bool isCustomer,
          ChatChannel channel = ChatChannel.live}) =>
      sendFileMessage(threadId, file,
          message: message, isCustomer: isCustomer, channel: channel);
  Future<ChatMessageModel> sendAudio(int threadId, File audio,
          {required int durationSeconds,
          required bool isCustomer,
          ChatChannel channel = ChatChannel.live,
          String? localUuid}) =>
      sendAudioMessage(threadId, audio,
          durationSeconds: durationSeconds,
          isCustomer: isCustomer,
          channel: channel,
          localUuid: localUuid);
  Future<ChatMessageModel> sendLocation(
    int threadId,
    double lat,
    double lng, {
    String? address,
    String? message,
    required bool isCustomer,
    ChatChannel channel = ChatChannel.live,
  }) =>
      sendLocationMessage(threadId, lat, lng,
          address: address,
          message: message,
          isCustomer: isCustomer,
          channel: channel);

  Future<ChatMessageModel> sendLocationMessage(
    int threadId,
    double lat,
    double lng, {
    String? address,
    String? message,
    required bool isCustomer,
    ChatChannel channel = ChatChannel.live,
  }) async {
    final res = await _client.post<dynamic>(
      '${_base(isCustomer, channel)}/chats/$threadId/messages',
      data: {
        'message_type': 'location',
        'latitude': lat,
        'longitude': lng,
        if (address != null)
          channel == ChatChannel.telegram ? 'address' : 'location_address':
              address,
        if (message != null) 'message': message,
      },
    );
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to send location' : api.message;
    }
    return _normalizeMessageUrls(ChatMessageModel.fromJson(parseMap(api.data)));
  }

  Future<void> markRead(
    int threadId, {
    required bool isCustomer,
    ChatChannel channel = ChatChannel.live,
  }) async {
    final res = await _client.post<dynamic>(
      '${_base(isCustomer, channel)}/chats/$threadId/read',
    );
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to mark read' : api.message;
    }
  }

  Future<ChatMessageModel> sendInvoiceImage(
    int threadId,
    int loanId, {
    String? message,
    String imageMode = 'compressed',
  }) async {
    final res = await _client.post<dynamic>(
      '/telegram/chats/$threadId/invoice-image',
      data: {
        'loan_id': loanId,
        'image_mode': imageMode,
        if (message != null && message.trim().isNotEmpty)
          'message': message.trim(),
      },
    );
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to send invoice' : api.message;
    }
    return _normalizeMessageUrls(
      ChatMessageModel.fromJson(parseMap(api.data)),
    );
  }

  Future<void> sendTyping(
    int threadId, {
    required bool isCustomer,
    ChatChannel channel = ChatChannel.live,
  }) async {
    if (channel == ChatChannel.telegram) {
      return;
    }
    final res = await _client.post<dynamic>(
      '${_base(isCustomer, channel)}/chats/$threadId/typing',
    );
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to send typing' : api.message;
    }
  }

  Future<void> closeThread(int threadId) async {
    final res = await _client.post<dynamic>('/chats/$threadId/close');
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to close chat' : api.message;
    }
  }

  Future<void> reopenThread(int threadId) async {
    final res = await _client.post<dynamic>('/chats/$threadId/reopen');
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to reopen chat' : api.message;
    }
  }

  Future<void> assignStaff(int threadId, int staffId) async {
    final res = await _client.post<dynamic>(
      '/chats/$threadId/assign',
      data: {'staff_id': staffId},
    );
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to assign chat' : api.message;
    }
  }

  Future<void> deleteEmptyThread(int threadId) async {
    final res = await _client.delete<dynamic>('/chats/$threadId');
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to delete empty chat' : api.message;
    }
  }

  Future<void> deleteThread(int threadId) => deleteEmptyThread(threadId);

  Future<File> downloadAttachmentToTemp({
    required String url,
    String? filename,
  }) async {
    final dir = await getTemporaryDirectory();
    final safeName = (filename?.trim().isNotEmpty == true)
        ? filename!.trim()
        : url.split('/').last;
    final path = '${dir.path}/$safeName';
    await _client.download(url, path);
    return File(path);
  }

  ChatMessageModel _normalizeMessageUrls(ChatMessageModel message) {
    final file = message.file;
    return message.copyWith(
      senderAvatarUrl: _client.resolvePublicUrl(message.senderAvatarUrl),
      file: file?.copyWith(url: _client.resolvePublicUrl(file.url)),
    );
  }

  Map<String, dynamic> _normalizeThreadMap(dynamic json) {
    final map = Map<String, dynamic>.from(parseMap(json));
    final customerProfile = parseMap(map['customer_profile']);
    if (customerProfile.isNotEmpty) {
      final profileAvatar = parseString(customerProfile['avatar_url'] ??
          customerProfile['customer_photo_url'] ??
          customerProfile['photo_url'] ??
          customerProfile['photo']);
      if (parseString(map['avatar_url']).isEmpty && profileAvatar.isNotEmpty) {
        map['avatar_url'] = profileAvatar;
      }
      if (parseString(map['customer_photo_url']).isEmpty &&
          profileAvatar.isNotEmpty) {
        map['customer_photo_url'] = profileAvatar;
      }
    }
    _normalizeUrlKeys(map, [
      'avatar_url',
      'customer_avatar_url',
      'staff_avatar_url',
      'customer_photo_url',
      'customer_photo',
      'staff_photo_url',
      'staff_photo',
    ]);

    final customer = parseMap(map['customer']);
    if (customer.isNotEmpty) {
      final customerMap = Map<String, dynamic>.from(customer);
      _normalizeUrlKeys(customerMap,
          ['avatar_url', 'photo_url', 'profile_photo_url', 'photo']);
      map['customer'] = customerMap;
    }

    final staff = parseMap(map['staff']);
    if (staff.isNotEmpty) {
      final staffMap = Map<String, dynamic>.from(staff);
      _normalizeUrlKeys(
          staffMap, ['avatar_url', 'photo_url', 'profile_photo_url', 'photo']);
      map['staff'] = staffMap;
    }

    return map;
  }

  void _normalizeUrlKeys(Map<String, dynamic> map, List<String> keys) {
    for (final key in keys) {
      final value = parseString(map[key]);
      if (value.isNotEmpty) {
        map[key] = _client.resolvePublicUrl(value);
      }
    }
  }
}
