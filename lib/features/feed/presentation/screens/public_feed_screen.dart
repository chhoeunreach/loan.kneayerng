import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/network/api_error_helper.dart';
import '../../../../core/routing/app_router.dart';
import '../../../../core/utils/app_formatters.dart';
import '../../../../core/utils/pin_guard.dart';
import '../../../../core/utils/string_safety.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../core/widgets/auth_network_image.dart';
import '../../../../providers/auth_provider.dart';
import '../../../../providers/chat_provider.dart';
import '../../../../providers/feed_provider.dart';
import '../../../../shared/widgets/state_widgets.dart';
import '../../../auth/presentation/widgets/telegram_login_button.dart';
import '../../../chat/domain/models/chat_channel.dart';
import '../../domain/models/feed_post_model.dart';

class PublicFeedScreen extends StatefulWidget {
  const PublicFeedScreen({super.key});

  @override
  State<PublicFeedScreen> createState() => _PublicFeedScreenState();
}

class _PublicFeedScreenState extends State<PublicFeedScreen> {
  final _scrollController = ScrollController();

  static const _filters = <(String, String)>[
    ('all', 'All'),
    ('product_promo', 'Promotions'),
    ('photo', 'Photos'),
    ('video', 'Videos'),
    ('announcement', 'News'),
    ('tips', 'Tips'),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<FeedProvider>().initAndRefresh();
    });
    _scrollController.addListener(() {
      if (!_scrollController.hasClients) return;
      final pos = _scrollController.position;
      if (pos.pixels >= pos.maxScrollExtent - 280) {
        context.read<FeedProvider>().loadMore();
      }
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _openCreatePostSheet() async {
    final titleCtrl = TextEditingController();
    final contentCtrl = TextEditingController();
    final picker = ImagePicker();
    File? pickedImage;
    bool posting = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            18,
            18,
            MediaQuery.viewInsetsOf(ctx).bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Create Post',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Title / Headline',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: contentCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: "What's on your mind?",
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () async {
                    final file = await picker.pickImage(
                      source: ImageSource.gallery,
                      imageQuality: 85,
                    );
                    if (file != null) {
                      setModalState(() => pickedImage = File(file.path));
                    }
                  },
                  icon: const Icon(Icons.photo_library_outlined),
                  label: Text(
                    pickedImage == null
                        ? 'Attach Photo'
                        : pickedImage!.path.split('/').last,
                  ),
                ),
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: posting
                      ? null
                      : () async {
                          if (titleCtrl.text.trim().isEmpty) {
                            AppSnackBar.showError(
                                context, 'Please enter a title');
                            return;
                          }
                          setModalState(() => posting = true);
                          try {
                            await context.read<FeedProvider>().createCustomerPost(
                                  title: titleCtrl.text,
                                  content: contentCtrl.text,
                                  mediaFile: pickedImage,
                                );
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (mounted) {
                              AppSnackBar.showSuccess(
                                  context, 'Post published');
                            }
                          } catch (e) {
                            if (mounted) {
                              AppSnackBar.showError(
                                  context, extractApiMessage(e));
                            }
                          } finally {
                            if (ctx.mounted) {
                              setModalState(() => posting = false);
                            }
                          }
                        },
                  child: Text(posting ? 'Posting...' : 'Publish'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openStaffPin() async {
    final allowed = await verifyStaffPin(
      context,
      title: 'Staff Access',
      message: 'Enter Staff PIN',
    );
    if (allowed && mounted) {
      context.push(AppRoutes.staffLogin);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final feed = context.watch<FeedProvider>();
    final session = auth.session;
    final isCustomer = session?.isCustomer == true;

    return Scaffold(
      backgroundColor: const Color(0xFFF0F2F5),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0.5,
        title: const Row(
          children: [
            CircleAvatar(
              radius: 16,
              backgroundImage: AssetImage('assets/images/logo.png'),
            ),
            SizedBox(width: 10),
            Text(
              'KNEAYERNG Feed',
              style: TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 19,
                color: Color(0xFF1877F2),
              ),
            ),
          ],
        ),
        actions: [
          if (session == null) ...[
            IconButton(
              tooltip: 'Staff Login',
              onPressed: _openStaffPin,
              icon: const Icon(Icons.admin_panel_settings_outlined),
            ),
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: FilledButton(
                onPressed: () => context.push(AppRoutes.customerLogin),
                child: const Text('Login'),
              ),
            ),
          ] else if (isCustomer) ...[
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: FilledButton.icon(
                onPressed: () => context.go(AppRoutes.customerHome),
                icon: const Icon(Icons.dashboard_outlined, size: 17),
                label: const Text('Dashboard'),
              ),
            ),
          ],
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => feed.refresh(),
        child: ListView(
          controller: _scrollController,
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            if (session == null)
              _GuestWelcomeBanner(
                onLoginTap: () => context.push(AppRoutes.customerLogin),
              )
            else if (isCustomer)
              _PostComposerBar(
                userName: session.user.name,
                onTap: _openCreatePostSheet,
              ),
            Container(
              color: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: SizedBox(
                height: 38,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  itemCount: _filters.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, index) {
                    final (key, label) = _filters[index];
                    final selected = feed.selectedType == key;
                    return ChoiceChip(
                      label: Text(label),
                      selected: selected,
                      onSelected: (_) => feed.refresh(postType: key),
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: 8),
            if (feed.loading && feed.posts.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (feed.error != null && feed.posts.isEmpty)
              ErrorStateWidget(
                message: feed.error!,
                onRetry: () => feed.refresh(),
              )
            else if (feed.posts.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: EmptyStateWidget(message: 'No posts available yet'),
              )
            else
              ...feed.posts.map(
                (post) => _FacebookPostCard(
                  post: post,
                  isLoggedInCustomer: isCustomer,
                  currentCustomerId:
                      isCustomer ? (session?.user.id ?? 0) : 0,
                  onRequireLogin: () => context.push(AppRoutes.customerLogin),
                ),
              ),
            if (feed.loadingMore)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              ),
          ],
        ),
      ),
      bottomNavigationBar: isCustomer
          ? BottomNavigationBar(
              currentIndex: 1,
              type: BottomNavigationBarType.fixed,
              onTap: (index) {
                if (index == 0) context.go(AppRoutes.customerHome);
                if (index == 2) context.push(AppRoutes.customerLoans);
                if (index == 3) context.push(AppRoutes.customerChats);
                if (index == 4) context.push(AppRoutes.customerProfile);
              },
              items: const [
                BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Home'),
                BottomNavigationBarItem(
                    icon: Icon(Icons.dynamic_feed), label: 'Feed'),
                BottomNavigationBarItem(
                    icon: Icon(Icons.assignment), label: 'Loans'),
                BottomNavigationBarItem(icon: Icon(Icons.chat), label: 'Chat'),
                BottomNavigationBarItem(
                    icon: Icon(Icons.person), label: 'Profile'),
              ],
            )
          : null,
    );
  }
}

class _GuestWelcomeBanner extends StatelessWidget {
  const _GuestWelcomeBanner({required this.onLoginTap});

  final VoidCallback onLoginTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFD9E6FF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Welcome to KNEAYERNG',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          const Text(
            'Browse installment products & promotions, or sign in with Telegram to check your loans and chat with us.',
            style: TextStyle(fontSize: 12.5, color: Color(0xFF475467)),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Expanded(
                child: TelegramLoginButton(
                  label: 'Telegram Sign In',
                  compact: true,
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: onLoginTap,
                child: const Text('Phone Login'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PostComposerBar extends StatelessWidget {
  const _PostComposerBar({required this.userName, required this.onTap});

  final String userName;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      margin: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: const Color(0xFFE7F3FF),
            child: Text(
              safeInitial(userName, fallback: 'U'),
              style: const TextStyle(
                color: Color(0xFF1877F2),
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(24),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0F2F5),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: const Text(
                  "What's on your mind? Share photo or question...",
                  style: TextStyle(color: Color(0xFF65676B)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FacebookPostCard extends StatelessWidget {
  const _FacebookPostCard({
    required this.post,
    required this.isLoggedInCustomer,
    required this.currentCustomerId,
    required this.onRequireLogin,
  });

  final FeedPostModel post;
  final bool isLoggedInCustomer;
  final int currentCustomerId;
  final VoidCallback onRequireLogin;

  static const _reactions = <(String, String)>[
    ('like', '👍'),
    ('love', '❤️'),
    ('care', '🥰'),
    ('haha', '😆'),
    ('wow', '😮'),
    ('sad', '😢'),
    ('angry', '😡'),
  ];

  String _emojiFor(String? reaction) {
    for (final (key, emoji) in _reactions) {
      if (key == reaction) return emoji;
    }
    return '👍';
  }

  Future<void> _showReactionPicker(BuildContext context) async {
    if (!isLoggedInCustomer) {
      onRequireLogin();
      return;
    }
    final chosen = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: _reactions
                .map(
                  (r) => InkWell(
                    onTap: () => Navigator.pop(ctx, r.$1),
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Text(r.$2, style: const TextStyle(fontSize: 30)),
                    ),
                  ),
                )
                .toList(),
          ),
        ),
      ),
    );
    if (chosen != null && context.mounted) {
      await context.read<FeedProvider>().react(post.id, chosen);
    }
  }

  Future<void> _openCommentsSheet(BuildContext context) async {
    final feed = context.read<FeedProvider>();
    final commentCtrl = TextEditingController();
    List<FeedCommentModel> comments = const [];
    bool loading = true;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          if (loading) {
            feed.loadComments(post.id).then((list) {
              if (ctx.mounted) {
                setSheetState(() {
                  comments = list;
                  loading = false;
                });
              }
            }).catchError((_) {
              if (ctx.mounted) setSheetState(() => loading = false);
            });
          }

          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.7,
            maxChildSize: 0.92,
            builder: (ctx, scrollCtrl) => Padding(
              padding: EdgeInsets.only(
                  bottom: MediaQuery.viewInsetsOf(ctx).bottom),
              child: Column(
                children: [
                  const SizedBox(height: 10),
                  const Text(
                    'Comments',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const Divider(),
                  Expanded(
                    child: loading
                        ? const Center(child: CircularProgressIndicator())
                        : comments.isEmpty
                            ? const Center(child: Text('No comments yet'))
                            : ListView.builder(
                                controller: scrollCtrl,
                                itemCount: comments.length,
                                itemBuilder: (_, i) {
                                  final c = comments[i];
                                  return ListTile(
                                    leading: CircleAvatar(
                                      child: Text(safeInitial(c.actorName,
                                          fallback: 'U')),
                                    ),
                                    title: Text(
                                      c.actorName,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13),
                                    ),
                                    subtitle: Text(c.content),
                                  );
                                },
                              ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                    child: isLoggedInCustomer
                        ? Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: commentCtrl,
                                  decoration: const InputDecoration(
                                    hintText: 'Write a comment...',
                                    border: OutlineInputBorder(),
                                    contentPadding: EdgeInsets.symmetric(
                                        horizontal: 12, vertical: 8),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              IconButton.filled(
                                onPressed: () async {
                                  final text = commentCtrl.text.trim();
                                  if (text.isEmpty) return;
                                  commentCtrl.clear();
                                  final added =
                                      await feed.addComment(post.id, text);
                                  if (ctx.mounted) {
                                    setSheetState(() =>
                                        comments = [added, ...comments]);
                                  }
                                },
                                icon: const Icon(Icons.send),
                              ),
                            ],
                          )
                        : OutlinedButton(
                            onPressed: () {
                              Navigator.pop(ctx);
                              onRequireLogin();
                            },
                            child: const Text('Login to write a comment'),
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _handleInquire(BuildContext context) async {
    if (post.ctaType == 'call' && post.ctaPhone.isNotEmpty) {
      final uri = Uri(scheme: 'tel', path: post.ctaPhone);
      await launchUrl(uri, mode: LaunchMode.externalApplication);
      return;
    }
    if (!isLoggedInCustomer) {
      onRequireLogin();
      return;
    }
    try {
      final chat = context.read<ChatProvider>();
      final threadId = await chat.createCustomerChat(
        subject: post.title,
      );
      if (!context.mounted) return;
      if (threadId != null && threadId > 0) {
        context.push('/customer/chats/$threadId', extra: ChatChannel.live);
      } else {
        context.push(AppRoutes.customerChats);
      }
    } catch (e) {
      if (context.mounted) AppSnackBar.showError(context, extractApiMessage(e));
    }
  }

  Future<void> _handleMenuAction(BuildContext context, String action) async {
    final feed = context.read<FeedProvider>();
    if (action == 'copy_link') {
      await Clipboard.setData(
          ClipboardData(text: 'https://pos.kytech.info/feed/${post.id}'));
      if (context.mounted) AppSnackBar.showSuccess(context, 'Link copied');
      return;
    }
    if (!isLoggedInCustomer) {
      onRequireLogin();
      return;
    }
    if (action == 'bookmark') {
      await feed.toggleBookmark(post.id);
    } else if (action == 'share') {
      await feed.sharePost(post.id);
      if (context.mounted) AppSnackBar.showSuccess(context, 'Shared to feed');
    } else if (action == 'delete') {
      await feed.deleteCustomerPost(post.id);
      if (context.mounted) AppSnackBar.showSuccess(context, 'Post deleted');
    } else if (action == 'block') {
      await feed.blockAuthor(post.authorType, post.authorId);
      if (context.mounted) AppSnackBar.showSuccess(context, 'User blocked');
    } else if (action == 'report') {
      await feed.reportPost(post.id, 'inappropriate');
      if (context.mounted) {
        AppSnackBar.showSuccess(context, 'Reported for moderation review');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final images = post.displayImageUrls;
    final isOwnCustomerPost = isLoggedInCustomer &&
        post.authorType == 'customer' &&
        post.authorId == currentCustomerId;

    return Container(
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 6, 8),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: const Color(0xFFE7F3FF),
                  child: ClipOval(
                    child: AuthNetworkImage(
                      url: post.authorAvatarUrl,
                      width: 40,
                      height: 40,
                      memCacheWidth: 100,
                      showSpinner: false,
                      fallback: Center(
                        child: Text(
                          safeInitial(post.authorName, fallback: 'K'),
                          style: const TextStyle(
                            color: Color(0xFF1877F2),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              post.authorName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w800, fontSize: 15),
                            ),
                          ),
                          if (post.authorType != 'customer') ...[
                            const SizedBox(width: 4),
                            const Icon(Icons.verified,
                                size: 15, color: Color(0xFF1877F2)),
                          ],
                          if (post.isPinned) ...[
                            const SizedBox(width: 6),
                            const Icon(Icons.push_pin,
                                size: 14, color: Colors.orange),
                          ],
                        ],
                      ),
                      Text(
                        [
                          if (post.locationName.isNotEmpty) post.locationName,
                          if (post.publishedAt.isNotEmpty)
                            AppFormatters.formatDate(post.publishedAt),
                        ].join(' • '),
                        style: const TextStyle(
                            fontSize: 12, color: Color(0xFF65676B)),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  onSelected: (v) => _handleMenuAction(context, v),
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'bookmark',
                      child: Text(post.isBookmarked ? 'Remove Saved' : 'Save Post'),
                    ),
                    const PopupMenuItem(value: 'share', child: Text('Reshare')),
                    const PopupMenuItem(
                        value: 'copy_link', child: Text('Copy Link')),
                    if (isOwnCustomerPost)
                      const PopupMenuItem(
                        value: 'delete',
                        child:
                            Text('Delete', style: TextStyle(color: Colors.red)),
                      )
                    else ...[
                      const PopupMenuItem(
                          value: 'report', child: Text('Report Post')),
                      const PopupMenuItem(
                          value: 'block', child: Text('Block Author')),
                    ],
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (post.title.isNotEmpty)
                  Text(
                    post.title,
                    style: const TextStyle(
                        fontSize: 15.5, fontWeight: FontWeight.w700),
                  ),
                if (post.content.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(post.content, style: const TextStyle(fontSize: 14.5)),
                ],
                if (post.estimatedMonthlyPayment != null ||
                    post.price != null) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      if (post.estimatedMonthlyPayment != null &&
                          post.estimatedMonthlyPayment! > 0)
                        Chip(
                          backgroundColor: const Color(0xFFE7F3FF),
                          label: Text(
                            'Est. ${AppFormatters.formatMoney(post.estimatedMonthlyPayment!, post.currency)}/mo',
                            style: const TextStyle(
                              color: Color(0xFF1877F2),
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      if (post.price != null && post.price! > 0)
                        Chip(
                          label: Text(
                            'Price: ${AppFormatters.formatMoney(post.price!, post.currency)}',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (images.isNotEmpty) ...[
            const SizedBox(height: 10),
            AspectRatio(
              aspectRatio: 16 / 10,
              child: PageView.builder(
                itemCount: images.length,
                itemBuilder: (_, idx) => AuthNetworkImage(
                  url: images[idx],
                  memCacheWidth: 720,
                  fit: BoxFit.cover,
                  fallback: Container(
                    color: const Color(0xFFF0F2F5),
                    child: const Icon(Icons.image_not_supported_outlined),
                  ),
                ),
              ),
            ),
          ],
          if (post.sharedPost != null)
            Container(
              margin: const EdgeInsets.fromLTRB(14, 10, 14, 0),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                border: Border.all(color: Colors.grey.shade300),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    post.sharedPost!.authorName,
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  Text(post.sharedPost!.title),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${_emojiFor(post.myReaction)} ${post.likesCount}',
                  style:
                      const TextStyle(fontSize: 12.5, color: Color(0xFF65676B)),
                ),
                Text(
                  '${post.commentsCount} comments • ${post.sharesCount} shares • ${post.viewsCount} views',
                  style:
                      const TextStyle(fontSize: 12.5, color: Color(0xFF65676B)),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () {
                    if (!isLoggedInCustomer) {
                      onRequireLogin();
                      return;
                    }
                    context
                        .read<FeedProvider>()
                        .react(post.id, post.myReaction ?? 'like');
                  },
                  onLongPress: () => _showReactionPicker(context),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          post.isLiked ? _emojiFor(post.myReaction) : '👍',
                          style: const TextStyle(fontSize: 16),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          post.isLiked
                              ? (post.myReaction ?? 'Like').toUpperCase()
                              : 'Like',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: post.isLiked
                                ? const Color(0xFF1877F2)
                                : const Color(0xFF65676B),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: InkWell(
                  onTap: () => _openCommentsSheet(context),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 10),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.mode_comment_outlined,
                            size: 18, color: Color(0xFF65676B)),
                        SizedBox(width: 6),
                        Text('Comment',
                            style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF65676B))),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: InkWell(
                  onTap: () => _handleInquire(context),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          post.ctaType == 'call'
                              ? Icons.call_outlined
                              : Icons.chat_bubble_outline,
                          size: 18,
                          color: const Color(0xFF1877F2),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          post.ctaType == 'call' ? 'Call' : 'Inquire',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF1877F2),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
