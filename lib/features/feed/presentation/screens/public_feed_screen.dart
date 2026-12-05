import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/lang/app_localizations.dart';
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
import '../../../../providers/locale_provider.dart';
import '../../../../shared/widgets/state_widgets.dart';
import '../../../chat/domain/models/chat_channel.dart';
import '../../data/feed_repository.dart';
import '../../domain/models/feed_post_model.dart';
import '../../domain/models/social_playlist_model.dart';
import '../widgets/feed_cache_sheet.dart';
import '../widgets/feed_composer_widgets.dart';
import '../widgets/installment_plan_card.dart';
import '../widgets/social_auth_gate.dart';
import 'facebook_create_post_screen.dart';
import 'playlist_player_screen.dart';
import 'video_download_playlists_screen.dart';

class PublicFeedScreen extends StatefulWidget {
  const PublicFeedScreen({super.key});

  @override
  State<PublicFeedScreen> createState() => _PublicFeedScreenState();
}

class _PublicFeedScreenState extends State<PublicFeedScreen> {
  final _scrollController = ScrollController();
  final _searchController = TextEditingController();
  bool _openingPostSheet = false;
  bool _showSearchBar = false;

  static const _filters = <(String, String)>[
    ('all', 'filterAll'),
    ('product_promo', 'filterPromotions'),
    ('photo', 'filterPhotos'),
    ('video', 'filterVideos'),
    ('announcement', 'filterAnnouncements'),
    ('tips', 'filterTips'),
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
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openCreatePostSheet({
    ImageSource? initialImageSource,
    bool initialPickVideo = false,
    bool startInstallment = false,
  }) async {
    if (_openingPostSheet) return;
    _openingPostSheet = true;
    try {
      await _showCreatePostSheet(
        initialImageSource: initialImageSource,
        initialPickVideo: initialPickVideo,
        startInstallment: startInstallment,
      );
    } finally {
      _openingPostSheet = false;
    }
  }

  Future<void> _showCreatePostSheet({
    ImageSource? initialImageSource,
    bool initialPickVideo = false,
    bool startInstallment = false,
  }) async {
    final t = AppLocalizations.of(context);
    final allowed = await SocialAuthGate.guard(
      context,
      actionLabel: t.t('createPostTitle'),
    );
    if (!allowed || !mounted) return;

    final authSession = context.read<AuthProvider>().session;
    var canPostInstallments = authSession != null && !authSession.isCustomer;
    if (authSession?.isCustomer == true) {
      try {
        final settings = await context
            .read<FeedRepository>()
            .getCustomerPostingSettings();
        if (!mounted) return;
        if (!settings.postingEnabled) {
          AppSnackBar.showError(context, t.t('customerPostingDisabled'));
          return;
        }
        canPostInstallments = settings.installmentsEnabled;
      } catch (_) {
        // Older servers can still accept regular posts.
      }
    }

    if (!mounted) return;
    final authorName = authSession?.user.name ?? t.t('socialFeedTitle');
    final draft = await Navigator.of(context).push<FacebookPostDraft>(
      MaterialPageRoute<FacebookPostDraft>(
        fullscreenDialog: true,
        builder: (_) => FacebookCreatePostScreen(
          authorName: authorName,
          canPostInstallments: canPostInstallments,
          initialImageSource: initialImageSource,
          initialPickVideo: initialPickVideo,
          startInstallment: startInstallment,
        ),
      ),
    );
    if (draft == null || !mounted) return;

    final feed = context.read<FeedProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final pendingMsg = t.t('postSubmittedPending');
    final publishedMsg = t.t('postPublished');

    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    }

    try {
      final created = await feed.createCustomerPost(
        title: draft.title,
        content: draft.content,
        installmentAmounts: draft.installmentAmounts,
        mediaFile: draft.mediaFile,
        thumbnailFile: draft.thumbnailFile,
        sizeSummary: draft.sizeSummary,
      );
      messenger.showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFF067647),
          content: Text(created.isPending ? pendingMsg : publishedMsg),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          backgroundColor: Colors.red.shade700,
          content: Text(extractApiMessage(e)),
        ),
      );
    }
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
    final t = AppLocalizations.of(context);
    final localeProvider = context.watch<LocaleProvider>();
    final auth = context.watch<AuthProvider>();
    final feed = context.watch<FeedProvider>();
    final session = auth.session;
    final isCustomer = session?.isCustomer == true;
    final isStaff = session?.isStaff == true;
    final isAuthenticated = auth.isAuthenticated;

    final chatUnread = context.select<ChatProvider, int>(
      (c) => c.threads.fold<int>(0, (sum, item) => sum + item.unreadCount),
    );
    final query = _searchController.text.trim().toLowerCase();
    final visiblePosts = query.isEmpty
        ? feed.posts
        : feed.posts.where((p) {
            return p.title.toLowerCase().contains(query) ||
                p.content.toLowerCase().contains(query) ||
                p.authorName.toLowerCase().contains(query) ||
                p.locationName.toLowerCase().contains(query);
          }).toList();

    return Scaffold(
      backgroundColor: const Color(0xFFF0F2F5),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0.4,
        titleSpacing: 14,
        title: Row(
          children: [
            Flexible(
              child: Text(
                t.t('socialFeedTitle'),
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 22,
                  letterSpacing: -0.4,
                  color: Color(0xFF1877F2),
                ),
              ),
            ),
          ],
        ),
        actions: [
          _AppBarCircleBtn(
            tooltip: t.t('newPostTitle'),
            icon: Icons.add_rounded,
            onPressed: () => _openCreatePostSheet(),
          ),
          _AppBarCircleBtn(
            tooltip: t.t('search'),
            icon: _showSearchBar ? Icons.close_rounded : Icons.search_rounded,
            onPressed: () => setState(() {
              _showSearchBar = !_showSearchBar;
              if (!_showSearchBar) _searchController.clear();
            }),
          ),
          _AppBarCircleBtn(
            tooltip: t.t('storageUsageTitle'),
            icon: Icons.storage_rounded,
            onPressed: () => showFeedCacheManagerSheet(context),
          ),
          _AppBarCircleBtn(
            tooltip: t.t('inquire'),
            icon: Icons.chat_bubble_rounded,
            badgeCount: chatUnread,
            onPressed: () async {
              if (!isAuthenticated) {
                await SocialAuthGate.showAuthModal(context);
                return;
              }
              if (context.mounted) {
                context.push(
                  isStaff ? AppRoutes.staffChats : AppRoutes.customerChats,
                );
              }
            },
          ),
          PopupMenuButton<String>(
            tooltip: 'Menu',
            icon: CircleAvatar(
              radius: 16,
              backgroundColor: const Color(0xFFE7F3FF),
              child: isAuthenticated
                  ? Text(
                      safeInitial(session?.user.name ?? 'U', fallback: 'U'),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF1877F2),
                      ),
                    )
                  : const Icon(Icons.menu_rounded,
                      size: 18, color: Color(0xFF1C1E21)),
            ),
            onSelected: (value) {
              if (value == 'lang') {
                localeProvider.toggleLanguage();
              } else if (value == 'downloader') {
                openPlaylistsWithPolicy(context);
              } else if (value == 'dashboard') {
                context.go(isCustomer
                    ? AppRoutes.customerHome
                    : AppRoutes.staffDashboard);
              } else if (value == 'staff_login') {
                _openStaffPin();
              } else if (value == 'login') {
                SocialAuthGate.showAuthModal(context);
              }
            },
            itemBuilder: (_) => [
              if (isAuthenticated)
                PopupMenuItem(
                  value: 'dashboard',
                  child: Row(
                    children: [
                      const Icon(Icons.dashboard_outlined, size: 18),
                      const SizedBox(width: 8),
                      Text(t.t('dashboard')),
                    ],
                  ),
                )
              else ...[
                PopupMenuItem(
                  value: 'login',
                  child: Row(
                    children: [
                      const Icon(Icons.login_rounded, size: 18),
                      const SizedBox(width: 8),
                      Text(t.t('login')),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'staff_login',
                  child: Row(
                    children: [
                      const Icon(Icons.admin_panel_settings_outlined, size: 18),
                      const SizedBox(width: 8),
                      Text(t.t('staffLogin')),
                    ],
                  ),
                ),
              ],
              PopupMenuItem(
                value: 'downloader',
                child: Row(
                  children: [
                    const Icon(Icons.download_for_offline_rounded, size: 18),
                    const SizedBox(width: 8),
                    Text(t.t('webDownloaderTitle')),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'lang',
                child: Row(
                  children: [
                    const Icon(Icons.translate_rounded, size: 18),
                    const SizedBox(width: 8),
                    Text(t.t('switchLanguageLabel')),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => feed.refresh(),
        child: ListView(
          controller: _scrollController,
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            if (_showSearchBar)
              Container(
                color: Colors.white,
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                child: TextField(
                  controller: _searchController,
                  autofocus: true,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: t.t('searchFeedHint'),
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    suffixIcon: _searchController.text.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 18),
                            onPressed: () =>
                                setState(() => _searchController.clear()),
                          ),
                    filled: true,
                    fillColor: const Color(0xFFF0F2F5),
                    contentPadding: const EdgeInsets.symmetric(vertical: 8),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
            _PostComposerBar(
              userName: session?.user.name ?? t.t('socialFeedTitle'),
              isGuest: session == null,
              onTap: () => _openCreatePostSheet(),
              onPickPhoto: () => _openCreatePostSheet(
                initialImageSource: ImageSource.gallery,
              ),
            ),
            _FeedHighlightsStrip(
              userName: session?.user.name ?? t.t('socialFeedTitle'),
              isStoreStaff: isStaff,
              posts: feed.posts,
              onCreateStoreHighlight: () => context.push(AppRoutes.staffFeed),
              onOpenPostMedia: (post) {
                if (post.hasVideo) {
                  _FacebookPostCard(
                    post: post,
                    isLoggedInCustomer: isAuthenticated,
                    currentCustomerId:
                        isAuthenticated ? (session?.user.id ?? 0) : 0,
                  )._playPostVideo(context, post);
                } else {
                  final imgs = post.displayImageUrls;
                  if (imgs.isNotEmpty) {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        fullscreenDialog: true,
                        builder: (_) => _FullScreenImageViewer(
                          images: imgs,
                          initialIndex: 0,
                        ),
                      ),
                    );
                  }
                }
              },
            ),
            if (feed.uploadProgress != null)
              _UploadingPostCard(
                authorName: session?.user.name ?? t.t('socialFeedTitle'),
                title: feed.uploadingTitle,
                progress: feed.uploadProgress!,
                stage: feed.uploadStage,
                sizeSummary: feed.uploadingSizeSummary,
                previewFile: feed.uploadingPreviewFile,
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
                    final (key, labelKey) = _filters[index];
                    final selected = feed.selectedType == key;
                    return ChoiceChip(
                      label: Text(t.t(labelKey)),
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
              Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ErrorStateWidget(
                      message:
                          '${feed.error!}\n(${feed.currentServerUrl.isEmpty ? '-' : feed.currentServerUrl})',
                      onRetry: () => feed.refresh(),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: () => context.push(AppRoutes.settings),
                      icon: const Icon(Icons.settings_outlined, size: 18),
                      label: Text(t.t('serverSettings')),
                    ),
                  ],
                ),
              )
            else if (visiblePosts.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: EmptyStateWidget(message: t.t('noPostsYet')),
              )
            else
              ...visiblePosts.map(
                (post) => _FacebookPostCard(
                  post: post,
                  isLoggedInCustomer: isAuthenticated,
                  currentCustomerId:
                      isAuthenticated ? (session?.user.id ?? 0) : 0,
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
              items: [
                BottomNavigationBarItem(
                    icon: const Icon(Icons.home), label: t.t('dashboard')),
                BottomNavigationBarItem(
                    icon: const Icon(Icons.dynamic_feed),
                    label: t.t('socialNavLabel')),
                BottomNavigationBarItem(
                    icon: const Icon(Icons.assignment), label: t.t('loans')),
                BottomNavigationBarItem(
                    icon: const Icon(Icons.chat), label: t.t('inquire')),
                BottomNavigationBarItem(
                    icon: const Icon(Icons.person), label: t.t('profile')),
              ],
            )
          : isStaff
              ? BottomNavigationBar(
                  currentIndex: 1,
                  type: BottomNavigationBarType.fixed,
                  onTap: (index) {
                    if (index == 0) context.go(AppRoutes.staffDashboard);
                    if (index == 2) context.push(AppRoutes.staffLoans);
                    if (index == 3) context.push(AppRoutes.staffCalculate);
                    if (index == 4) context.push(AppRoutes.staffChats);
                  },
                  items: [
                    BottomNavigationBarItem(
                        icon: const Icon(Icons.home_rounded),
                        label: t.t('dashboard')),
                    BottomNavigationBarItem(
                        icon: const Icon(Icons.dynamic_feed),
                        label: t.t('socialNavLabel')),
                    BottomNavigationBarItem(
                        icon: const Icon(Icons.assignment),
                        label: t.t('loans')),
                    const BottomNavigationBarItem(
                        icon: Icon(Icons.calculate), label: 'Calculate'),
                    const BottomNavigationBarItem(
                        icon: Icon(Icons.chat), label: 'Chat'),
                  ],
                )
              : BottomNavigationBar(
                  currentIndex: 0,
                  type: BottomNavigationBarType.fixed,
                  selectedItemColor: const Color(0xFF1877F2),
                  unselectedItemColor: const Color(0xFF667085),
                  onTap: (index) async {
                    if (index == 0) {
                      feed.refresh(postType: 'all');
                      if (_scrollController.hasClients) {
                        _scrollController.animateTo(
                          0,
                          duration: const Duration(milliseconds: 250),
                          curve: Curves.easeOut,
                        );
                      }
                    } else if (index == 1) {
                      await openPlaylistsWithPolicy(context);
                    } else if (index == 2) {
                      await _openCreatePostSheet();
                    } else if (index == 3) {
                      await SocialAuthGate.guard(
                        context,
                        actionLabel: t.t('inquire'),
                        onAuthorized: () {
                          if (!context.mounted) return;
                          final isStaffUser =
                              context.read<AuthProvider>().session?.isStaff ==
                                  true;
                          context.push(isStaffUser
                              ? AppRoutes.staffChats
                              : AppRoutes.customerChats);
                        },
                      );
                    } else if (index == 4) {
                      await SocialAuthGate.showAuthModal(context);
                    }
                  },
                  items: [
                    BottomNavigationBarItem(
                      icon: const Icon(Icons.dynamic_feed_rounded),
                      label: t.t('socialNavLabel'),
                    ),
                    BottomNavigationBarItem(
                      icon: const Icon(Icons.download_for_offline_rounded),
                      label: t.t('playlistsTabLabel'),
                    ),
                    BottomNavigationBarItem(
                      icon: const Icon(Icons.add_circle_outline_rounded),
                      label: t.t('post'),
                    ),
                    BottomNavigationBarItem(
                      icon: const Icon(Icons.chat_bubble_outline_rounded),
                      label: t.t('inquire'),
                    ),
                    BottomNavigationBarItem(
                      icon: const Icon(Icons.person_outline_rounded),
                      label: t.t('login'),
                    ),
                  ],
                ),
    );
  }
}

class _AppBarCircleBtn extends StatelessWidget {
  const _AppBarCircleBtn({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.badgeCount = 0,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          CircleAvatar(
            radius: 17,
            backgroundColor: const Color(0xFFF0F2F5),
            child: IconButton(
              tooltip: tooltip,
              padding: EdgeInsets.zero,
              icon: Icon(icon, size: 20, color: const Color(0xFF1C1E21)),
              onPressed: onPressed,
            ),
          ),
          if (badgeCount > 0)
            Positioned(
              right: -2,
              top: -2,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: const Color(0xFFE41E3F),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
                child: Text(
                  badgeCount > 9 ? '9+' : '$badgeCount',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PostComposerBar extends StatelessWidget {
  const _PostComposerBar({
    required this.userName,
    required this.onTap,
    required this.onPickPhoto,
    this.isGuest = false,
  });

  final String userName;
  final VoidCallback onTap;
  final VoidCallback onPickPhoto;
  final bool isGuest;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
      margin: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: const Color(0xFFE7F3FF),
            child: isGuest
                ? const Icon(Icons.person_outline, color: Color(0xFF1877F2))
                : Text(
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
                child: Text(
                  t.t('whatsOnYourMind'),
                  style: const TextStyle(
                    color: Color(0xFF65676B),
                    fontSize: 15,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          IconButton(
            tooltip: t.t('photoLabel'),
            onPressed: onPickPhoto,
            icon: const Icon(Icons.photo_library_outlined,
                color: Color(0xFF45BD62), size: 24),
          ),
        ],
      ),
    );
  }
}

class _FeedHighlightsStrip extends StatelessWidget {
  const _FeedHighlightsStrip({
    required this.userName,
    required this.isStoreStaff,
    required this.posts,
    required this.onCreateStoreHighlight,
    required this.onOpenPostMedia,
  });

  final String userName;
  final bool isStoreStaff;
  final List<FeedPostModel> posts;
  final VoidCallback onCreateStoreHighlight;
  final ValueChanged<FeedPostModel> onOpenPostMedia;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final mediaPosts = posts
        .where((p) =>
            p.displayImageUrls.isNotEmpty ||
            p.thumbnailUrl.trim().isNotEmpty ||
            p.hasVideo)
        .take(10)
        .toList();

    if (!isStoreStaff && mediaPosts.isEmpty) {
      return const SizedBox.shrink();
    }

    final itemCount = (isStoreStaff ? 1 : 0) + mediaPosts.length;

    return Container(
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(vertical: 6),
      height: 86,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        itemCount: itemCount,
        separatorBuilder: (_, __) => const SizedBox(width: 6),
        itemBuilder: (context, index) {
          if (isStoreStaff && index == 0) {
            return GestureDetector(
              onTap: onCreateStoreHighlight,
              child: Container(
                width: 58,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: const Color(0xFFE4E6EB)),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(9),
                  child: Column(
                    children: [
                      Expanded(
                        flex: 5,
                        child: Container(
                          width: double.infinity,
                          color: const Color(0xFFE7F3FF),
                          child: Center(
                            child: Text(
                              safeInitial(userName, fallback: 'S'),
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFF1877F2),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 5,
                        child: Stack(
                          clipBehavior: Clip.none,
                          alignment: Alignment.center,
                          children: [
                            Positioned(
                              top: -9,
                              child: Container(
                                padding: const EdgeInsets.all(1.5),
                                decoration: const BoxDecoration(
                                  color: Colors.white,
                                  shape: BoxShape.circle,
                                ),
                                child: const CircleAvatar(
                                  radius: 8,
                                  backgroundColor: Color(0xFF1877F2),
                                  child: Icon(Icons.add,
                                      size: 11, color: Colors.white),
                                ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(3, 8, 3, 2),
                              child: Text(
                                t.t('createStoryLabel'),
                                maxLines: 2,
                                textAlign: TextAlign.center,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 8.5,
                                  height: 1.05,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF1C1E21),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }

          final postIndex = isStoreStaff ? index - 1 : index;
          final post = mediaPosts[postIndex];
          final coverUrl = post.thumbnailUrl.trim().isNotEmpty
              ? post.thumbnailUrl.trim()
              : (post.displayImageUrls.isNotEmpty
                  ? post.displayImageUrls.first
                  : '');
          final localFallback =
              context.read<FeedProvider>().localPreviewForPost(post.id);

          return GestureDetector(
            onTap: () => onOpenPostMedia(post),
            child: Container(
              width: 58,
              decoration: BoxDecoration(
                color: const Color(0xFF1E293B),
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: const Color(0xFFE4E6EB)),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (coverUrl.isNotEmpty || localFallback != null)
                      AuthNetworkImage(
                        url: coverUrl,
                        localFallbackFile: localFallback,
                        memCacheWidth: 160,
                        fit: BoxFit.cover,
                        showSpinner: false,
                        fallback: Container(
                          color: const Color(0xFFE7F3FF),
                          child: const Center(
                            child: Icon(
                              Icons.storefront_rounded,
                              size: 20,
                              color: Color(0xFF1877F2),
                            ),
                          ),
                        ),
                      ),
                    Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withValues(alpha: 0.12),
                            Colors.transparent,
                            Colors.black.withValues(alpha: 0.65),
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      top: 4,
                      left: 4,
                      child: Container(
                        padding: const EdgeInsets.all(1),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: const Color(0xFF1877F2),
                            width: 1.5,
                          ),
                        ),
                        child: CircleAvatar(
                          radius: 7.5,
                          backgroundColor: const Color(0xFFE7F3FF),
                          child: ClipOval(
                            child: AuthNetworkImage(
                              url: post.authorAvatarUrl,
                              width: 15,
                              height: 15,
                              memCacheWidth: 40,
                              showSpinner: false,
                              fallback: Text(
                                safeInitial(post.authorName, fallback: 'K'),
                                style: const TextStyle(
                                  fontSize: 7.5,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF1877F2),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (post.hasVideo)
                      const Positioned(
                        top: 4,
                        right: 4,
                        child: Icon(
                          Icons.play_circle_fill_rounded,
                          color: Colors.white,
                          size: 12,
                        ),
                      ),
                    Positioned(
                      left: 4,
                      right: 4,
                      bottom: 4,
                      child: Text(
                        post.authorName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 8.5,
                          fontWeight: FontWeight.w700,
                          shadows: [
                            Shadow(color: Colors.black45, blurRadius: 3),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _UploadingPostCard extends StatelessWidget {
  const _UploadingPostCard({
    required this.authorName,
    required this.progress,
    this.title,
    this.stage,
    this.sizeSummary,
    this.previewFile,
  });

  final String authorName;
  final double progress;
  final String? title;
  final String? stage;
  final String? sizeSummary;
  final File? previewFile;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (previewFile != null && previewFile!.existsSync()) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.file(
                    previewFile!,
                    width: 44,
                    height: 44,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 10),
              ] else ...[
                CircleAvatar(
                  radius: 18,
                  backgroundColor: const Color(0xFFE7F3FF),
                  child: Text(
                    safeInitial(authorName, fallback: 'U'),
                    style: const TextStyle(
                      color: Color(0xFF1877F2),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      authorName,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    if (title != null && title!.isNotEmpty)
                      Text(
                        title!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFF65676B),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FeedUploadProgressBanner(
            progress: progress,
            stage: stage,
            sizeSummary: sizeSummary,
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
  });

  final FeedPostModel post;
  final bool isLoggedInCustomer;
  final int currentCustomerId;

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
    final t = AppLocalizations.of(context);
    final allowed = await SocialAuthGate.guard(
      context,
      actionLabel: t.t('like'),
    );
    if (!allowed || !context.mounted) return;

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
          final t = AppLocalizations.of(ctx);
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
            initialChildSize: 0.72,
            maxChildSize: 0.92,
            builder: (ctx, scrollCtrl) => Padding(
              padding: EdgeInsets.only(
                  bottom: MediaQuery.viewInsetsOf(ctx).bottom),
              child: Column(
                children: [
                  const SizedBox(height: 10),
                  Text(
                    t.t('comments'),
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const Divider(),
                  Expanded(
                    child: loading
                        ? const Center(child: CircularProgressIndicator())
                        : comments.isEmpty
                            ? Center(child: Text(t.t('noCommentsYet')))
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
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: commentCtrl,
                            decoration: InputDecoration(
                              hintText: t.t('writeComment'),
                              border: const OutlineInputBorder(),
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 8),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.filled(
                          onPressed: () async {
                            final text = commentCtrl.text.trim();
                            if (text.isEmpty) return;
                            await SocialAuthGate.guard(
                              ctx,
                              actionLabel: t.t('comment'),
                              onAuthorized: () async {
                                commentCtrl.clear();
                                final added =
                                    await feed.addComment(post.id, text);
                                if (ctx.mounted) {
                                  setSheetState(
                                      () => comments = [added, ...comments]);
                                }
                              },
                            );
                          },
                          icon: const Icon(Icons.send),
                        ),
                      ],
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

  Future<void> _handleInquire(
    BuildContext context, {
    InstallmentPlanOption? selectedPlan,
  }) async {
    final t = AppLocalizations.of(context);
    if (selectedPlan == null &&
        post.ctaType == 'call' &&
        post.ctaPhone.isNotEmpty) {
      final uri = Uri(scheme: 'tel', path: post.ctaPhone);
      await launchUrl(uri, mode: LaunchMode.externalApplication);
      return;
    }
    await SocialAuthGate.guard(
      context,
      actionLabel: selectedPlan != null
          ? t.t('applyInstallment')
          : t.t('inquire'),
      onAuthorized: () async {
        try {
          final auth = context.read<AuthProvider>();
          if (auth.session?.isStaff == true) {
            if (context.mounted) context.push(AppRoutes.staffChats);
            return;
          }
          final chat = context.read<ChatProvider>();
          final subject = selectedPlan != null
              ? '${post.title} (${selectedPlan.months} ${t.t('monthsLabel')})'
              : post.title;
          final threadId = await chat.createCustomerChat(
            subject: subject,
          );
          if (!context.mounted) return;
          if (threadId != null && threadId > 0) {
            if (selectedPlan != null) {
              final down = post.effectiveDownPayment;
              final priceText = post.price != null
                  ? AppFormatters.formatMoney(post.price!, post.currency)
                  : '-';
              final downText = down != null
                  ? AppFormatters.formatMoney(down, post.currency)
                  : '-';
              final monthlyText = AppFormatters.formatMoney(
                selectedPlan.monthlyPayment,
                post.currency,
              );
              await chat.sendText(
                threadId,
                'សូមស្នើបង់រំលស់៖\n'
                '• ផលិតផល៖ ${post.title}\n'
                '• តម្លៃពេញ៖ $priceText\n'
                '• កក់មុន៖ $downText\n'
                '• រយៈពេល៖ ${selectedPlan.months} ខែ ($monthlyText/ខែ)',
                isCustomer: true,
                channel: ChatChannel.live,
              );
              if (!context.mounted) return;
            }
            context.push('/customer/chats/$threadId', extra: ChatChannel.live);
          } else {
            context.push(AppRoutes.customerChats);
          }
        } catch (e) {
          if (context.mounted) {
            AppSnackBar.showError(context, extractApiMessage(e));
          }
        }
      },
    );
  }

  Future<void> _savePostVideoOffline(BuildContext context, FeedPostModel post) async {
    final rawUrl = post.primaryVideoUrl;
    if (rawUrl == null || rawUrl.isEmpty) return;
    final t = AppLocalizations.of(context);
    final feed = context.read<FeedProvider>();
    try {
      await feed.quickSaveVideoLink(
        rawUrl,
        videoTitle: post.title.trim().isEmpty ? null : post.title.trim(),
        defaultPlaylistTitle: t.t('defaultPlaylistTitle'),
        ownerName: t.t('myDevice'),
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(t.t('videoAddedToPlaylist')),
          action: SnackBarAction(
            label: t.t('openPlaylists'),
            onPressed: () => openPlaylistsWithPolicy(context),
          ),
        ),
      );
    } catch (e) {
      if (context.mounted) AppSnackBar.showError(context, extractApiMessage(e));
    }
  }

  Future<void> _playPostVideo(BuildContext context, FeedPostModel post) async {
    final rawUrl = post.primaryVideoUrl;
    if (rawUrl == null || rawUrl.isEmpty) return;
    final feed = context.read<FeedProvider>();
    final cachedFile = await feed.mediaCache.getOrCacheVideoFile(rawUrl);
    if (!context.mounted) return;
    final title = post.title.trim().isNotEmpty ? post.title.trim() : 'Video';
    final playlist = SocialPlaylistModel(
      id: post.id,
      uuid: post.uuid,
      title: title,
      coverUrl: post.thumbnailUrl,
      itemsCount: 1,
      items: [
        SocialPlaylistItemModel(
          id: post.id,
          playlistId: post.id,
          sourcePlatform: 'direct',
          sourceUrl: rawUrl,
          embedUrl: rawUrl,
          title: title,
          thumbnailUrl: post.thumbnailUrl,
          localFilePath: cachedFile?.path,
        ),
      ],
    );
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PlaylistPlayerScreen(playlist: playlist),
      ),
    );
  }

  Future<void> _handleMenuAction(BuildContext context, String action) async {
    final t = AppLocalizations.of(context);
    final feed = context.read<FeedProvider>();
    if (action == 'copy_link') {
      await Clipboard.setData(
          ClipboardData(text: 'https://pos.kytech.info/feed/${post.id}'));
      if (context.mounted) AppSnackBar.showSuccess(context, t.t('linkCopied'));
      return;
    }

    final actionLabel = switch (action) {
      'bookmark' => t.t('savePost'),
      'share' => t.t('share'),
      'delete' => t.t('delete'),
      'block' => t.t('blockAuthor'),
      'report' => t.t('reportPost'),
      _ => null,
    };

    await SocialAuthGate.guard(
      context,
      actionLabel: actionLabel,
      onAuthorized: () async {
        if (action == 'bookmark') {
          await feed.toggleBookmark(post.id);
        } else if (action == 'share') {
          await feed.sharePost(post.id);
          if (context.mounted) {
            AppSnackBar.showSuccess(context, t.t('postShared'));
          }
        } else if (action == 'delete') {
          await feed.deleteCustomerPost(post.id);
          if (context.mounted) {
            AppSnackBar.showSuccess(context, t.t('postDeleted'));
          }
        } else if (action == 'block') {
          await feed.blockAuthor(post.authorType, post.authorId);
          if (context.mounted) {
            AppSnackBar.showSuccess(context, t.t('authorBlocked'));
          }
        } else if (action == 'report') {
          await feed.reportPost(post.id, 'inappropriate');
          if (context.mounted) {
            AppSnackBar.showSuccess(context, t.t('postReported'));
          }
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final auth = context.read<AuthProvider>();
    final images = post.displayImageUrls;
    final isOwnCustomerPost = isLoggedInCustomer &&
        post.authorType == auth.actorType &&
        post.authorId == currentCustomerId;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: post.isPending
            ? Border.all(color: const Color(0xFFF59E0B), width: 1.2)
            : null,
      ),
      margin: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (post.isPending)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              color: const Color(0xFFFFF8E1),
              child: Row(
                children: [
                  const Icon(Icons.hourglass_top_rounded,
                      size: 16, color: Color(0xFFB45309)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      t.t('postPendingApproval'),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF92400E),
                      ),
                    ),
                  ),
                ],
              ),
            ),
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
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              [
                                if (post.locationName.isNotEmpty)
                                  post.locationName,
                                if (post.publishedAt.isNotEmpty)
                                  AppFormatters.formatDate(post.publishedAt),
                              ].join(' • '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 12, color: Color(0xFF65676B)),
                            ),
                          ),
                          const SizedBox(width: 5),
                          Icon(
                            post.isPending ? Icons.lock_clock : Icons.public,
                            size: 12.5,
                            color: const Color(0xFF65676B),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  onSelected: (v) => _handleMenuAction(context, v),
                  itemBuilder: (_) => [
                    if (!post.isPending) ...[
                      PopupMenuItem(
                        value: 'bookmark',
                        child: Text(post.isBookmarked
                            ? t.t('removeSaved')
                            : t.t('savePost')),
                      ),
                      PopupMenuItem(
                          value: 'share', child: Text(t.t('reshare'))),
                      PopupMenuItem(
                          value: 'copy_link', child: Text(t.t('copyLink'))),
                    ],
                    if (isOwnCustomerPost)
                      PopupMenuItem(
                        value: 'delete',
                        child: Text(t.t('delete'),
                            style: const TextStyle(color: Colors.red)),
                      )
                    else ...[
                      PopupMenuItem(
                          value: 'report', child: Text(t.t('reportPost'))),
                      PopupMenuItem(
                          value: 'block', child: Text(t.t('blockAuthor'))),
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
                if (post.hasInstallmentPlans)
                  InstallmentPlanCard(
                    post: post,
                    onApplyPlan: (plan) =>
                        _handleInquire(context, selectedPlan: plan),
                  )
                else if (post.estimatedMonthlyPayment != null ||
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
                            '${t.t('estPrefix')} ${AppFormatters.formatMoney(post.estimatedMonthlyPayment!, post.currency)}${t.t('perMonth')}',
                            style: const TextStyle(
                              color: Color(0xFF1877F2),
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      if (post.price != null && post.price! > 0)
                        Chip(
                          label: Text(
                            '${t.t('pricePrefix')}: ${AppFormatters.formatMoney(post.price!, post.currency)}',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (post.hasVideo) ...[
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Column(
                  children: [
                    GestureDetector(
                      onTap: () => _playPostVideo(context, post),
                      child: AspectRatio(
                        aspectRatio: 16 / 9,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Container(color: const Color(0xFF101828)),
                            if (post.thumbnailUrl.trim().isNotEmpty ||
                                context
                                        .watch<FeedProvider>()
                                        .localPreviewForPost(post.id) !=
                                    null)
                              AuthNetworkImage(
                                url: post.thumbnailUrl,
                                localFallbackFile: context
                                    .watch<FeedProvider>()
                                    .localPreviewForPost(post.id),
                                memCacheWidth: 720,
                                fit: BoxFit.cover,
                                fallback: const SizedBox.shrink(),
                              ),
                            Center(
                              child: Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.62),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.play_arrow_rounded,
                                  color: Colors.white,
                                  size: 36,
                                ),
                              ),
                            ),
                            if (post.primaryVideoUrl != null)
                              Positioned(
                                top: 8,
                                left: 8,
                                child: FutureBuilder<File?>(
                                  future: context
                                      .read<FeedProvider>()
                                      .mediaCache
                                      .getCachedVideoFileIfPresent(
                                          post.primaryVideoUrl!),
                                  builder: (_, snap) {
                                    if (snap.data == null) {
                                      return const SizedBox.shrink();
                                    }
                                    return Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF067647)
                                            .withValues(alpha: 0.9),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        t.t('cachedOfflineBadge'),
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 8),
                      decoration: const BoxDecoration(
                        color: Color(0xFFF8FAFC),
                        border: Border(
                          top: BorderSide(color: Color(0xFFE4E7EC)),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextButton.icon(
                              onPressed: () => _playPostVideo(context, post),
                              icon: const Icon(Icons.play_circle_outline_rounded,
                                  size: 18),
                              label: Text(
                                t.t('watchVideoLabel'),
                                style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton.tonalIcon(
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFFE7F3FF),
                              foregroundColor: const Color(0xFF1877F2),
                              visualDensity: VisualDensity.compact,
                            ),
                            onPressed: () => _savePostVideoOffline(context, post),
                            icon: const Icon(
                                Icons.download_for_offline_rounded,
                                size: 18),
                            label: Text(
                              t.t('saveOfflineShort'),
                              style: const TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (images.isNotEmpty) ...[
            const SizedBox(height: 10),
            _PostImageGallery(
              images: images,
              localFallbackFile:
                  context.watch<FeedProvider>().localPreviewForPost(post.id),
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
                Row(
                  children: [
                    if (post.likesCount > 0 || post.myReaction != null) ...[
                      Container(
                        padding: const EdgeInsets.all(3),
                        decoration: const BoxDecoration(
                          color: Color(0xFF1877F2),
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          _emojiFor(post.myReaction),
                          style: const TextStyle(fontSize: 10),
                        ),
                      ),
                      const SizedBox(width: 5),
                    ] else ...[
                      Text(
                        _emojiFor(post.myReaction),
                        style: const TextStyle(fontSize: 13),
                      ),
                      const SizedBox(width: 4),
                    ],
                    Text(
                      '${post.likesCount}',
                      style: const TextStyle(
                          fontSize: 12.5, color: Color(0xFF65676B)),
                    ),
                  ],
                ),
                Text(
                  '${post.commentsCount} ${t.t('commentsCountLabel')} • ${post.sharesCount} ${t.t('sharesCountLabel')} • ${post.viewsCount} ${t.t('viewsCountLabel')}',
                  style:
                      const TextStyle(fontSize: 12.5, color: Color(0xFF65676B)),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          if (!post.isPending)
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () => SocialAuthGate.guard(
                      context,
                      actionLabel: t.t('like'),
                      onAuthorized: () => context
                          .read<FeedProvider>()
                          .react(post.id, post.myReaction ?? 'like'),
                    ),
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
                                ? t.t(post.myReaction ?? 'like')
                                : t.t('like'),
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
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.mode_comment_outlined,
                              size: 18, color: Color(0xFF65676B)),
                          const SizedBox(width: 6),
                          Text(t.t('comment'),
                              style: const TextStyle(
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
                            post.ctaType == 'call'
                                ? t.t('call')
                                : t.t('inquire'),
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

class _PostImageGallery extends StatefulWidget {
  const _PostImageGallery({
    required this.images,
    this.localFallbackFile,
  });

  final List<String> images;
  final File? localFallbackFile;

  @override
  State<_PostImageGallery> createState() => _PostImageGalleryState();
}

class _PostImageGalleryState extends State<_PostImageGallery> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        AspectRatio(
          aspectRatio: 16 / 10,
          child: PageView.builder(
            itemCount: widget.images.length,
            onPageChanged: (idx) => setState(() => _index = idx),
            itemBuilder: (_, idx) => GestureDetector(
              onTap: () => _openFullScreenViewer(context, idx),
              child: AuthNetworkImage(
                url: widget.images[idx],
                localFallbackFile: idx == 0 ? widget.localFallbackFile : null,
                memCacheWidth: 720,
                fit: BoxFit.cover,
                fallback: Container(
                  color: const Color(0xFFF3F6FA),
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.broken_image_outlined,
                        size: 36,
                        color: Color(0xFF98A2B3),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        widget.images[idx].split('/').last,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: Color(0xFF667085),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        if (widget.images.length > 1)
          Positioned(
            top: 10,
            right: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                '${_index + 1} / ${widget.images.length}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
      ],
    );
  }

  void _openFullScreenViewer(BuildContext context, int initialIndex) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => _FullScreenImageViewer(
          images: widget.images,
          initialIndex: initialIndex,
        ),
      ),
    );
  }
}

class _FullScreenImageViewer extends StatefulWidget {
  const _FullScreenImageViewer({
    required this.images,
    required this.initialIndex,
  });

  final List<String> images;
  final int initialIndex;

  @override
  State<_FullScreenImageViewer> createState() => _FullScreenImageViewerState();
}

class _FullScreenImageViewerState extends State<_FullScreenImageViewer> {
  late final PageController _controller;
  late int _currentIndex;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _controller = PageController(initialPage: widget.initialIndex);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: widget.images.length > 1
            ? Text('${_currentIndex + 1} / ${widget.images.length}')
            : null,
      ),
      body: PageView.builder(
        controller: _controller,
        itemCount: widget.images.length,
        onPageChanged: (idx) => setState(() => _currentIndex = idx),
        itemBuilder: (_, idx) => InteractiveViewer(
          minScale: 1.0,
          maxScale: 4.0,
          child: Center(
            child: AuthNetworkImage(
              url: widget.images[idx],
              fit: BoxFit.contain,
              fallback: const Icon(
                Icons.broken_image_outlined,
                color: Colors.white54,
                size: 48,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
