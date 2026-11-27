import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../../core/routing/app_router.dart';
import '../../../../providers/auth_provider.dart';
import '../../../../providers/chat_provider.dart';
import '../../../../shared/widgets/state_widgets.dart';
import '../../domain/models/chat_channel.dart';
import '../../domain/models/chat_thread_model.dart';
import '../widgets/chat_avatar.dart';
import 'chat_detail_screen.dart';

enum _InboxFilter {
  all,
  unread,
  staff,
  collector,
  admin,
  customer,
  group,
  archived,
  folder,
}

class ChatInboxScreen extends StatefulWidget {
  const ChatInboxScreen({super.key, required this.isCustomer});

  final bool isCustomer;

  @override
  State<ChatInboxScreen> createState() => _ChatInboxScreenState();
}

class _ChatInboxScreenState extends State<ChatInboxScreen> {
  final _search = TextEditingController();
  final List<_ChatFolder> _folders = [];
  Box<dynamic>? _folderBox;
  _InboxFilter _filter = _InboxFilter.all;
  final ChatChannel _channel = ChatChannel.telegram;
  String? _selectedFolderId;
  int? _selectedThreadId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadThreads();
      _loadFolders();
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ChatProvider>();
    final allThreads = provider.threads;
    final threads = _applyFilters(allThreads);
    final wideStaffLayout =
        !widget.isCustomer && MediaQuery.sizeOf(context).width >= 900;

