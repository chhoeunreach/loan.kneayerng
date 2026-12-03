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
import '../widgets/installment_plan_card.dart';
import '../widgets/installment_post_fields.dart';
import '../widgets/social_auth_gate.dart';
import '../widgets/video_playlists_view.dart';

class PublicFeedScreen extends StatefulWidget {
  const PublicFeedScreen({super.key});

  @override
  State<PublicFeedScreen> createState() => _PublicFeedScreenState();
}

class _PublicFeedScreenState extends State<PublicFeedScreen> {
  final _scrollController = ScrollController();
  int _activeSection = 0; // 0 = Feed, 1 = Videos & Playlists
  bool _openingPostSheet = false;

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
    super.dispose();
  }

  Future<void> _openCreatePostSheet() async {
    if (_openingPostSheet) return;
    _openingPostSheet = true;
    try {
      await _showCreatePostSheet();
    } finally {
      _openingPostSheet = false;
    }
  }

  Future<void> _showCreatePostSheet() async {
    final t = AppLocalizations.of(context);
    final allowed = await SocialAuthGate.guard(
      context,
      actionLabel: t.t('createPostTitle'),
    );
    if (!allowed || !mounted) return;

    var canPostInstallments = false;
    if (context.read<AuthProvider>().session?.isCustomer == true) {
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
    final installmentValues = <String, String>{};
    var isInstallment = false;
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
                Text(
                  t.t('createPostTitle'),
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                if (canPostInstallments) ...[
                  DropdownButtonFormField<bool>(
                    initialValue: false,
                    items: [
                      DropdownMenuItem(
                        value: false,
                        child: Text(t.t('regularPost')),
                      ),
                      DropdownMenuItem(
                        value: true,
                        child: Text(t.t('installmentPost')),
                      ),
                    ],
                    onChanged: (value) =>
                        setModalState(() => isInstallment = value == true),
                  ),
                  const SizedBox(height: 10),
                ],
                TextField(
                  controller: titleCtrl,
                  decoration: InputDecoration(
                    labelText: t.t('postTitleLabel'),
                    hintText: t.t('postTitleHint'),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                if (isInstallment)
                  InstallmentPostFields(
                    values: installmentValues,
                    onChanged: (name, value) =>
                        setModalState(() => installmentValues[name] = value),
                  )
                else
                  TextField(
                    controller: contentCtrl,
                    maxLines: 3,
                    decoration: InputDecoration(
                      labelText: t.t('postDetailsLabel'),
                      hintText: t.t('postDetailsHint'),
                      border: const OutlineInputBorder(),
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
                        ? t.t('addPhoto')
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
                                context, t.t('titleRequired'));
                            return;
                          }
                          if (isInstallment &&
                              !InstallmentPostFields.isValid(installmentValues)) {
                            AppSnackBar.showError(
                              context, t.t('installmentAmountsInvalid'),
                            );
                            return;
                          }
                          setModalState(() => posting = true);
                          try {
                            final created = await context
                                .read<FeedProvider>()
                                .createCustomerPost(
                                  title: titleCtrl.text,
                                  content: isInstallment ? null : contentCtrl.text,
                                  installmentAmounts:
                                      isInstallment ? Map.of(installmentValues) : null,
                                  mediaFile: pickedImage,
                                );
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (mounted) {
                              AppSnackBar.showSuccess(
                                context,
                                created.isPending
                                    ? t.t('postSubmittedPending')
                                    : t.t('postPublished'),
                              );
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
                  child: Text(posting ? t.t('loading') : t.t('publishPost')),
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
    final t = AppLocalizations.of(context);
    final localeProvider = context.watch<LocaleProvider>();
    final auth = context.watch<AuthProvider>();
    final feed = context.watch<FeedProvider>();
    final session = auth.session;
    final isCustomer = session?.isCustomer == true;
    final isStaff = session?.isStaff == true;
    final isAuthenticated = auth.isAuthenticated;

    return Scaffold(
      backgroundColor: const Color(0xFFF0F2F5),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0.5,
        title: Row(
          children: [
            const CircleAvatar(
              radius: 16,
              backgroundImage: AssetImage('assets/images/logo.png'),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                t.t('socialFeedTitle'),
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 18,
                  color: Color(0xFF1877F2),
                ),
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: ActionChip(
              visualDensity: VisualDensity.compact,
              label: Text(
                t.t('switchLanguageLabel'),
                style:
                    const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
              ),
              onPressed: () => localeProvider.toggleLanguage(),
            ),
          ),
          if (session == null) ...[
            IconButton(
              tooltip: t.t('staffLogin'),
              onPressed: _openStaffPin,
              icon: const Icon(Icons.admin_panel_settings_outlined),
            ),
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFE7F3FF),
                  foregroundColor: const Color(0xFF1877F2),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () => SocialAuthGate.showAuthModal(context),
                icon: const Icon(Icons.person_outline_rounded, size: 17),
                label: Text(
                  t.t('login'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ] else ...[
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () => context.go(isCustomer
                    ? AppRoutes.customerHome
                    : AppRoutes.staffDashboard),
                icon: const Icon(Icons.dashboard_outlined, size: 17),
                label: Text(t.t('dashboard')),
              ),
            ),
          ],
        ],
      ),
      body: Column(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: _FeedSectionButton(
                    icon: Icons.dynamic_feed_rounded,
                    label: t.t('feedTabLabel'),
                    selected: _activeSection == 0,
                    onTap: () => setState(() => _activeSection = 0),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _FeedSectionButton(
                    icon: Icons.playlist_play_rounded,
                    label: t.t('playlistsTabLabel'),
                    selected: _activeSection == 1,
                    onTap: () {
                      setState(() => _activeSection = 1);
                      final f = context.read<FeedProvider>();
                      if (f.playlists.isEmpty && !f.playlistsLoading) {
                        f.loadPlaylists();
                      }
                    },
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: _activeSection == 1
                ? const VideoPlaylistsView()
                : RefreshIndicator(
                    onRefresh: () => feed.refresh(),
                    child: ListView(
                      controller: _scrollController,
                      padding: const EdgeInsets.only(bottom: 24),
                      children: [
                        _PostComposerBar(
                          userName:
                              session?.user.name ?? t.t('socialFeedTitle'),
                          isGuest: session == null,
                          onTap: _openCreatePostSheet,
                        ),
                        Container(
                          color: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: SizedBox(
                            height: 38,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                              itemCount: _filters.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(width: 8),
                              itemBuilder: (_, index) {
                                final (key, labelKey) = _filters[index];
                                final selected = feed.selectedType == key;
                                return ChoiceChip(
                                  label: Text(t.t(labelKey)),
                                  selected: selected,
                                  onSelected: (_) =>
                                      feed.refresh(postType: key),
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
                          Padding(
                            padding: const EdgeInsets.all(24),
                            child: EmptyStateWidget(
                                message: t.t('noPostsYet')),
                          )
                        else
                          ...feed.posts.map(
                            (post) => _FacebookPostCard(
                              post: post,
                              isLoggedInCustomer: isAuthenticated,
                              currentCustomerId: isAuthenticated
                                  ? (session?.user.id ?? 0)
                                  : 0,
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
          ),
        ],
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
                  currentIndex: feed.selectedType == 'product_promo' ? 1 : 0,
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
                      feed.refresh(postType: 'product_promo');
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
                      icon: const Icon(Icons.local_offer_outlined),
                      label: t.t('filterPromotions'),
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

class _FeedSectionButton extends StatelessWidget {
  const _FeedSectionButton({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFE7F3FF) : const Color(0xFFF2F4F7),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected
                ? const Color(0xFF1877F2)
                : const Color(0xFFE4E7EC),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 18,
              color: selected
                  ? const Color(0xFF1877F2)
                  : const Color(0xFF475467),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: selected
                      ? const Color(0xFF1877F2)
                      : const Color(0xFF344054),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PostComposerBar extends StatelessWidget {
  const _PostComposerBar({
    required this.userName,
    required this.onTap,
    this.isGuest = false,
  });

  final String userName;
  final VoidCallback onTap;
  final bool isGuest;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      margin: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: const Color(0xFFE7F3FF),
            child: Icon(
              isGuest ? Icons.person_outline : Icons.edit_outlined,
              color: const Color(0xFF1877F2),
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
                  style: const TextStyle(color: Color(0xFF65676B)),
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
