import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:open_filex/open_filex.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../../../../providers/auth_provider.dart';
import '../../../../providers/chat_provider.dart';
import '../../../../core/network/api_error_helper.dart';
import '../../../../core/routing/app_router.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../shared/widgets/state_widgets.dart';
import '../../../location/data/location_request_repository.dart';
import '../../../staff/presentation/screens/staff_loans_screen.dart'
    show openCollectionPaymentForLoan;
import '../../domain/models/chat_channel.dart';
import '../../domain/models/chat_message_model.dart';
import '../widgets/attachment_bottom_sheet.dart';
import '../widgets/chat_avatar.dart';
import '../widgets/file_message_widget.dart';
import '../widgets/image_message_widget.dart';
import '../widgets/location_message_widget.dart';
import '../widgets/messenger_bubble.dart';
import '../widgets/voice_message_bubble.dart';
import '../widgets/voice_preview_bar.dart';
import '../widgets/voice_record_button.dart';
import 'chat_location_preview_screen.dart';

class ChatDetailScreen extends StatefulWidget {
  const ChatDetailScreen({
    super.key,
    required this.threadId,
    required this.isCustomer,
    this.channel = ChatChannel.live,
    this.embedded = false,
  });

  final int threadId;
  final bool isCustomer;
  final ChatChannel channel;
  final bool embedded;

  @override
  State<ChatDetailScreen> createState() => _ChatDetailScreenState();
}

