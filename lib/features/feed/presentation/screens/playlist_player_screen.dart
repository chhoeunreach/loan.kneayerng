import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../../core/lang/app_localizations.dart';
import '../../../../core/network/api_error_helper.dart';
import '../../../../core/utils/string_safety.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../core/widgets/auth_network_image.dart';
import '../../../../providers/auth_provider.dart';
import '../../../../providers/feed_provider.dart';
import '../../data/local_offline_video_server.dart';
import '../../domain/models/social_playlist_model.dart';
import 'web_downloader_screen.dart';

class PlaylistPlayerScreen extends StatefulWidget {
  const PlaylistPlayerScreen({
    super.key,
    required this.playlist,
    this.initialIndex = 0,
  });

  final SocialPlaylistModel playlist;
  final int initialIndex;

  @override
  State<PlaylistPlayerScreen> createState() => _PlaylistPlayerScreenState();
}

class _PlaylistPlayerScreenState extends State<PlaylistPlayerScreen> {
  late SocialPlaylistModel _playlist;
  int _activeIndex = 0;
  bool _loadingDetail = true;
  late final WebViewController _webController;
  final _localServer = LocalOfflineVideoServer();

  @override
  void dispose() {
    _localServer.close();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _playlist = widget.playlist;
    _activeIndex = widget.initialIndex;
    _webController = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black);

