import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../core/network/realtime_socket_service.dart';
import '../core/services/firebase_chat_service.dart';
import '../features/chat/data/chat_repository.dart';
import '../features/chat/domain/models/chat_channel.dart';
import '../features/chat/domain/models/chat_message_model.dart';
import '../features/chat/domain/models/chat_thread_model.dart';
import '../features/chat/presentation/services/voice_recorder_service.dart';

class ChatProvider extends ChangeNotifier {
  ChatProvider(this._repo, {FirebaseChatService? firebaseChat})
      : _firebaseChat = firebaseChat;
  final ChatRepository _repo;
  FirebaseChatService? _firebaseChat;

  void attachFirebaseChat(FirebaseChatService firebaseChat) {
    _firebaseChat = firebaseChat;
  }

  bool get isFirebaseConnected => _firebaseChat?.isReady == true;

  bool inboxLoading = false;
  bool detailLoading = false;
  bool sending = false;
  bool uploading = false;
  bool recording = false;
  bool typingSending = false;
  bool isRecording = false;
  int recordingDuration = 0;
  File? recordedAudioFile;
  int recordedDuration = 0;
  bool uploadingAudio = false;
  String? error;

  List<ChatThreadModel> threads = const [];
  ChatThreadModel? currentThread;
  List<ChatMessageModel> messages = const [];

  Timer? _pollTimer;
  Timer? _recordTimer;
  StreamSubscription<Map<String, dynamic>>? _socketSub;
  StreamSubscription<int>? _firebaseThreadSub;
  RealtimeSocketService? _socket;
  int _pollThreadId = 0;
  bool _pollIsCustomer = true;
  ChatChannel _pollChannel = ChatChannel.live;
  DateTime? _lastTypingSentAt;

  // Voice services
  final _voiceRecorder = VoiceRecorderService();

  void attachRealtimeSocket(
    RealtimeSocketService socket, {
    required String baseUrl,
    String? token,
  }) {
    _socket = socket;
    socket.connect(baseUrl: baseUrl, bearerToken: token);
    _socketSub?.cancel();
    _socketSub = socket.events.listen((event) {
      final channel = event['channel']?.toString() ?? '';
      if (_pollThreadId > 0 && channel.contains('thread.$_pollThreadId')) {
        loadThreadDetail(
          _pollThreadId,
          isCustomer: _pollIsCustomer,
          channel: _pollChannel,
          keepOldMessagesOnError: true,
        );
      }
    });
  }