class _ChatDetailScreenState extends State<ChatDetailScreen> {
  final _text = TextEditingController();
  final _picker = ImagePicker();
  final _scrollController = ScrollController();
  bool _autoScroll = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final provider = context.read<ChatProvider>();
      await provider.loadThreadDetail(widget.threadId,
          isCustomer: widget.isCustomer,
          channel: widget.channel,
          keepOldMessagesOnError: false);
      provider.startPolling(widget.threadId,
          isCustomer: widget.isCustomer, channel: widget.channel);
      await provider.markRead(widget.threadId,
          isCustomer: widget.isCustomer, channel: widget.channel);
      _scheduleScrollToBottom(force: true);
    });
    _scrollController.addListener(() {
      if (!_scrollController.hasClients) return;
      final max = _scrollController.position.maxScrollExtent;
      _autoScroll = (max - _scrollController.offset) < 120;
    });
  }

  @override
  void dispose() {
    context.read<ChatProvider>().stopPolling();
    _text.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ChatProvider>();
    final auth = context.watch<AuthProvider>();
    final thread = provider.currentThread;
    final title =
        thread?.displayName.isNotEmpty == true ? thread!.displayName : 'Chat';
    final subtitle = thread?.displaySubtitle ?? '';
    final avatarUrl = thread?.avatarUrl ?? '';
    final isOnline = thread?.isOnline ?? false;

    final items = _buildMessageWidgets(context, provider, auth);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_autoScroll) _scheduleScrollToBottom();
    });

    return Scaffold(
      backgroundColor: const Color(0xFFA9D5A1),
      appBar: AppBar(
        automaticallyImplyLeading: !widget.embedded,
        backgroundColor: const Color(0xFFDDEFD7),
        surfaceTintColor: const Color(0xFFDDEFD7),
        elevation: 0,
        titleSpacing: widget.embedded ? 12 : 0,
        leading: widget.embedded
            ? null
            : Padding(
                padding: const EdgeInsets.only(left: 8),
                child: CircleAvatar(
                  backgroundColor: Colors.white.withValues(alpha: 0.86),
                  child: BackButton(color: Colors.grey.shade900),
                ),
              ),
        title: Container(
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.82),
            borderRadius: BorderRadius.circular(28),
          ),
          child: Row(
            children: [
              ChatAvatar(
                size: 42,
                name: title,
                avatarUrl: avatarUrl,
                isOnline: isOnline,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFF111827),
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      subtitle.isNotEmpty
                          ? subtitle
                          : (isOnline ? 'online' : 'last seen recently'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.grey.shade600,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          IconButton.filledTonal(
            tooltip: 'Refresh',
            onPressed: () async {
              await provider.loadThreadDetail(
                widget.threadId,
                isCustomer: widget.isCustomer,
                channel: widget.channel,
              );
              await provider.markRead(
                widget.threadId,
                isCustomer: widget.isCustomer,
                channel: widget.channel,
              );
              _scheduleScrollToBottom(force: true);
            },
            icon: const Icon(Icons.refresh),
            style: IconButton.styleFrom(
              backgroundColor: Colors.white.withValues(alpha: 0.86),
              foregroundColor: Colors.grey.shade900,
            ),
          ),
          if (!widget.isCustomer && !widget.channel.isTelegram)
            PopupMenuButton<String>(
              onSelected: (v) async {
                if (v == 'close') {
                  await provider.closeThread(widget.threadId);
                } else if (v == 'reopen') {
                  await provider.reopenThread(widget.threadId);
                } else if (v == 'assign') {
                  final staffId = await _promptAssignStaffId();
                  if (staffId != null) {
                    await provider.assignStaff(widget.threadId, staffId);
                  }
                } else if (v == 'request_location' &&
                    thread?.customerId != null) {
                  try {
                    final req = await context
                        .read<LocationRequestRepository>()
                        .createStaffRequest(
                          customerId: thread!.customerId!,
                          locationId: thread.locationId ??
                              auth.activeLocationId,
                          loanId: thread.loanId,
                          threadId: thread.id,
                          mode: 'live',
                          durationMinutes: 15,
                          reason: 'Requested from chat',
                        );
                    if (!context.mounted) return;
                    AppSnackBar.showSuccess(
                        context, 'Location request sent');
                    context.push(
                      AppRoutes.staffGps,
                      extra: {
                        'requestId': req.id,
                        'customerName': title,
                      },
                    );
                  } catch (e) {
                    if (!context.mounted) return;
                    AppSnackBar.showError(context, extractApiMessage(e));
                  }
                }
              },
              itemBuilder: (_) => [
                if (auth.hasPermission('loan.location.request') &&
                    thread?.customerId != null)
                  const PopupMenuItem(
                    value: 'request_location',
                    child: Text('Request Live Location'),
                  ),
                if (auth.hasPermission('loan.chat.assign'))
                  const PopupMenuItem(
                      value: 'assign', child: Text('Assign staff')),
                if (auth.hasPermission('loan.chat.close')) ...[
                  const PopupMenuItem(
                      value: 'close', child: Text('Close thread')),
                  const PopupMenuItem(
                      value: 'reopen', child: Text('Reopen thread')),
                ],
              ],
            ),
        ],
      ),
      body: Stack(
        children: [
          const Positioned.fill(child: _TelegramChatBackdrop()),
          Column(
            children: [
              if (provider.error != null && provider.messages.isEmpty)
                ErrorStateWidget(
                  message: provider.error!,
                  onRetry: () => provider.loadThreadDetail(
                    widget.threadId,
                    isCustomer: widget.isCustomer,
                    channel: widget.channel,
                  ),
                ),
              Expanded(
                child: provider.detailLoading && provider.messages.isEmpty
                    ? const Center(child: CircularProgressIndicator())
                    : ListView.builder(
                        controller: _scrollController,
                        padding: const EdgeInsets.fromLTRB(10, 14, 10, 8),
                        itemCount: items.length,
                        itemBuilder: (context, index) => items[index],
                      ),
              ),
              if (thread?.typing == true) const _TypingIndicator(),
              if (provider.isRecording)
                _RecordingIndicator(seconds: provider.recordingDuration),
              if (provider.recordedAudioFile != null)
                VoicePreviewBar(
                  audioFile: provider.recordedAudioFile!,
                  durationSeconds: provider.recordedDuration,
                  onDelete: () => provider.cancelVoiceRecording(),
                  onSend: () async {
                    try {
                      await provider.sendRecordedVoice(
                        widget.threadId,
                        isCustomer: widget.isCustomer,
                        channel: widget.channel,
                      );
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Voice message sent')),
                      );
                      _scheduleScrollToBottom(force: true);
                    } catch (_) {
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content:
                              Text(provider.error ?? 'Failed to send voice'),
                        ),
                      );
                    }
                  },
                ),
              if (provider.uploading || provider.sending)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: LinearProgressIndicator(minHeight: 3),
                ),
              if (provider.uploadingAudio)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: LinearProgressIndicator(minHeight: 3),
                ),
              _buildQuickActions(provider, thread),
              _buildInput(provider),
            ],
          ),
        ],
      ),
    );
  }

  List<Widget> _buildMessageWidgets(
      BuildContext context, ChatProvider provider, AuthProvider auth) {
    final list = provider.messages;
    final out = <Widget>[];
    final availableWidth = MediaQuery.sizeOf(context).width;
    final maxBubbleWidth = (availableWidth * (widget.embedded ? 0.58 : 0.74))
        .clamp(220.0, 560.0)
        .toDouble();

    for (var i = 0; i < list.length; i++) {
      final msg = list[i];
      final prev = i > 0 ? list[i - 1] : null;
      final next = i < list.length - 1 ? list[i + 1] : null;

      final isOwn = _isOwnMessage(auth, msg);
      final prevOwn = prev == null ? null : _isOwnMessage(auth, prev);
      final nextOwn = next == null ? null : _isOwnMessage(auth, next);

      if (_shouldShowTimeSeparator(prev, msg)) {
        out.add(_TimeSeparator(label: _formatSeparatorLabel(msg.createdAt)));
      }

      final samePrevSender =
          prev != null && (prevOwn == isOwn) && (prev.senderId == msg.senderId);
      final sameNextSender =
          next != null && (nextOwn == isOwn) && (next.senderId == msg.senderId);

      final showTail = !sameNextSender || _minutesBetweenMsg(msg, next) > 5;
      final showTimeUnder = showTail;
      final showAvatar = !isOwn && showTail;

      out.add(
        Padding(
          padding: EdgeInsets.only(top: samePrevSender ? 3 : 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisAlignment:
                isOwn ? MainAxisAlignment.end : MainAxisAlignment.start,
            children: [
              if (!isOwn)
                SizedBox(
                  width: 42,
                  child: Align(
                    alignment: Alignment.bottomLeft,
                    child: showAvatar
                        ? ChatAvatar(
                            size: 28,
                            name: msg.senderName,
                            avatarUrl: msg.senderAvatarUrl,
                            isOnline: false,
                            showOnlineDot: false,
                          )
                        : const SizedBox(width: 28, height: 28),
                  ),
                ),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxBubbleWidth),
                child: Column(
                  crossAxisAlignment:
                      isOwn ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                  children: [
                    MessengerBubble(
                      isOwn: isOwn,
                      showTail: showTail,
                      showTime: showTimeUnder,
                      timeLabel: _formatTime(msg.createdAt),
                      onTap: () => _onBubbleTap(provider, msg),
                      child: _messageContent(provider, msg, isOwn: isOwn),
                    ),
                    if (isOwn && showTimeUnder) _buildStatusLine(msg),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return out;
  }

  Widget _buildStatusLine(ChatMessageModel msg) {
    final readAt = msg.readAt.trim();
    final deliveredAt = msg.deliveredAt.trim();
    final label = readAt.isNotEmpty
        ? 'Read'
        : (deliveredAt.isNotEmpty ? 'Delivered' : '');
    if (label.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Text(label,
          style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
    );
  }

  Widget _messageContent(ChatProvider provider, ChatMessageModel msg,
      {required bool isOwn}) {
    switch (msg.messageType) {
      case 'image':
        return ImageMessageWidget(
            url: msg.file?.url ?? '', onOpen: () => _openImage(msg));
      case 'file':
        return FileMessageWidget(
          name: msg.file?.name ?? 'File',
          sizeLabel: msg.file?.sizeLabel ?? '',
          isOwn: isOwn,
          onOpen: () => _openFile(provider, msg),
        );
      case 'audio':
        return VoiceMessageBubble(
          isOwn: isOwn,
          urlOrPath: msg.file?.url ?? '',
          durationSeconds: msg.audioDurationSeconds ?? 0,
        );
      case 'location':
        final loc = msg.location;
        return LocationMessageWidget(
          title: loc?.address ?? 'Location',
          subtitle: '${loc?.latitude ?? 0}, ${loc?.longitude ?? 0}',
          onOpen: () => _openLocation(msg),
          isOwn: isOwn,
        );
      default:
        return Text(msg.message);
    }
  }

  Widget _buildQuickActions(
    ChatProvider provider,
    dynamic thread,
  ) {
    final canSendInvoice = !widget.isCustomer &&
        widget.channel.isTelegram &&
        thread?.loanId is int &&
        thread.loanId > 0;
    final canAddPayment =
        !widget.isCustomer && thread?.loanId is int && thread.loanId > 0;
    final showPay = widget.isCustomer;
    if (!canSendInvoice && !canAddPayment && !showPay) {
      return const SizedBox.shrink();
    }

    return SizedBox(
      height: 46,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        children: [
          if (canSendInvoice)
            OutlinedButton.icon(
              onPressed: provider.sending
                  ? null
                  : () async {
                      final imageMode = await _chooseInvoiceMode();
                      if (imageMode == null || !mounted) return;
                      await provider.sendInvoiceImage(
                        widget.threadId,
                        thread.loanId as int,
                        imageMode: imageMode,
                      );
                      if (!mounted) return;
                      final message = provider.error;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(message ?? 'Invoice sent'),
                        ),
                      );
                      if (message == null) {
                        _scheduleScrollToBottom(force: true);
                      }
                    },
              icon: const Icon(Icons.receipt_long_outlined, size: 18),
              label: const Text('Send invoice'),
            ),
          if (canAddPayment) ...[
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: () =>
                  openCollectionPaymentForLoan(context, thread.loanId as int),
              icon: const Icon(Icons.add_card_outlined, size: 18),
              label: const Text('Add payment'),
            ),
          ],
          if (showPay)
            OutlinedButton.icon(
              onPressed: () => context.push(AppRoutes.customerKhqr),
              icon: const Icon(Icons.payments_outlined, size: 18),
              label: const Text('Pay'),
            ),
        ],
      ),
    );
  }

  Future<String?> _chooseInvoiceMode() async {
    var selected = 'compressed';
    return showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('Send invoice as image'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment<String>(
                    value: 'compressed',
                    label: Text('Compressed'),
                    icon: Icon(Icons.compress),
                  ),
                  ButtonSegment<String>(
                    value: 'original',
                    label: Text('Original'),
                    icon: Icon(Icons.high_quality_outlined),
                  ),
                ],
                selected: {selected},
                onSelectionChanged: (value) =>
                    setState(() => selected = value.first),
              ),
              const SizedBox(height: 8),
              Text(
                selected == 'original'
                    ? 'Larger image with clearer details'
                    : 'Smaller image that sends faster',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, selected),
              child: const Text('Send'),
            ),
          ],
        ),
      ),
    );
  }

  void _onBubbleTap(ChatProvider provider, ChatMessageModel msg) {
    switch (msg.messageType) {
      case 'file':
        _openFile(provider, msg);
        break;
      case 'image':
        _openImage(msg);
        break;
      case 'location':
        _openLocation(msg);
        break;
      default:
        break;
    }
  }

  Widget _buildInput(ChatProvider provider) {
    final textEmpty = _text.text.trim().isEmpty;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      color: Colors.transparent,
      child: SafeArea(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Container(
                constraints: const BoxConstraints(minHeight: 50),
                padding: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.94),
                  borderRadius: BorderRadius.circular(25),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.10),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _text,
                        minLines: 1,
                        maxLines: 4,
                        onChanged: (_) {
                          setState(() {});
                          provider.sendTypingThrottled(
                            widget.threadId,
                            isCustomer: widget.isCustomer,
                            channel: widget.channel,
                          );
                        },
                        decoration: InputDecoration(
                          hintText: 'Message',
                          hintStyle: TextStyle(
                            color: Colors.grey.shade500,
                            fontSize: 16,
                          ),
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 14,
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Attach',
                      onPressed: () => _openAttachSheet(provider),
                      icon:
                          Icon(Icons.attach_file, color: Colors.grey.shade600),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            if (!textEmpty)
              IconButton(
                tooltip: 'Send',
                onPressed: provider.sending
                    ? null
                    : () => provider
                            .sendText(widget.threadId, _text.text,
                                isCustomer: widget.isCustomer,
                                channel: widget.channel)
                            .then((_) async {
                          _text.clear();
                          setState(() {});
                          await provider.markRead(widget.threadId,
                              isCustomer: widget.isCustomer,
                              channel: widget.channel);
                          _scheduleScrollToBottom(force: true);
                        }),
                icon: const Icon(Icons.send_rounded),
                style: IconButton.styleFrom(
                  backgroundColor: const Color(0xFF2AABEE),
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: Colors.grey.shade300,
                  minimumSize: const Size(50, 50),
                ),
              )
            else
              VoiceRecordButton(
                isRecording: provider.isRecording,
                onStart: () async {
                  try {
                    await provider.startVoiceRecording();
                  } catch (_) {
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(provider.error ?? 'Recording failed'),
                      ),
                    );
                  }
                },
                onStop: () async {
                  try {
                    await provider.stopVoiceRecording();
                  } catch (_) {
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(provider.error ?? 'Recording failed'),
                      ),
                    );
                  }
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _openAttachSheet(ChatProvider provider) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => AttachmentBottomSheet(
        onCamera: () async {
          final ok = await _ensurePermission(Permission.camera,
              title: 'Camera access');
          if (!ok) return;
          final picked = await _picker.pickImage(
              source: ImageSource.camera, imageQuality: 85);
          if (picked == null) return;
          await provider.sendImage(widget.threadId, File(picked.path),
              isCustomer: widget.isCustomer, channel: widget.channel);
          _scheduleScrollToBottom(force: true);
        },
        onGallery: () async {
          final ok = await _ensureGalleryPermission();
          if (!ok) return;
          final picked = await _picker.pickImage(
              source: ImageSource.gallery, imageQuality: 85);
          if (picked == null) return;
          await provider.sendImage(widget.threadId, File(picked.path),
              isCustomer: widget.isCustomer, channel: widget.channel);
          _scheduleScrollToBottom(force: true);
        },
        onFile: () async {
          final result = await FilePicker.platform.pickFiles(withData: false);
          final path = result?.files.single.path;
          if (path == null) return;
          await provider.sendFile(widget.threadId, File(path),
              isCustomer: widget.isCustomer, channel: widget.channel);
          _scheduleScrollToBottom(force: true);
        },
        onVoice: () async {
          try {
            await provider.startVoiceRecording();
          } catch (_) {
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(provider.error ?? 'Recording failed')));
          }
        },
        onLocation: () async {
          await _sendLocation(provider);
          _scheduleScrollToBottom(force: true);
        },
      ),
    );
  }

  Future<void> _sendLocation(ChatProvider provider) async {
    final ok = await _ensurePermission(Permission.locationWhenInUse,
        title: 'Location access');
    if (!ok) return;

    final enabled = await Geolocator.isLocationServiceEnabled();
    if (!enabled) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Location services are disabled')));
      return;
    }

    final pos = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
    );
    await provider.sendLocation(widget.threadId, pos.latitude, pos.longitude,
        isCustomer: widget.isCustomer, channel: widget.channel);
  }

  Future<void> _openFile(ChatProvider provider, ChatMessageModel msg) async {
    final url = msg.file?.url ?? '';
    if (url.isEmpty) return;
    final file = await provider.downloadAttachmentToTemp(
        url: url, filename: msg.file?.name);
    if (!mounted) return;
    if (file == null) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(provider.error ?? 'Download failed')));
      return;
    }
    await OpenFilex.open(file.path);
  }

  Future<void> _openImage(ChatMessageModel msg) async {
    final url = msg.file?.url ?? '';
    if (url.isEmpty || !mounted) return;
    await showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        insetPadding: const EdgeInsets.all(12),
        child: AspectRatio(
          aspectRatio: 1,
          child: ImageMessageWidget(
            url: url,
            onOpen: null,
            width: double.infinity,
            height: double.infinity,
            fit: BoxFit.contain,
          ),
        ),
      ),
    );
  }

  Future<void> _openLocation(ChatMessageModel msg) async {
    final loc = msg.location;
    if (loc == null || !mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatLocationPreviewScreen(
          latitude: loc.latitude,
          longitude: loc.longitude,
          address: loc.address,
        ),
      ),
    );
  }

  bool _isOwnMessage(AuthProvider auth, ChatMessageModel msg) {
    if (msg.isOwn) return true;
    final session = auth.session;
    if (session == null) {
      return widget.isCustomer
          ? msg.senderType == 'customer'
          : msg.senderType != 'customer';
    }
    final myId = session.user.id;
    if (session.userType == 'customer') {
      return msg.senderType == 'customer' && msg.senderId == myId;
    }
    final sender = msg.senderType.toLowerCase();
    final isStaffSide =
        sender == 'staff' || sender == 'admin' || sender == 'collector';
    return isStaffSide && msg.senderId == myId;
  }

  Future<int?> _promptAssignStaffId() async {
    final controller = TextEditingController();
    final result = await showDialog<int?>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Assign staff'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Staff ID'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              final id = int.tryParse(controller.text.trim());
              Navigator.pop(context, id);
            },
            child: const Text('Assign'),
          ),
        ],
      ),
    );
    return result;
  }

  void _scheduleScrollToBottom({bool force = false}) {
    if (!force && !_autoScroll) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    });
  }

  bool _shouldShowTimeSeparator(
      ChatMessageModel? prev, ChatMessageModel current) {
    if (prev == null) return true;
    final prevDt = _tryParseDate(prev.createdAt);
    final curDt = _tryParseDate(current.createdAt);
    if (prevDt == null || curDt == null) return false;
    if (prevDt.year != curDt.year ||
        prevDt.month != curDt.month ||
        prevDt.day != curDt.day) {
      return true;
    }
    return curDt.difference(prevDt) > const Duration(minutes: 30);
  }

  int _minutesBetweenMsg(ChatMessageModel a, ChatMessageModel? b) {
    if (b == null) return 999;
    final ad = _tryParseDate(a.createdAt);
    final bd = _tryParseDate(b.createdAt);
    if (ad == null || bd == null) return 999;
    return bd.difference(ad).inMinutes.abs();
  }

  DateTime? _tryParseDate(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return null;
    return DateTime.tryParse(s);
  }

  String _formatTime(String raw) {
    final dt = _tryParseDate(raw);
    if (dt == null) return raw;
    return DateFormat('h:mm a').format(dt.toLocal());
  }

  String _formatSeparatorLabel(String raw) {
    final dt = _tryParseDate(raw);
    if (dt == null) return raw;
    final now = DateTime.now();
    final local = dt.toLocal();
    final isToday = now.year == local.year &&
        now.month == local.month &&
        now.day == local.day;
    if (isToday) return 'Today';
    return DateFormat('MMM d').format(local);
  }

  Future<bool> _ensureGalleryPermission() async {
    // iOS: Photos permission. Android: Photos (API 33+) or Storage (older).
    final photosOk = await _ensurePermission(Permission.photos,
        title: 'Photos access', showDialogOnDenied: false);
    if (photosOk) return true;
    if (Platform.isAndroid) {
      return _ensurePermission(Permission.storage, title: 'Storage access');
    }
    // iOS: if Photos denied, show dialog to enable.
    return _ensurePermission(Permission.photos, title: 'Photos access');
  }

  Future<bool> _ensurePermission(
    Permission permission, {
    required String title,
    bool showDialogOnDenied = true,
  }) async {
    var status = await permission.status;
    if (status.isGranted) return true;

    status = await permission.request();
    if (status.isGranted) return true;

    if (!mounted) return false;

    final shouldOpenSettings =
        status.isPermanentlyDenied || status.isRestricted || status.isLimited;
    if (shouldOpenSettings && showDialogOnDenied) {
      await showDialog<void>(
        context: context,
        builder: (_) => AlertDialog(
          title: Text(title),
          content: const Text(
              'Permission is required. Please enable it in Settings to continue.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                Navigator.pop(context);
                await openAppSettings();
              },
              child: const Text('Open Settings'),
            ),
          ],
        ),
      );
      return false;
    }

    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('$title denied')));
    return false;
  }
}