    if (wideStaffLayout && _selectedThreadId == null && threads.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _selectedThreadId != null) return;
        for (final thread in threads) {
          if (thread.id <= 0) continue;
          _selectThread(context, thread);
          break;
        }
      });
    }

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: _buildAppBar(wideStaffLayout),
      body: wideStaffLayout
          ? _buildWideStaffBody(provider, allThreads, threads)
          : _buildNarrowBody(provider, allThreads, threads),
    );
  }

  PreferredSizeWidget _buildAppBar(bool wideStaffLayout) {
    const title = 'Telegram';
    return AppBar(
      automaticallyImplyLeading: !wideStaffLayout,
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.white,
      elevation: 0,
      titleSpacing: 12,
      title: const Row(
        children: [
          SizedBox(
            width: 44,
            height: 44,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Color(0x1F2AABEE),
                shape: BoxShape.circle,
                border: Border.fromBorderSide(
                  BorderSide(color: Color(0x592AABEE), width: 2),
                ),
              ),
              child: Icon(Icons.telegram, color: Color(0xFF2AABEE)),
            ),
          ),
          SizedBox(width: 12),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Color(0xFF2AABEE),
                fontSize: 28,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
      actions: [
        IconButton(
          tooltip: 'Create folder',
          onPressed: _showFolderNameDialog,
          icon: const Icon(Icons.create_new_folder_outlined),
          color: const Color(0xFF2AABEE),
        ),
        IconButton(
          tooltip: 'Refresh',
          onPressed: _loadThreads,
          icon: const Icon(Icons.refresh),
          color: const Color(0xFF2AABEE),
        ),
        if (_filter == _InboxFilter.folder && _activeFolder != null)
          PopupMenuButton<String>(
            tooltip: 'Folder actions',
            onSelected: (value) {
              switch (value) {
                case 'rename':
                  _showFolderNameDialog(folder: _activeFolder);
                  break;
                case 'manage':
                  _showManageFolderChats(_activeFolder!);
                  break;
                case 'delete':
                  _confirmDeleteFolder(_activeFolder!);
                  break;
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'rename', child: Text('Rename folder')),
              PopupMenuItem(value: 'manage', child: Text('Manage chats')),
              PopupMenuItem(value: 'delete', child: Text('Delete folder')),
            ],
          )
      ],
    );
  }

  Widget _buildNarrowBody(
    ChatProvider provider,
    List<ChatThreadModel> allThreads,
    List<ChatThreadModel> threads,
  ) {
    return Column(
      children: [
        _buildControls(allThreads),
        Expanded(child: _buildThreadList(provider, allThreads, threads)),
      ],
    );
  }

  Widget _buildWideStaffBody(
    ChatProvider provider,
    List<ChatThreadModel> allThreads,
    List<ChatThreadModel> threads,
  ) {
    return Row(
      children: [
        SizedBox(
          width: 400,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border(right: BorderSide(color: Colors.grey.shade200)),
            ),
            child: Column(
              children: [
                _buildControls(allThreads),
                Expanded(
                    child: _buildThreadList(provider, allThreads, threads)),
              ],
            ),
          ),
        ),
        Expanded(
          child: _selectedThreadId == null
              ? const EmptyStateWidget(message: 'Select a chat')
              : ChatDetailScreen(
                  key: ValueKey('$_channel-$_selectedThreadId'),
                  threadId: _selectedThreadId!,
                  isCustomer: false,
                  channel: _channel,
                  embedded: true,
                ),
        ),
      ],
    );
  }

  Widget _buildControls(List<ChatThreadModel> allThreads) {
    return DecoratedBox(
      decoration: const BoxDecoration(color: Colors.white),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: _buildSearch(),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: _buildFolderTabs(allThreads),
          ),
        ],
      ),
    );
  }

  Widget _buildThreadList(
    ChatProvider provider,
    List<ChatThreadModel> allThreads,
    List<ChatThreadModel> threads,
  ) {
    if (provider.inboxLoading && provider.threads.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (provider.error != null && provider.threads.isEmpty) {
      return ErrorStateWidget(message: provider.error!, onRetry: _loadThreads);
    }
    if (!provider.inboxLoading && provider.error == null && threads.isEmpty) {
      return EmptyStateWidget(
        message: _filter == _InboxFilter.folder
            ? 'No chats in this folder yet'
            : 'No chats yet',
      );
    }

    final showArchive = _filter == _InboxFilter.all &&
        _search.text.trim().isEmpty &&
        allThreads.any(_isArchived);
    final itemCount = threads.length + (showArchive ? 1 : 0);

    return RefreshIndicator(
      onRefresh: _loadThreads,
      child: ListView.separated(
        padding: const EdgeInsets.only(bottom: 12),
        itemCount: itemCount,
        separatorBuilder: (_, __) => Divider(
          height: 1,
          indent: 74,
          color: Colors.grey.shade100,
        ),
        itemBuilder: (context, index) {
          if (showArchive && index == 0) {
            return _ArchivedRow(
              count: allThreads.where(_isArchived).length,
              onTap: () => setState(() {
                _filter = _InboxFilter.archived;
                _selectedFolderId = null;
              }),
            );
          }
          final thread = threads[index - (showArchive ? 1 : 0)];
          return _ThreadRow(
            thread: thread,
            channel: _channel,
            selected: _selectedThreadId == thread.id,
            onTap: () => _openThread(context, thread),
            isCustomer: widget.isCustomer,
            onDeleteEmpty: () =>
                context.read<ChatProvider>().deleteThread(thread.id),
            onClose: () =>
                context.read<ChatProvider>().closeThreadFromInbox(thread.id),
          );
        },
      ),
    );
  }

  Widget _buildSearch() {
    return SizedBox(
      height: 50,
      child: TextField(
        controller: _search,
        onChanged: (_) => setState(() {}),
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          prefixIcon: const Icon(Icons.search, color: Color(0xFF7D858C)),
          suffixIcon: _search.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Clear search',
                  onPressed: () => setState(_search.clear),
                  icon: const Icon(Icons.close),
                ),
          hintText: 'Search Chats',
          hintStyle: TextStyle(color: Colors.grey.shade500),
          filled: true,
          fillColor: const Color(0xFFF2F3F5),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(24),
            borderSide: BorderSide.none,
          ),
          contentPadding: const EdgeInsets.symmetric(horizontal: 14),
        ),
      ),
    );
  }

  Widget _buildFolderTabs(List<ChatThreadModel> threads) {
    final tabs = <Widget>[
      _folderChip(
        label: 'All',
        count: threads.length,
        selected: _filter == _InboxFilter.all,
        onTap: () => _selectFilter(_InboxFilter.all),
      ),
      _folderChip(
        label: 'Unread',
        count: threads.where((t) => t.unreadCount > 0).length,
        selected: _filter == _InboxFilter.unread,
        onTap: () => _selectFilter(_InboxFilter.unread),
      ),
      if (widget.isCustomer) ...[
        _folderChip(
          label: 'Staff',
          count: threads
              .where((t) => t.type.toLowerCase() == 'customer_staff')
              .length,
          selected: _filter == _InboxFilter.staff,
          onTap: () => _selectFilter(_InboxFilter.staff),
        ),
        _folderChip(
          label: 'Collector',
          count: threads
              .where((t) => t.type.toLowerCase() == 'customer_collector')
              .length,
          selected: _filter == _InboxFilter.collector,
          onTap: () => _selectFilter(_InboxFilter.collector),
        ),
        _folderChip(
          label: 'Admin',
          count: threads
              .where((t) => t.type.toLowerCase() == 'customer_admin')
              .length,
          selected: _filter == _InboxFilter.admin,
          onTap: () => _selectFilter(_InboxFilter.admin),
        ),
      ] else ...[
        _folderChip(
          label: 'Group',
          count: threads
              .where((t) => t.type.toLowerCase() == 'staff_admin')
              .length,
          selected: _filter == _InboxFilter.group,
          onTap: () => _selectFilter(_InboxFilter.group),
        ),
        _folderChip(
          label: 'Customer',
          count: threads
              .where((t) => t.type.toLowerCase().startsWith('customer_'))
              .length,
          selected: _filter == _InboxFilter.customer,
          onTap: () => _selectFilter(_InboxFilter.customer),
        ),
      ],
      _folderChip(
        label: 'Archived',
        count: threads.where(_isArchived).length,
        selected: _filter == _InboxFilter.archived,
        onTap: () => _selectFilter(_InboxFilter.archived),
      ),
      for (final folder in _folders)
        _folderChip(
          label: folder.name,
          count: threads.where((t) => folder.threadIds.contains(t.id)).length,
          selected:
              _filter == _InboxFilter.folder && _selectedFolderId == folder.id,
          onTap: () {
            setState(() {
              _filter = _InboxFilter.folder;
              _selectedFolderId = folder.id;
            });
          },
          onLongPress: () => _showFolderActions(folder),
        ),
    ];

    return SizedBox(
      height: 42,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemBuilder: (_, index) => tabs[index],
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemCount: tabs.length,
      ),
    );
  }

  Widget _folderChip({
    required String label,
    required int count,
    required bool selected,
    required VoidCallback onTap,
    VoidCallback? onLongPress,
  }) {
    return Material(
      color: selected ? const Color(0xFFE8F4FB) : Colors.transparent,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(22),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: selected
                  ? const Color(0xFF2AABEE).withValues(alpha: 0.18)
                  : Colors.transparent,
            ),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color:
                      selected ? const Color(0xFF229ED9) : Colors.grey.shade700,
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                ),
              ),
              if (count > 0) ...[
                const SizedBox(width: 6),
                Container(
                  constraints: const BoxConstraints(minWidth: 24),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: selected
                        ? const Color(0xFF2AABEE)
                        : const Color(0xFFD6DBE0),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$count',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: selected ? Colors.white : Colors.grey.shade700,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  List<ChatThreadModel> _applyFilters(List<ChatThreadModel> input) {
    final q = _search.text.trim().toLowerCase();
    final compactQuery = q.replaceAll(RegExp(r'[\s-]'), '');
    String compact(String value) =>
        value.toLowerCase().replaceAll(RegExp(r'[\s-]'), '');

    bool matchesText(ChatThreadModel t) {
      if (q.isEmpty) return true;
      return t.displayName.toLowerCase().contains(q) ||
          t.displaySubtitle.toLowerCase().contains(q) ||
          t.customerPhone.toLowerCase().contains(q) ||
          compact(t.customerPhone).contains(compactQuery) ||
          t.threadNumber.toLowerCase().contains(q) ||
          t.loanNumber.toLowerCase().contains(q) ||
          compact(t.invoiceNo).contains(compactQuery) ||
          t.invoiceNo.toLowerCase().contains(q) ||
          t.subject.toLowerCase().contains(q) ||
          t.lastMessage.toLowerCase().contains(q);
    }

    bool matchesFilter(ChatThreadModel t) {
      final type = t.type.toLowerCase();
      switch (_filter) {
        case _InboxFilter.unread:
          return t.unreadCount > 0;
        case _InboxFilter.archived:
          return _isArchived(t);
        case _InboxFilter.folder:
          final folder = _activeFolder;
          return folder != null && folder.threadIds.contains(t.id);
        case _InboxFilter.staff:
          if (widget.isCustomer) return type == 'customer_staff';
          return type.contains('staff');
        case _InboxFilter.collector:
          if (!widget.isCustomer) return false;
          return type == 'customer_collector';
        case _InboxFilter.admin:
          if (!widget.isCustomer) return false;
          return type == 'customer_admin';
        case _InboxFilter.customer:
          if (widget.isCustomer) return true;
          return type.startsWith('customer_');
        case _InboxFilter.group:
          if (widget.isCustomer) return false;
          return type == 'staff_admin';
        case _InboxFilter.all:
          return !_isArchived(t);
      }
    }

    final out = input.where((t) => matchesText(t) && matchesFilter(t)).toList();
    out.sort((a, b) => (b.lastMessageAt).compareTo(a.lastMessageAt));
    return out;
  }

  Future<void> _loadFolders() async {
    final box = _folderBox ?? await Hive.openBox<dynamic>('chat_folders');
    _folderBox = box;
    final raw = box.get(_folderStorageKey);
    final folders = <_ChatFolder>[];
    if (raw is List) {
      for (final item in raw) {
        final folder = _ChatFolder.fromStored(item);
        if (folder != null) folders.add(folder);
      }
    }
    if (!mounted) return;
    setState(() {
      _folders
        ..clear()
        ..addAll(folders);
      if (_selectedFolderId != null &&
          !_folders.any((f) => f.id == _selectedFolderId)) {
        _filter = _InboxFilter.all;
        _selectedFolderId = null;
      }
    });
  }

  Future<void> _saveFolders() async {
    final box = _folderBox ?? await Hive.openBox<dynamic>('chat_folders');
    _folderBox = box;
    await box.put(
      _folderStorageKey,
      _folders.map((folder) => folder.toStored()).toList(),
    );
  }

  Future<void> _showFolderNameDialog({_ChatFolder? folder}) async {
    final controller = TextEditingController(text: folder?.name ?? '');
    final name = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(folder == null ? 'Create folder' : 'Rename folder'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Folder name',
            prefixIcon: Icon(Icons.folder_outlined),
          ),
          onSubmitted: (value) => Navigator.pop(context, value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: Text(folder == null ? 'Create' : 'Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    final clean = name?.trim();
    if (clean == null || clean.isEmpty) return;

    setState(() {
      if (folder == null) {
        final next = _ChatFolder(
          id: DateTime.now().microsecondsSinceEpoch.toString(),
          name: clean,
          threadIds: const {},
        );
        _folders.add(next);
        _filter = _InboxFilter.folder;
        _selectedFolderId = next.id;
      } else {
        final index = _folders.indexWhere((f) => f.id == folder.id);
        if (index >= 0) {
          _folders[index] = folder.copyWith(name: clean);
        }
      }
    });
    await _saveFolders();
    if (folder == null && mounted) {
      final created = _activeFolder;
      if (created != null) {
        await _showManageFolderChats(created);
      }
    }
  }

  Future<void> _showManageFolderChats(_ChatFolder folder) async {
    final provider = context.read<ChatProvider>();
    final selected = Set<int>.of(folder.threadIds);
    final result = await showModalBottomSheet<Set<int>>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final threads =
                provider.threads.where((t) => !_isArchived(t)).toList();
            return SafeArea(
              child: SizedBox(
                height: MediaQuery.sizeOf(context).height * 0.76,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 12, 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              folder.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(context, selected),
                            child: const Text('Done'),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: ListView.builder(
                        itemCount: threads.length,
                        itemBuilder: (context, index) {
                          final thread = threads[index];
                          final checked = selected.contains(thread.id);
                          return CheckboxListTile(
                            value: checked,
                            onChanged: (_) => setModalState(() {
                              if (checked) {
                                selected.remove(thread.id);
                              } else {
                                selected.add(thread.id);
                              }
                            }),
                            secondary: ChatAvatar(
                              size: 38,
                              name: thread.displayName,
                              avatarUrl: thread.customerPhotoUrl.isNotEmpty
                                  ? thread.customerPhotoUrl
                                  : thread.avatarUrl,
                              isOnline: thread.isOnline,
                            ),
                            title: Text(
                              thread.displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              _threadPreview(thread),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
    if (result == null) return;
    setState(() {
      final index = _folders.indexWhere((f) => f.id == folder.id);
      if (index >= 0) {
        _folders[index] = _folders[index].copyWith(threadIds: result);
      }
    });
    await _saveFolders();
  }

  Future<void> _confirmDeleteFolder(_ChatFolder folder) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete folder?'),
        content: Text('Remove "${folder.name}" from your chat folders?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() {
      _folders.removeWhere((f) => f.id == folder.id);
      if (_selectedFolderId == folder.id) {
        _filter = _InboxFilter.all;
        _selectedFolderId = null;
      }
    });
    await _saveFolders();
  }

  void _showFolderActions(_ChatFolder folder) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Rename folder'),
              onTap: () {
                Navigator.pop(context);
                _showFolderNameDialog(folder: folder);
              },
            ),
            ListTile(
              leading: const Icon(Icons.playlist_add_check),
              title: const Text('Manage chats'),
              onTap: () {
                Navigator.pop(context);
                _showManageFolderChats(folder);
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('Delete folder'),
              onTap: () {
                Navigator.pop(context);
                _confirmDeleteFolder(folder);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _selectFilter(_InboxFilter filter) {
    setState(() {
      _filter = filter;
      _selectedFolderId = null;
    });
  }

  Future<void> _openThread(BuildContext context, ChatThreadModel thread) async {
    if (!widget.isCustomer && MediaQuery.sizeOf(context).width >= 900) {
      await _selectThread(context, thread);
      return;
    }

    var id = thread.id;
    if (!widget.isCustomer && _channel.isTelegram && id <= 0) {
      final customerId = thread.customerId;
      if (customerId == null || customerId <= 0) return;
      final chatProvider = context.read<ChatProvider>();
      final messenger = ScaffoldMessenger.of(context);
      final createdId = await chatProvider.createStaffChat(
        customerId: customerId,
        channel: ChatChannel.telegram,
      );
      if (!context.mounted || createdId == null || createdId <= 0) {
        _showActivationError(messenger, chatProvider.error);
        return;
      }
      id = createdId;
    }
    final route = widget.isCustomer
        ? AppRoutes.customerChatDetail
        : AppRoutes.staffChatDetail;
    context.push(route.replaceAll(':id', id.toString()), extra: _channel);
  }

  Future<void> _selectThread(
    BuildContext context,
    ChatThreadModel thread,
  ) async {
    var id = thread.id;
    if (_channel.isTelegram && id <= 0) {
      final customerId = thread.customerId;
      if (customerId == null || customerId <= 0) return;
      final chatProvider = context.read<ChatProvider>();
      final messenger = ScaffoldMessenger.of(context);
      final createdId = await chatProvider.createStaffChat(
        customerId: customerId,
        channel: ChatChannel.telegram,
      );
      if (!mounted || createdId == null || createdId <= 0) {
        _showActivationError(messenger, chatProvider.error);
        return;
      }
      id = createdId;
      await _loadThreads();
    }
    if (!mounted) return;
    setState(() => _selectedThreadId = id);
  }

  Future<void> _loadThreads({ChatChannel? channel}) {
    final locationId = widget.isCustomer
        ? null
        : context.read<AuthProvider>().activeLocationId;
    return context.read<ChatProvider>().loadThreads(
          isCustomer: widget.isCustomer,
          channel: channel ?? _channel,
          locationId: locationId,
        );
  }

  void _showActivationError(
    ScaffoldMessengerState messenger,
    String? error,
  ) {
    messenger.showSnackBar(
      SnackBar(content: Text(error ?? 'Failed to activate Telegram chat')),
    );
  }

  bool _isArchived(ChatThreadModel thread) =>
      thread.status.toLowerCase() == 'closed';

  String get _folderStorageKey {
    final session = context.read<AuthProvider>().session;
    final userPart =
        session == null ? 'guest' : '${session.userType}_${session.user.id}';
    final side = widget.isCustomer ? 'customer' : 'staff';
    return '$side:$userPart:${_channel.name}';
  }

  _ChatFolder? get _activeFolder {
    final id = _selectedFolderId;
    if (id == null) return null;
    for (final folder in _folders) {
      if (folder.id == id) return folder;
    }
    return null;
  }

  // Customer "New chat" intentionally disabled.
}

class _ThreadRow extends StatelessWidget {
  const _ThreadRow({
    required this.thread,
    required this.channel,
    required this.selected,
    required this.onTap,
    required this.isCustomer,
    required this.onDeleteEmpty,
    required this.onClose,
  });

  final ChatThreadModel thread;
  final ChatChannel channel;
  final bool selected;
  final VoidCallback onTap;
  final bool isCustomer;
  final Future<bool> Function() onDeleteEmpty;
  final Future<bool> Function() onClose;

  @override
  Widget build(BuildContext context) {
    final name = thread.displayName.isEmpty ? 'Chat' : thread.displayName;
    final preview = _threadPreview(thread);
    final canShowMenu = !isCustomer && !channel.isTelegram;
    final canDelete = canShowMenu && thread.canDelete == true;
    final showClose = canShowMenu && !canDelete;

    return InkWell(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.fromLTRB(16, 10, 14, 10),
        color: selected ? const Color(0xFFEAF6FD) : Colors.white,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            ChatAvatar(
              size: 56,
              name: name,
              avatarUrl: thread.customerPhotoUrl.isNotEmpty
                  ? thread.customerPhotoUrl
                  : thread.avatarUrl,
              isOnline: thread.isOnline,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                            color: Color(0xFF16191C),
                          ),
                        ),
                      ),
                      if (thread.customerPhone.trim().isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            thread.customerPhone.trim(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.grey.shade600,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                      if (thread.isMuted)
                        Icon(
                          Icons.notifications_off,
                          size: 15,
                          color: Colors.grey.shade500,
                        ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      Icon(
                        _typeIcon(thread.lastMessageType),
                        size: 17,
                        color: thread.typing
                            ? const Color(0xFF2AABEE)
                            : Colors.grey.shade500,
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          preview,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: thread.typing
                                ? const Color(0xFF2AABEE)
                                : Colors.grey.shade600,
                            fontSize: 14,
                            fontStyle: thread.typing
                                ? FontStyle.italic
                                : FontStyle.normal,
                            fontWeight: thread.unreadCount > 0
                                ? FontWeight.w700
                                : FontWeight.w400,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (channel.isTelegram) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(
                          Icons.telegram,
                          size: 14,
                          color: Color(0xFF2AABEE),
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            thread.id <= 0
                                ? 'Tap to start Telegram chat'
                                : 'Telegram chat',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xFF2AABEE),
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              width: 62,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (thread.isPinned)
                        Icon(
                          Icons.push_pin,
                          size: 13,
                          color: Colors.grey.shade400,
                        ),
                      Flexible(
                        child: Text(
                          _formatInboxTime(thread.lastMessageAt),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.end,
                          style: TextStyle(
                            fontSize: 12,
                            color: thread.unreadCount > 0
                                ? const Color(0xFF2AABEE)
                                : Colors.grey.shade500,
                            fontWeight: thread.unreadCount > 0
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                      ),
                      if (canShowMenu)
                        SizedBox(
                          width: 24,
                          height: 24,
                          child: PopupMenuButton<String>(
                            tooltip: 'Actions',
                            padding: EdgeInsets.zero,
                            onSelected: (v) async {
                              if (v == 'open') {
                                onTap();
                                return;
                              }
                              if (v == 'delete') {
                                final ok = await _confirmDelete(context);
                                if (!ok) return;
                                final success = await onDeleteEmpty();
                                if (!context.mounted) return;
                                _showActionSnack(
                                    context,
                                    success,
                                    'Empty chat deleted successfully.',
                                    'Failed to delete chat');
                                return;
                              }
                              if (v == 'close') {
                                final success = await onClose();
                                if (!context.mounted) return;
                                _showActionSnack(context, success,
                                    'Chat closed', 'Failed to close chat');
                              }
                            },
                            itemBuilder: (_) => [
                              const PopupMenuItem(
                                value: 'open',
                                child: Text('Open'),
                              ),
                              if (canDelete)
                                const PopupMenuItem(
                                  value: 'delete',
                                  child: Text('Delete'),
                                ),
                              if (showClose)
                                const PopupMenuItem(
                                  value: 'close',
                                  child: Text('Close Chat'),
                                ),
                            ],
                            icon: Icon(
                              Icons.more_horiz,
                              size: 20,
                              color: Colors.grey.shade600,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (thread.unreadCount > 0)
                    Container(
                      constraints: const BoxConstraints(minWidth: 28),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFF2AABEE),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${thread.unreadCount}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    )
                  else
                    const SizedBox(height: 23),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<bool> _confirmDelete(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete Empty Chat?'),
        content: const Text(
          'This chat has no messages yet. Do you want to delete it?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    return ok == true;
  }

  void _showActionSnack(
    BuildContext context,
    bool success,
    String successMessage,
    String fallbackError,
  ) {
    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(successMessage)),
      );
    } else {
      final provider = context.read<ChatProvider>();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(provider.error ?? fallbackError)),
      );
    }
  }

  static IconData _typeIcon(String type) {
    switch (type) {
      case 'image':
        return Icons.image_outlined;
      case 'file':
        return Icons.attach_file;
      case 'audio':
        return Icons.mic_none_outlined;
      case 'location':
        return Icons.location_on_outlined;
      default:
        return Icons.reply;
    }
  }
}

class _ArchivedRow extends StatelessWidget {
  const _ArchivedRow({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Row(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: const BoxDecoration(
                color: Color(0xFFC8D2DC),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.inventory_2, color: Colors.white),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Archived Chats',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF16191C),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '$count closed chat${count == 1 ? '' : 's'}',
                    style: TextStyle(color: Colors.grey.shade600),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: Colors.grey.shade400),
          ],
        ),
      ),
    );
  }
}

class _ChatFolder {
  const _ChatFolder({
    required this.id,
    required this.name,
    required this.threadIds,
  });

  final String id;
  final String name;
  final Set<int> threadIds;

  _ChatFolder copyWith({String? name, Set<int>? threadIds}) {
    return _ChatFolder(
      id: id,
      name: name ?? this.name,
      threadIds: threadIds ?? this.threadIds,
    );
  }

  Map<String, dynamic> toStored() => {
        'id': id,
        'name': name,
        'thread_ids': threadIds.toList(),
      };

  static _ChatFolder? fromStored(dynamic raw) {
    if (raw is! Map) return null;
    final id = raw['id']?.toString() ?? '';
    final name = raw['name']?.toString() ?? '';
    final values = raw['thread_ids'];
    final ids = <int>{};
    if (values is List) {
      for (final value in values) {
        final parsed = value is int ? value : int.tryParse(value.toString());
        if (parsed != null) ids.add(parsed);
      }
    }
    if (id.isEmpty || name.trim().isEmpty) return null;
    return _ChatFolder(id: id, name: name.trim(), threadIds: ids);
  }
}

String _threadPreview(ChatThreadModel thread) {
  if (thread.typing) return 'typing...';
  final text = thread.lastMessage.trim();
  if (text.isNotEmpty) return text;
  switch (thread.lastMessageType) {
    case 'image':
      return 'Photo';
    case 'file':
      return 'File';
    case 'audio':
      return 'Voice message';
    case 'location':
      return 'Location';
    default:
      return thread.displaySubtitle.isNotEmpty
          ? thread.displaySubtitle
          : 'No messages yet';
  }
}

String _formatInboxTime(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return '';
  final parsed = DateTime.tryParse(text);
  if (parsed == null) return text;
  final local = parsed.toLocal();
  final now = DateTime.now();
  final sameDay = local.year == now.year &&
      local.month == now.month &&
      local.day == now.day;
  if (sameDay) return DateFormat('h:mm a').format(local);
  if (local.year == now.year) return DateFormat('MMM d').format(local);
  return DateFormat('dd.MM.yy').format(local);
}