  Future<void> loadThreads({
    required bool isCustomer,
    ChatChannel channel = ChatChannel.live,
    int? locationId,
    String? scope,
  }) async {
    inboxLoading = true;
    error = null;
    notifyListeners();
    try {
      final res = isCustomer
          ? await _repo.getCustomerChats(channel: channel)
          : await _repo.getStaffChats(
              channel: channel,
              locationId: locationId,
              scope: scope,
            );
      threads =
          res.map((t) => _normalizeThread(t, isCustomer: isCustomer)).toList();
      if (!isCustomer && channel == ChatChannel.live) {
        threads = _mergeDuplicateCustomerThreadsForStaff(threads);
      }
    } catch (e, stack) {
      debugPrint(e.toString());
      debugPrint(stack.toString());
      error = e.toString();
    } finally {
      inboxLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadThread(
    int threadId, {
    required bool isCustomer,
    ChatChannel channel = ChatChannel.live,
    bool keepOldMessagesOnError = true,
  }) =>
      loadThreadDetail(threadId,
          isCustomer: isCustomer,
          channel: channel,
          keepOldMessagesOnError: keepOldMessagesOnError);

  Future<void> loadThreadDetail(
    int threadId, {
    required bool isCustomer,
    ChatChannel channel = ChatChannel.live,
    bool keepOldMessagesOnError = true,
  }) async {
    detailLoading = true;
    error = null;
    notifyListeners();
    final oldMessages = messages;
    try {
      final detail = isCustomer
          ? await _repo.getCustomerChatDetail(threadId, channel: channel)
          : await _repo.getStaffChatDetail(threadId, channel: channel);
      final t = detail.thread;
      currentThread = _normalizeThread(t, isCustomer: isCustomer);
      messages = detail.messages;
    } catch (e, stack) {
      debugPrint(e.toString());
      debugPrint(stack.toString());
      error = e.toString();
      if (keepOldMessagesOnError) {
        messages = oldMessages;
      } else {
        messages = const [];
      }
    } finally {
      detailLoading = false;
      notifyListeners();
    }
  }

  Future<void> markRead(
    int threadId, {
    required bool isCustomer,
    ChatChannel channel = ChatChannel.live,
  }) async {
    try {
      await _repo.markRead(threadId, isCustomer: isCustomer, channel: channel);
    } catch (e, stack) {
      debugPrint(e.toString());
      debugPrint(stack.toString());
    }
  }

  void startPolling(
    int threadId, {
    required bool isCustomer,
    ChatChannel channel = ChatChannel.live,
  }) {
    stopPolling();
    _pollThreadId = threadId;
    _pollIsCustomer = isCustomer;
    _pollChannel = channel;
    _socket?.subscribe('private-loan.chat.thread.$threadId');
    _firebaseThreadSub =
        _firebaseChat?.watchThreadUpdates(threadId).listen((_) async {
      if (_pollThreadId != threadId) return;
      await loadThreadDetail(
        threadId,
        isCustomer: _pollIsCustomer,
        channel: _pollChannel,
        keepOldMessagesOnError: true,
      );
      await markRead(
        threadId,
        isCustomer: _pollIsCustomer,
        channel: _pollChannel,
      );
    });
    _pollTimer = Timer.periodic(
      Duration(
        seconds: (_socket?.isConnected == true || isFirebaseConnected) ? 20 : 5,
      ),
      (_) async {
        await loadThreadDetail(_pollThreadId,
            isCustomer: _pollIsCustomer,
            channel: _pollChannel,
            keepOldMessagesOnError: true);
        await markRead(_pollThreadId,
            isCustomer: _pollIsCustomer, channel: _pollChannel);
      },
    );
  }

  void stopPolling() {
    if (_pollThreadId > 0) {
      _socket?.unsubscribe('private-loan.chat.thread.$_pollThreadId');
    }
    _firebaseThreadSub?.cancel();
    _firebaseThreadSub = null;
    _pollTimer?.cancel();
    _pollTimer = null;
    _pollThreadId = 0;
  }

  Future<void> _mirrorCreatedMessage(
    int threadId,
    ChatMessageModel created, {
    required bool isCustomer,
  }) async {
    await _firebaseChat?.mirrorSentMessage(
      threadId: threadId,
      messageId: created.id,
      senderType: isCustomer ? 'customer' : 'staff',
      senderId: created.senderId,
      message: created.message,
      messageType: created.messageType,
      attachmentUrl: created.file?.url,
    );
  }

  @override
  void dispose() {
    stopPolling();
    _socketSub?.cancel();
    _recordTimer?.cancel();
    _voiceRecorder.dispose();
    super.dispose();
  }

  Future<void> sendTypingThrottled(
    int threadId, {
    required bool isCustomer,
    ChatChannel channel = ChatChannel.live,
  }) async {
    final now = DateTime.now();
    final last = _lastTypingSentAt;
    if (last != null && now.difference(last) < const Duration(seconds: 3)) {
      return;
    }
    _lastTypingSentAt = now;
    typingSending = true;
    notifyListeners();
    try {
      await _repo.sendTyping(threadId,
          isCustomer: isCustomer, channel: channel);
    } catch (e, stack) {
      debugPrint(e.toString());
      debugPrint(stack.toString());
      // typing is best-effort; do not surface error to UI.
    } finally {
      typingSending = false;
      notifyListeners();
    }
  }

  Future<void> sendText(
    int threadId,
    String text, {
    required bool isCustomer,
    ChatChannel channel = ChatChannel.live,
  }) async {
    if (text.trim().isEmpty) return;
    sending = true;
    error = null;
    notifyListeners();
    try {
      final created = await _repo.sendTextMessage(threadId, text.trim(),
          isCustomer: isCustomer, channel: channel);
      await _mirrorCreatedMessage(threadId, created, isCustomer: isCustomer);
      await loadThreadDetail(threadId,
          isCustomer: isCustomer,
          channel: channel,
          keepOldMessagesOnError: true);
      await markRead(threadId, isCustomer: isCustomer, channel: channel);
    } catch (e, stack) {
      debugPrint(e.toString());
      debugPrint(stack.toString());
      error = e.toString();
    } finally {
      sending = false;
      notifyListeners();
    }
  }

  Future<void> sendImage(
    int threadId,
    File image, {
    String? message,
    required bool isCustomer,
    ChatChannel channel = ChatChannel.live,
  }) async {
    uploading = true;
    error = null;
    notifyListeners();
    try {
      final created = await _repo.sendImageMessage(threadId, image,
          message: message, isCustomer: isCustomer, channel: channel);
      await _mirrorCreatedMessage(threadId, created, isCustomer: isCustomer);
      await loadThreadDetail(threadId,
          isCustomer: isCustomer,
          channel: channel,
          keepOldMessagesOnError: true);
      await markRead(threadId, isCustomer: isCustomer, channel: channel);
    } catch (e, stack) {
      debugPrint(e.toString());
      debugPrint(stack.toString());
      error = e.toString();
    } finally {
      uploading = false;
      notifyListeners();
    }
  }

  Future<void> sendFile(
    int threadId,
    File file, {
    String? message,
    required bool isCustomer,
    ChatChannel channel = ChatChannel.live,
  }) async {
    uploading = true;
    error = null;
    notifyListeners();
    try {
      final created = await _repo.sendFileMessage(threadId, file,
          message: message, isCustomer: isCustomer, channel: channel);
      await _mirrorCreatedMessage(threadId, created, isCustomer: isCustomer);
      await loadThreadDetail(threadId,
          isCustomer: isCustomer,
          channel: channel,
          keepOldMessagesOnError: true);
      await markRead(threadId, isCustomer: isCustomer, channel: channel);
    } catch (e, stack) {
      debugPrint(e.toString());
      debugPrint(stack.toString());
      error = e.toString();
    } finally {
      uploading = false;
      notifyListeners();
    }
  }

  Future<void> sendAudioFile(
    int threadId,
    File audio, {
    required int durationSeconds,
    required bool isCustomer,
    ChatChannel channel = ChatChannel.live,
    String? localUuid,
  }) async {
    uploadingAudio = true;
    error = null;
    notifyListeners();
    try {
      final created = await _repo.sendAudioMessage(
        threadId,
        audio,
        durationSeconds: durationSeconds,
        isCustomer: isCustomer,
        channel: channel,
        localUuid: localUuid,
      );
      await _mirrorCreatedMessage(threadId, created, isCustomer: isCustomer);
      messages = [...messages, created];
      await markRead(threadId, isCustomer: isCustomer, channel: channel);
      await loadThreads(isCustomer: isCustomer, channel: channel);
    } catch (e, stack) {
      debugPrint(e.toString());
      debugPrint(stack.toString());
      error = e.toString();
      rethrow;
    } finally {
      uploadingAudio = false;
      notifyListeners();
    }
  }

  Future<void> startVoiceRecording() async {
    error = null;
    notifyListeners();
    try {
      await _voiceRecorder.startRecording();
      isRecording = true;
      recordingDuration = 0;
      recordedAudioFile = null;
      recordedDuration = 0;
      notifyListeners();
      _recordTimer?.cancel();
      _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        recordingDuration = _voiceRecorder.getDurationSeconds();
        notifyListeners();
      });
    } catch (e, stack) {
      debugPrint(e.toString());
      debugPrint(stack.toString());
      error = e.toString();
      isRecording = false;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> stopVoiceRecording() async {
    _recordTimer?.cancel();
    _recordTimer = null;
    try {
      final path = await _voiceRecorder.stopRecording();
      isRecording = false;
      recordingDuration = 0;
      if (path == null || path.isEmpty) {
        recordedAudioFile = null;
        recordedDuration = 0;
      } else {
        recordedAudioFile = File(path);
        recordedDuration = _voiceRecorder.getLastDurationSeconds();
        if (recordedDuration <= 0) recordedDuration = 1;
      }
      notifyListeners();
    } catch (e) {
      isRecording = false;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> cancelVoiceRecording() async {
    _recordTimer?.cancel();
    _recordTimer = null;
    await _voiceRecorder.cancelRecording();
    isRecording = false;
    recordingDuration = 0;
    recordedAudioFile = null;
    recordedDuration = 0;
    notifyListeners();
  }

  Future<void> sendRecordedVoice(
    int threadId, {
    required bool isCustomer,
    ChatChannel channel = ChatChannel.live,
    String? localUuid,
  }) async {
    final file = recordedAudioFile;
    final duration = recordedDuration;
    if (file == null) return;
    try {
      await sendAudioFile(threadId, file,
          durationSeconds: duration > 0 ? duration : 1,
          isCustomer: isCustomer,
          channel: channel,
          localUuid: localUuid);
      recordedAudioFile = null;
      recordedDuration = 0;
      notifyListeners();
    } catch (_) {
      rethrow;
    }
  }

  Future<void> sendLocation(
    int threadId,
    double lat,
    double lng, {
    String? address,
    String? message,
    required bool isCustomer,
    ChatChannel channel = ChatChannel.live,
  }) async {
    sending = true;
    error = null;
    notifyListeners();
    try {
      final created = await _repo.sendLocationMessage(threadId, lat, lng,
          address: address,
          message: message,
          isCustomer: isCustomer,
          channel: channel);
      await _mirrorCreatedMessage(threadId, created, isCustomer: isCustomer);
      await loadThreadDetail(threadId,
          isCustomer: isCustomer,
          channel: channel,
          keepOldMessagesOnError: true);
      await markRead(threadId, isCustomer: isCustomer, channel: channel);
    } catch (e, stack) {
      debugPrint(e.toString());
      debugPrint(stack.toString());
      error = e.toString();
    } finally {
      sending = false;
      notifyListeners();
    }
  }

  Future<void> sendInvoiceImage(
    int threadId,
    int loanId, {
    String? message,
    String imageMode = 'compressed',
  }) async {
    sending = true;
    error = null;
    notifyListeners();
    try {
      final created = await _repo.sendInvoiceImage(threadId, loanId,
          message: message, imageMode: imageMode);
      await _mirrorCreatedMessage(threadId, created, isCustomer: false);
      await loadThreadDetail(
        threadId,
        isCustomer: false,
        channel: ChatChannel.live,
        keepOldMessagesOnError: true,
      );
    } catch (e, stack) {
      debugPrint(e.toString());
      debugPrint(stack.toString());
      error = e.toString();
    } finally {
      sending = false;
      notifyListeners();
    }
  }

  Future<int?> createCustomerChat(
      {int? loanId,
      int? staffId,
      String? subject,
      String type = 'customer_staff'}) async {
    error = null;
    notifyListeners();
    try {
      // Prevent creating multiple empty duplicate threads for the same chat type.
      // Reuse an existing open thread with no last message.
      final existing = threads
          .where((t) => t.type.toLowerCase() == type.toLowerCase())
          .where((t) => t.status.toLowerCase() != 'closed')
          .where((t) => t.lastMessage.trim().isEmpty)
          .toList();
      if (existing.isNotEmpty) {
        existing.sort((a, b) => _compareThreadRecency(b, a));
        return existing.first.id;
      }

      final thread = await _repo.createCustomerChat(
        loanId: loanId,
        staffId: staffId,
        subject: subject,
        type: type,
        priority: 'normal',
      );
      return thread.id;
    } catch (e, stack) {
      debugPrint(e.toString());
      debugPrint(stack.toString());
      error = e.toString();
      notifyListeners();
      return null;
    }
  }

  Future<int?> createStaffChat({
    required int customerId,
    ChatChannel channel = ChatChannel.live,
    int? loanId,
    int? staffId,
    String? subject,
    String type = 'customer_staff',
  }) async {
    error = null;
    notifyListeners();
    try {
      final thread = await _repo.createStaffChat(
        customerId: customerId,
        loanId: loanId,
        staffId: staffId,
        subject: subject,
        type: type,
        priority: 'normal',
        channel: channel,
      );
      return thread.id;
    } catch (e, stack) {
      debugPrint(e.toString());
      debugPrint(stack.toString());
      error = e.toString();
      notifyListeners();
      return null;
    }
  }

  Future<void> closeThread(int threadId) async {
    detailLoading = true;
    error = null;
    notifyListeners();
    try {
      await _repo.closeThread(threadId);
      await loadThreadDetail(threadId,
          isCustomer: false, keepOldMessagesOnError: true);
    } catch (e, stack) {
      debugPrint(e.toString());
      debugPrint(stack.toString());
      error = e.toString();
    } finally {
      detailLoading = false;
      notifyListeners();
    }
  }

  Future<bool> closeThreadFromInbox(int threadId) async {
    if (threads.isEmpty) return false;
    detailLoading = true;
    error = null;
    notifyListeners();
    try {
      await _repo.closeThread(threadId);
      await loadThreads(isCustomer: false);
      return true;
    } catch (e, stack) {
      debugPrint(e.toString());
      debugPrint(stack.toString());
      error = e.toString();
      return false;
    } finally {
      detailLoading = false;
      notifyListeners();
    }
  }

  Future<void> reopenThread(int threadId) async {
    detailLoading = true;
    error = null;
    notifyListeners();
    try {
      await _repo.reopenThread(threadId);
      await loadThreadDetail(threadId,
          isCustomer: false, keepOldMessagesOnError: true);
    } catch (e, stack) {
      debugPrint(e.toString());
      debugPrint(stack.toString());
      error = e.toString();
    } finally {
      detailLoading = false;
      notifyListeners();
    }
  }

  Future<void> assignStaff(int threadId, int staffId) async {
    detailLoading = true;
    error = null;
    notifyListeners();
    try {
      await _repo.assignStaff(threadId, staffId);
      await loadThreadDetail(threadId,
          isCustomer: false, keepOldMessagesOnError: true);
    } catch (e, stack) {
      debugPrint(e.toString());
      debugPrint(stack.toString());
      error = e.toString();
    } finally {
      detailLoading = false;
      notifyListeners();
    }
  }

  Future<File?> downloadAttachmentToTemp(
      {required String url, String? filename}) async {
    uploading = true;
    error = null;
    notifyListeners();
    try {
      return await _repo.downloadAttachmentToTemp(url: url, filename: filename);
    } catch (e, stack) {
      debugPrint(e.toString());
      debugPrint(stack.toString());
      error = e.toString();
      return null;
    } finally {
      uploading = false;
      notifyListeners();
    }
  }

  Future<int> removeEmptyThreads({required bool isCustomer}) async {
    if (isCustomer) return 0;
    final targets = threads.where((t) => t.lastMessage.trim().isEmpty).toList();
    var removed = 0;
    for (final t in targets) {
      try {
        await _repo.deleteEmptyThread(t.id);
        removed++;
      } catch (e, stack) {
        debugPrint(e.toString());
        debugPrint(stack.toString());
      }
    }
    if (removed > 0) {
      await loadThreads(isCustomer: false);
    }
    return removed;
  }

  Future<bool> deleteEmptyThread(int threadId) async {
    try {
      await _repo.deleteThread(threadId);
      threads = threads.where((t) => t.id != threadId).toList();
      notifyListeners();
      return true;
    } catch (e, stack) {
      debugPrint(e.toString());
      debugPrint(stack.toString());
      error = e.toString();
      notifyListeners();
      return false;
    }
  }

  Future<bool> deleteThread(int threadId) => deleteEmptyThread(threadId);

  ChatThreadModel _normalizeThread(ChatThreadModel t,
      {required bool isCustomer}) {
    // Ensure displayName/displaySubtitle match current viewer context.
    // Backend may return a generic display_name; we normalize here.
    final displayName = isCustomer
        ? (t.staffName.isNotEmpty
            ? t.staffName
            : (t.displayName.isNotEmpty ? t.displayName : 'Support'))
        : (t.customerName.isNotEmpty
            ? t.customerName
            : (t.displayName.isNotEmpty ? t.displayName : 'Customer'));
    final subtitle =
        t.loanNumber.isNotEmpty ? 'Loan: ${t.loanNumber}' : t.displaySubtitle;

    // Ensure avatar is consistent with displayName (prefer counterparty avatar).
    final avatarUrl = t.avatarUrl.isNotEmpty
        ? t.avatarUrl
        : (isCustomer ? t.staffPhotoUrl : t.customerPhotoUrl);

    return ChatThreadModel(
      id: t.id,
      threadNumber: t.threadNumber,
      customerId: t.customerId,
      customerName: t.customerName,
      customerPhone: t.customerPhone,
      customerPhotoUrl: t.customerPhotoUrl,
      staffId: t.staffId,
      staffName: t.staffName,
      staffEmail: t.staffEmail,
      staffPhotoUrl: t.staffPhotoUrl,
      loanId: t.loanId,
      loanNumber: t.loanNumber,
      invoiceNo: t.invoiceNo,
      subject: t.subject,
      type: t.type,
      status: t.status,
      priority: t.priority,
      lastMessage: t.lastMessage,
      lastMessageType: t.lastMessageType,
      lastMessageAt: t.lastMessageAt,
      unreadCount: t.unreadCount,
      displayName: displayName,
      displaySubtitle: subtitle,
      avatarUrl: avatarUrl,
      isOnline: t.isOnline,
      isPinned: t.isPinned,
      isMuted: t.isMuted,
      typing: t.typing,
      messageCount: t.messageCount,
      canDelete: t.canDelete,
    );
  }

  List<ChatThreadModel> _mergeDuplicateCustomerThreadsForStaff(
      List<ChatThreadModel> input) {
    // Staff inbox can contain duplicate customer threads (often empty). Merge by (type + customer + loan).
    final byKey = <String, List<ChatThreadModel>>{};
    for (final t in input) {
      final type = t.type.toLowerCase();
      if (!type.startsWith('customer_')) continue;
      final key = '$type|c:${t.customerId ?? 0}|l:${t.loanId ?? 0}';
      (byKey[key] ??= <ChatThreadModel>[]).add(t);
    }

    if (byKey.isEmpty) return input;

    final merged = <ChatThreadModel>[];
    final usedIds = <int>{};

    for (final entry in byKey.entries) {
      final group = entry.value;
      if (group.length <= 1) continue;

      group.sort(_compareThreadRecency);
      final keep = group.first;
      usedIds.addAll(group.map((e) => e.id));

      final mergedThread = ChatThreadModel(
        id: keep.id,
        threadNumber: keep.threadNumber,
        customerId: keep.customerId,
        customerName: keep.customerName,
        customerPhone: keep.customerPhone,
        customerPhotoUrl: keep.customerPhotoUrl,
        staffId: keep.staffId,
        staffName: keep.staffName,
        staffEmail: keep.staffEmail,
        staffPhotoUrl: keep.staffPhotoUrl,
        loanId: keep.loanId,
        loanNumber: keep.loanNumber,
        invoiceNo: keep.invoiceNo,
        subject: keep.subject,
        type: keep.type,
        status: keep.status,
        priority: keep.priority,
        lastMessage: keep.lastMessage,
        lastMessageType: keep.lastMessageType,
        lastMessageAt: keep.lastMessageAt,
        unreadCount: group.fold<int>(0, (sum, t) => sum + t.unreadCount),
        displayName: keep.displayName,
        displaySubtitle: keep.displaySubtitle,
        avatarUrl: keep.avatarUrl,
        isOnline: group.any((t) => t.isOnline),
        isPinned: group.any((t) => t.isPinned),
        isMuted: group.any((t) => t.isMuted),
        typing: group.any((t) => t.typing),
        messageCount: group.fold<int>(0, (sum, t) => sum + t.messageCount),
        canDelete: group.any((t) => t.canDelete),
      );

      merged.add(mergedThread);
    }

    // Add non-merged or ungrouped threads back in.
    for (final t in input) {
      if (usedIds.contains(t.id)) continue;
      merged.add(t);
    }

    merged.sort(_compareThreadRecency);
    return merged;
  }

  int _compareThreadRecency(ChatThreadModel a, ChatThreadModel b) {
    final ad = DateTime.tryParse(a.lastMessageAt);
    final bd = DateTime.tryParse(b.lastMessageAt);
    if (ad != null && bd != null) return bd.compareTo(ad);
    if (ad != null) return -1;
    if (bd != null) return 1;
    // Fallback: prefer non-empty last message, then higher id.
    final am = a.lastMessage.trim().isNotEmpty;
    final bm = b.lastMessage.trim().isNotEmpty;
    if (am != bm) return bm ? 1 : -1;
    return b.id.compareTo(a.id);
  }
}