    WidgetsBinding.instance.addPostFrameCallback((_) => _loadFullPlaylist());
  }

  Future<void> _loadFullPlaylist() async {
    try {
      final fresh =
          await context.read<FeedProvider>().getPlaylistDetail(_playlist.id);
      if (!mounted) return;
      setState(() {
        _playlist = fresh;
        _loadingDetail = false;
        if (_activeIndex >= _playlist.items.length) _activeIndex = 0;
      });
      _loadCurrentVideoIntoWebView();
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingDetail = false);
      _loadCurrentVideoIntoWebView();
    }
  }

  SocialPlaylistItemModel? get _activeItem =>
      (_playlist.items.isNotEmpty &&
              _activeIndex >= 0 &&
              _activeIndex < _playlist.items.length)
          ? _playlist.items[_activeIndex]
          : null;

  void _selectIndex(int index) {
    if (index < 0 || index >= _playlist.items.length) return;
    setState(() => _activeIndex = index);
    _loadCurrentVideoIntoWebView();
  }

  Future<void> _loadCurrentVideoIntoWebView() async {
    final item = _activeItem;
    if (item == null || item.embedUrl.isEmpty) return;

    final localPath = item.localFilePath;
    final hasOfflineFile =
        localPath != null && localPath.isNotEmpty && File(localPath).existsSync();
    String playableUrl = item.embedUrl;
    if (hasOfflineFile) {
      playableUrl = (await _localServer.urlForFile(localPath)) ??
          Uri.file(localPath).toString();
    }
    if (!mounted) return;
    final escapedUrl = const HtmlEscape().convert(playableUrl);
    final isDirect = item.sourcePlatform == 'direct' || hasOfflineFile;
    final mediaBody = isDirect
        ? '<video controls autoplay playsinline src="$escapedUrl"></video>'
        : '<iframe src="$escapedUrl" allow="autoplay; encrypted-media; picture-in-picture; fullscreen" allowfullscreen></iframe>';

    final html = '''
<!DOCTYPE html>
<html>
<head>
  <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0">
  <style>
    html, body { margin: 0; padding: 0; width: 100%; height: 100%; background: #000; overflow: hidden; }
    iframe, video { width: 100%; height: 100%; border: 0; display: block; object-fit: contain; }
  </style>
</head>
<body>$mediaBody</body>
</html>
''';

    _webController.loadHtmlString(
      html,
      baseUrl: hasOfflineFile
          ? 'http://127.0.0.1/'
          : (item.isFacebook
              ? 'https://www.facebook.com'
              : 'https://www.youtube.com'),
    );
  }

  Future<void> _openLocalFileOnDevice(SocialPlaylistItemModel item) async {
    final path = item.localFilePath;
    if (path == null || path.isEmpty || !File(path).existsSync()) return;
    await OpenFilex.open(path);
  }

  Future<void> _saveItemToGallery(SocialPlaylistItemModel item) async {
    final t = AppLocalizations.of(context);
    final ok = await context
        .read<FeedProvider>()
        .savePlaylistItemToGallery(_playlist.id, item.id);
    if (!mounted) return;
    if (ok) {
      final updatedItems = _playlist.items
          .map((e) => e.id == item.id ? e.copyWith(savedToGallery: true) : e)
          .toList();
      setState(() => _playlist = _playlist.copyWith(items: updatedItems));
      AppSnackBar.showSuccess(context, t.t('savedToGallerySuccess'));
    } else {
      AppSnackBar.showError(context, t.t('galleryPermissionDenied'));
    }
  }

  Future<void> _openExternal() async {
    final item = _activeItem;
    if (item == null || item.sourceUrl.isEmpty) return;
    final uri = Uri.tryParse(item.sourceUrl);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  bool _canManage(BuildContext context) {
    if (_playlist.ownerType == 'local') return true;
    final auth = context.read<AuthProvider>();
    final session = auth.session;
    if (session == null) return false;
    if (session.isStaff &&
        (session.isOwnerOrAdmin ||
            auth.hasPermission('loan.feed.delete') ||
            auth.hasPermission('loan.feed.publish'))) {
      return true;
    }
    return _playlist.ownerType == auth.actorType &&
        _playlist.ownerId == session.user.id;
  }

  Future<void> _openAddLinkSheet() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => WebDownloaderScreen(targetPlaylistId: _playlist.id),
      ),
    );
    if (!mounted) return;
    await _loadFullPlaylist();
  }

  Future<void> _removeItem(SocialPlaylistItemModel item) async {
    try {
      await context
          .read<FeedProvider>()
          .removeVideoFromPlaylist(_playlist.id, item.id);
      if (!mounted) return;
      final remaining =
          _playlist.items.where((it) => it.id != item.id).toList();
      setState(() {
        _playlist = _playlist.copyWith(
          items: remaining,
          itemsCount: remaining.length,
        );
        if (_activeIndex >= remaining.length) {
          _activeIndex = remaining.isEmpty ? 0 : remaining.length - 1;
        }
      });
      _loadCurrentVideoIntoWebView();
    } catch (e) {
      if (mounted) AppSnackBar.showError(context, extractApiMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final active = _activeItem;
    final canManage = _canManage(context);

    return Scaffold(
      backgroundColor: const Color(0xFFF6F7FB),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: Text(
          _playlist.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          if (canManage)
            IconButton(
              onPressed: _openAddLinkSheet,
              icon: const Icon(Icons.playlist_add_rounded),
              tooltip: t.t('addVideoLink'),
            ),
        ],
      ),
      body: Column(
        children: [
          if (active != null)
            AspectRatio(
              aspectRatio: 16 / 9,
              child: Container(
                color: Colors.black,
                child: WebViewWidget(controller: _webController),
              ),
            )
          else
            AspectRatio(
              aspectRatio: 16 / 9,
              child: Container(
                color: const Color(0xFF101828),
                alignment: Alignment.center,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.ondemand_video_rounded,
                        color: Colors.white54, size: 48),
                    const SizedBox(height: 8),
                    Text(
                      t.t('noVideosInPlaylist'),
                      style: const TextStyle(color: Colors.white70),
                    ),
                  ],
                ),
              ),
            ),
          if (active != null)
            Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _PlatformTag(platform: active.sourcePlatform),
                      const SizedBox(width: 8),
                      Text(
                        '${_activeIndex + 1} / ${_playlist.items.length}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF667085),
                        ),
                      ),
                      const Spacer(),
                      if (active.hasLocalFile) ...[
                        if (!active.savedToGallery)
                          TextButton.icon(
                            onPressed: () => _saveItemToGallery(active),
                            icon: const Icon(Icons.photo_library_outlined,
                                size: 16),
                            label: Text(
                              t.t('saveToGallery'),
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        TextButton.icon(
                          onPressed: () => _openLocalFileOnDevice(active),
                          icon: const Icon(Icons.folder_open_rounded, size: 16),
                          label: Text(
                            t.t('openDeviceFile'),
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ] else
                        TextButton.icon(
                          onPressed: _openExternal,
                          icon: const Icon(Icons.open_in_new_rounded, size: 16),
                          label: Text(
                            t.t('openOriginalVideo'),
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                    ],
                  ),
                  Text(
                    active.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _activeIndex > 0
                              ? () => _selectIndex(_activeIndex - 1)
                              : null,
                          icon: const Icon(Icons.skip_previous_rounded),
                          label: Text(t.t('previousVideo')),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _activeIndex + 1 < _playlist.items.length
                              ? () => _selectIndex(_activeIndex + 1)
                              : null,
                          icon: const Icon(Icons.skip_next_rounded),
                          label: Text(t.t('nextVideo')),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
            child: Row(
              children: [
                Text(
                  '${t.t('upNext')} (${_playlist.items.length})',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14.5,
                  ),
                ),
                const Spacer(),
                if (_loadingDetail)
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
          ),
          Expanded(
            child: _playlist.items.isEmpty
                ? Center(child: Text(t.t('noVideosInPlaylist')))
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                    itemCount: _playlist.items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 6),
                    itemBuilder: (_, idx) {
                      final item = _playlist.items[idx];
                      final isPlaying = idx == _activeIndex;
                      final thumb = item.effectiveThumbnailUrl;
                      return Material(
                        color: isPlaying
                            ? const Color(0xFFE7F3FF)
                            : Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        child: ListTile(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          onTap: () => _selectIndex(idx),
                          leading: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Container(
                              width: 76,
                              height: 48,
                              color: const Color(0xFF101828),
                              child: thumb.isNotEmpty
                                  ? AuthNetworkImage(
                                      url: thumb,
                                      fit: BoxFit.cover,
                                      memCacheWidth: 220,
                                      showSpinner: false,
                                      fallback: const Icon(
                                        Icons.play_circle_outline_rounded,
                                        color: Colors.white70,
                                      ),
                                    )
                                  : Icon(
                                      item.isFacebook
                                          ? Icons.facebook_rounded
                                          : Icons.ondemand_video_rounded,
                                      color: Colors.white70,
                                    ),
                            ),
                          ),
                          title: Text(
                            item.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight:
                                  isPlaying ? FontWeight.w800 : FontWeight.w600,
                              color: isPlaying
                                  ? const Color(0xFF1877F2)
                                  : const Color(0xFF101828),
                            ),
                          ),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Row(
                              children: [
                                _PlatformTag(platform: item.sourcePlatform),
                                if (item.hasLocalFile) ...[
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      () {
                                        final base = item.savedToGallery
                                            ? t.t('savedInGalleryBadge')
                                            : t.t('offlineSavedBadge');
                                        return item.formattedFileSize.isNotEmpty
                                            ? '$base (${item.formattedFileSize})'
                                            : base;
                                      }(),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFF067647),
                                      ),
                                    ),
                                  ),
                                ] else ...[
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      t.t('requiresInternetBadge'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xFF667085),
                                      ),
                                    ),
                                  ),
                                ],
                                if (isPlaying) ...[
                                  const SizedBox(width: 8),
                                  Text(
                                    t.t('nowPlaying'),
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF1877F2),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          trailing: canManage
                              ? IconButton(
                                  onPressed: () => _removeItem(item),
                                  icon: const Icon(Icons.delete_outline,
                                      color: Colors.red, size: 20),
                                )
                              : Icon(
                                  isPlaying
                                      ? Icons.equalizer_rounded
                                      : Icons.play_arrow_rounded,
                                  color: isPlaying
                                      ? const Color(0xFF1877F2)
                                      : const Color(0xFF667085),
                                ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _PlatformTag extends StatelessWidget {
  const _PlatformTag({required this.platform});

  final String platform;

  @override
  Widget build(BuildContext context) {
    final isYt = platform == 'youtube';
    final isFb = platform == 'facebook';
    final bg = isYt
        ? const Color(0xFFFEE4E2)
        : isFb
            ? const Color(0xFFE7F3FF)
            : const Color(0xFFF2F4F7);
    final fg = isYt
        ? const Color(0xFFD92D20)
        : isFb
            ? const Color(0xFF1877F2)
            : const Color(0xFF344054);
    final label = isYt
        ? 'YouTube'
        : isFb
            ? 'Facebook'
            : 'Video';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        safeDisplayText(label, 'Video'),
        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: fg),
      ),
    );
  }
}
