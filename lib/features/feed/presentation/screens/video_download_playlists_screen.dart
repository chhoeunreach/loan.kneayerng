import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/lang/app_localizations.dart';
import '../../../../core/routing/app_router.dart';
import '../../../../providers/auth_provider.dart';
import '../../../../providers/feed_provider.dart';
import '../widgets/social_auth_gate.dart';
import 'web_downloader_screen.dart';

/// Opens the standalone Video Downloader screen while enforcing the Admin Panel's
/// `public_playlists_enabled` guest-access policy.
Future<void> openPlaylistsWithPolicy(BuildContext context) async {
  final t = AppLocalizations.of(context);
  final auth = context.read<AuthProvider>();
  final feed = context.read<FeedProvider>();
  if (!auth.isAuthenticated && !feed.allowPublicPlaylists) {
    await SocialAuthGate.guard(
      context,
      actionLabel: t.t('webDownloaderTitle'),
      onAuthorized: () {
        if (context.mounted) context.push(AppRoutes.publicPlaylists);
      },
    );
    return;
  }
  context.push(AppRoutes.publicPlaylists);
}

/// Standalone screen that immediately renders the full ad-filtered Web
/// Downloader (`fdown.net`), controlled by Admin Panel login policy.
class VideoDownloadPlaylistsScreen extends StatefulWidget {
  const VideoDownloadPlaylistsScreen({super.key});

  @override
  State<VideoDownloadPlaylistsScreen> createState() =>
      _VideoDownloadPlaylistsScreenState();
}

class _VideoDownloadPlaylistsScreenState
    extends State<VideoDownloadPlaylistsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<FeedProvider>().refreshAccessPolicy();
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final auth = context.watch<AuthProvider>();
    final feed = context.watch<FeedProvider>();
    final blockedByAdmin = !auth.isAuthenticated && !feed.allowPublicPlaylists;

    return Scaffold(
      backgroundColor: const Color(0xFFF0F2F5),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0.5,
        title: Text(
          t.t('webDownloaderTitle'),
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            color: Color(0xFF101828),
          ),
        ),
        actions: [
          if (feed.allowPublicFeed || auth.isAuthenticated)
            IconButton(
              tooltip: t.t('socialFeedTitle'),
              onPressed: () {
                if (context.canPop()) {
                  context.pop();
                } else {
                  context.go(AppRoutes.publicFeed);
                }
              },
              icon: const Icon(Icons.dynamic_feed_rounded),
            ),
        ],
      ),
      body: blockedByAdmin
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.lock_outline_rounded,
                        size: 56, color: Color(0xFF1877F2)),
                    const SizedBox(height: 12),
                    Text(
                      t.t('authGateTitle'),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: () => SocialAuthGate.showAuthModal(context),
                      icon: const Icon(Icons.login_rounded),
                      label: Text(t.t('login')),
                    ),
                  ],
                ),
              ),
            )
          : const WebDownloaderView(),
    );
  }
}
