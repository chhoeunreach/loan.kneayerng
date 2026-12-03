import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/lang/app_localizations.dart';
import '../../../../core/network/api_error_helper.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../core/widgets/auth_network_image.dart';
import '../../../../providers/feed_provider.dart';
import '../../../../shared/widgets/state_widgets.dart';
import '../../domain/models/social_playlist_model.dart';
import '../screens/playlist_player_screen.dart';

class VideoPlaylistsView extends StatefulWidget {
  const VideoPlaylistsView({super.key});

  @override
  State<VideoPlaylistsView> createState() => _VideoPlaylistsViewState();
}

class _VideoPlaylistsViewState extends State<VideoPlaylistsView> {
  bool _offlineOnly = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final feed = context.read<FeedProvider>();
      if (feed.playlists.isEmpty && !feed.playlistsLoading) {
        feed.loadPlaylists();
      }
    });
  }

  Future<void> _deletePlaylist(SocialPlaylistModel playlist) async {
    final t = AppLocalizations.of(context);
    try {
      await context.read<FeedProvider>().deletePlaylist(playlist.id);
      if (mounted) AppSnackBar.showSuccess(context, t.t('playlistDeleted'));
    } catch (e) {
      if (mounted) AppSnackBar.showError(context, extractApiMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final feed = context.watch<FeedProvider>();
    final playlists = feed.playlists;

    return RefreshIndicator(
      onRefresh: () => feed.loadPlaylists(),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: const Color(0xFFECFDF3),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFABEFC6)),
            ),
            child: Row(
              children: [
                const Icon(Icons.smartphone_rounded,
                    size: 17, color: Color(0xFF067647)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    t.t('localOnlyPlaylistsNotice'),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF067647),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (feed.downloadProgress != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE4E7EC)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.downloading_rounded,
                          size: 16, color: Color(0xFF1877F2)),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          t.t('downloadingToDevice'),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF1877F2),
                          ),
                        ),
                      ),
                      if (feed.downloadProgress! >= 0)
                        Text(
                          '${(feed.downloadProgress! * 100).round()}%',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF1877F2),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: feed.downloadProgress! < 0
                          ? null
                          : feed.downloadProgress,
                      minHeight: 6,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          if (playlists.isNotEmpty) ...[
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: Text(t.t('filterAll')),
                  selected: !_offlineOnly,
                  onSelected: (_) => setState(() => _offlineOnly = false),
                ),
                ChoiceChip(
                  avatar: const Icon(Icons.offline_pin_outlined, size: 16),
                  label: Text(t.t('filterOfflineOnly')),
                  selected: _offlineOnly,
                  onSelected: (_) => setState(() => _offlineOnly = true),
                ),
              ],
            ),
            const SizedBox(height: 10),
          ],
          if (feed.playlistsLoading && playlists.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (feed.playlistsError != null && playlists.isEmpty)
            ErrorStateWidget(
              message: feed.playlistsError!,
              onRetry: () => feed.loadPlaylists(),
            )
          else if (playlists.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32),
              child: EmptyStateWidget(message: t.t('noPlaylistsYet')),
            )
          else ...() {
            final visiblePlaylists = _offlineOnly
                ? playlists
                    .where((pl) => pl.items.any((it) => it.hasLocalFile))
                    .toList()
                : playlists;
            if (visiblePlaylists.isEmpty) {
              return [
                Padding(
                  padding: const EdgeInsets.all(32),
                  child: EmptyStateWidget(
                    message: t.t('noOfflinePlaylistsYet'),
                  ),
                ),
              ];
            }
            return visiblePlaylists.map((pl) {
              final cover = pl.effectiveCoverUrl;
              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                clipBehavior: Clip.antiAlias,
                elevation: 0.6,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: pl.isPending
                      ? const BorderSide(color: Color(0xFFF59E0B), width: 1.2)
                      : const BorderSide(color: Color(0xFFE4E7EC)),
                ),
                child: InkWell(
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => PlaylistPlayerScreen(playlist: pl),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Stack(
                        alignment: Alignment.center,
                        children: [
                          AspectRatio(
                            aspectRatio: 16 / 9,
                            child: cover.isNotEmpty
                                ? AuthNetworkImage(
                                    url: cover,
                                    fit: BoxFit.cover,
                                    memCacheWidth: 720,
                                    fallback: Container(
                                      color: const Color(0xFF101828),
                                      child: const Icon(
                                        Icons.video_collection_rounded,
                                        color: Colors.white54,
                                        size: 48,
                                      ),
                                    ),
                                  )
                                : Container(
                                    color: const Color(0xFF101828),
                                    child: const Icon(
                                      Icons.video_collection_rounded,
                                      color: Colors.white54,
                                      size: 48,
                                    ),
                                  ),
                          ),
                          Container(
                            width: 56,
                            height: 56,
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
                          Positioned(
                            right: 10,
                            bottom: 10,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.78),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.playlist_play_rounded,
                                      color: Colors.white, size: 17),
                                  const SizedBox(width: 4),
                                  Text(
                                    '${pl.itemsCount} ${t.t('videosCountLabel')}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 10, 8, 12),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    pl.title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    '${pl.ownerName} • ${pl.viewsCount} ${t.t('viewsCountLabel')}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Color(0xFF667085),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              onPressed: () => _deletePlaylist(pl),
                              icon: const Icon(Icons.delete_outline,
                                  color: Colors.red),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList();
          }(),
        ],
      ),
    );
  }
}