class _TypingIndicator extends StatelessWidget {
  const _TypingIndicator();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFF0F2F5),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Text('typing…',
                style: TextStyle(
                    color: Colors.grey.shade700, fontStyle: FontStyle.italic)),
          ),
        ],
      ),
    );
  }
}

class _TelegramChatBackdrop extends StatelessWidget {
  const _TelegramChatBackdrop();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFE8F1CF),
            Color(0xFFB9DAB5),
            Color(0xFFE9F0D6),
          ],
        ),
      ),
      child: CustomPaint(painter: _TelegramPatternPainter()),
    );
  }
}

class _TelegramPatternPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.green.shade900.withValues(alpha: 0.035)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    const step = 96.0;
    for (var y = -20.0; y < size.height + step; y += step) {
      for (var x = -10.0; x < size.width + step; x += step) {
        final shift = ((y / step).round().isEven) ? 0.0 : 34.0;
        final cx = x + shift;
        canvas.drawCircle(Offset(cx, y), 12, paint);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(cx + 22, y + 18, 30, 18),
            const Radius.circular(9),
          ),
          paint,
        );
        canvas.drawLine(
          Offset(cx - 26, y + 34),
          Offset(cx - 2, y + 50),
          paint,
        );
        canvas.drawArc(
          Rect.fromCircle(center: Offset(cx + 18, y + 52), radius: 12),
          0.2,
          2.4,
          false,
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _RecordingIndicator extends StatelessWidget {
  const _RecordingIndicator({required this.seconds});
  final int seconds;

  @override
  Widget build(BuildContext context) {
    final m = (seconds ~/ 60).toString().padLeft(1, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.red.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                        color: Colors.red, shape: BoxShape.circle)),
                const SizedBox(width: 8),
                Text('Recording $m:$s',
                    style: const TextStyle(
                        color: Colors.red, fontWeight: FontWeight.w700)),
                const SizedBox(width: 10),
                Text('hold to record',
                    style: TextStyle(color: Colors.red.shade700)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TimeSeparator extends StatelessWidget {
  const _TimeSeparator({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.grey.shade200,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(label,
              style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey.shade700,
                  fontWeight: FontWeight.w600)),
        ),
      ),
    );
  }
}
