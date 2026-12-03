import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/lang/app_localizations.dart';
import '../../../../core/network/api_error_helper.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../core/widgets/auth_network_image.dart';
import '../../../../providers/auth_provider.dart';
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

  Future<void> _openCreateOrAddSheet({bool createNewOnly = false}) async {
    final t = AppLocalizations.of(context);
    final feed = context.read<FeedProvider>();
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final urlCtrl = TextEditingController();
    final videoTitleCtrl = TextEditingController();

    final availablePlaylists = feed.playlists;
    int? selectedPlaylistId =
        (!createNewOnly && availablePlaylists.isNotEmpty)
            ? availablePlaylists.first.id
            : null;
    bool createNew = createNewOnly || availablePlaylists.isEmpty;
    ResolvedVideoPreview? preview;
    bool resolving = false;
    bool saving = false;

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
                  createNew ? t.t('createPlaylist') : t.t('addVideoLink'),
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: urlCtrl,
                  onChanged: (v) {
                    setModalState(
                        () => preview = ResolvedVideoPreview.tryParseUrl(v));
                  },
                  decoration: InputDecoration(
                    labelText: 'YouTube / Facebook Link',
                    hintText: t.t('pasteYoutubeOrFacebook'),
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      tooltip: t.t('fetchLinkPreview'),
                      onPressed: resolving
                          ? null
                          : () async {
                              final raw = urlCtrl.text.trim();
                              if (raw.isEmpty) return;
                              setModalState(() => resolving = true);
                              try {
                                final resolved = await feed.resolveVideoLink(raw);
                                if (ctx.mounted) {
                                  setModalState(() {
                                    preview = resolved;
                                    if (videoTitleCtrl.text.trim().isEmpty) {
                                      videoTitleCtrl.text = resolved.title;
                                    }
                                    if (createNew &&
                                        titleCtrl.text.trim().isEmpty) {
                                      titleCtrl.text = resolved.title;
                                    }
                                  });
                                }
                              } catch (e) {
                                if (mounted) {
                                  AppSnackBar.showError(
                                      context, extractApiMessage(e));
                                }
                              } finally {
                                if (ctx.mounted) {
                                  setModalState(() => resolving = false);
                                }
                              }
                            },
                      icon: resolving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.auto_fix_high_rounded),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: videoTitleCtrl,
                  decoration: InputDecoration(
                    labelText: t.t('videoTitleOptional'),
                    border: const OutlineInputBorder(),
                  ),
                ),
                if (preview != null) ...[
                  const SizedBox(height: 10),
                  _PlaylistPreviewTile(preview: preview!),
                ],
                if (!createNewOnly && availablePlaylists.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      t.t('orCreateNewPlaylist'),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    value: createNew,
                    onChanged: (v) => setModalState(() => createNew = v),
                  ),
                ],
                if (!createNew && availablePlaylists.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  DropdownButtonFormField<int>(
                    initialValue: selectedPlaylistId,
                    decoration: InputDecoration(
                      labelText: t.t('selectPlaylist'),
                      border: const OutlineInputBorder(),
                    ),
                    items: availablePlaylists
                        .map(
                          (pl) => DropdownMenuItem<int>(
                            value: pl.id,
                            child: Text(
                              pl.title,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (v) =>
                        setModalState(() => selectedPlaylistId = v),
                  ),
                ],
                if (createNew) ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: titleCtrl,
                    decoration: InputDecoration(
                      labelText: t.t('playlistTitle'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: descCtrl,
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText: t.t('playlistDescription'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: saving
                      ? null
                      : () async {
                          final rawUrl = urlCtrl.text.trim();
                          if (createNew && titleCtrl.text.trim().isEmpty) {
                            AppSnackBar.showError(
                                context, t.t('titleRequired'));
                            return;
                          }
                          if (!createNew && rawUrl.isEmpty) {
                            AppSnackBar.showError(
                                context, t.t('unsupportedVideoLink'));
                            return;
                          }
                          setModalState(() => saving = true);
                          try {
                            if (createNew) {
                              final created = await feed.createPlaylist(
                                title: titleCtrl.text,
                                description: descCtrl.text,
                                sourceUrl: rawUrl.isEmpty ? null : rawUrl,
                                videoTitle: videoTitleCtrl.text.trim().isEmpty
                                    ? null
                                    : videoTitleCtrl.text.trim(),
                                ownerName: t.t('myDevice'),
                              );
                              if (ctx.mounted) Navigator.pop(ctx);
                              if (mounted) {
                                AppSnackBar.showSuccess(
                                  context,
                                  created.isPending
                                      ? t.t('playlistSubmittedPending')
                                      : t.t('playlistCreated'),
                                );
                              }
                            } else if (selectedPlaylistId != null) {
                              await feed.addVideoToPlaylist(
                                selectedPlaylistId!,
                                sourceUrl: rawUrl,
                                title: videoTitleCtrl.text.trim().isEmpty
                                    ? null
                                    : videoTitleCtrl.text.trim(),
                              );
                              if (ctx.mounted) Navigator.pop(ctx);
                              if (mounted) {
                                AppSnackBar.showSuccess(
                                    context, t.t('videoAddedToPlaylist'));
                              }
                            }
                          } catch (e) {
                            if (mounted) {
                              AppSnackBar.showError(
                                  context, extractApiMessage(e));
                            }
                          } finally {
                            if (ctx.mounted) {
                              setModalState(() => saving = false);
                            }
                          }
                        },
                  child: Text(
                    saving
                        ? t.t('loading')
                        : (createNew
                            ? t.t('createPlaylist')
                            : t.t('addVideoLink')),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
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
    final auth = context.watch<AuthProvider>();
    final feed = context.watch<FeedProvider>();
    final session = auth.session;

    return RefreshIndicator(
      onRefresh: () => feed.loadPlaylists(),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: const Color(0xFFECFDF3),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFABEFC6)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.smartphone_rounded,
                          size: 16, color: Color(0xFF067647)),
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
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF1877F2),
                        ),
                        onPressed: () =>
                            _openCreateOrAddSheet(createNewOnly: false),
                        icon: const Icon(Icons.link_rounded, size: 18),
                        label: Text(
                          t.t('addVideoLink'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: () =>
                          _openCreateOrAddSheet(createNewOnly: true),
                      icon: const Icon(Icons.playlist_add_rounded, size: 18),
                      label: Text(t.t('createPlaylist')),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (feed.playlistsLoading && feed.playlists.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (feed.playlistsError != null && feed.playlists.isEmpty)
            ErrorStateWidget(
              message: feed.playlistsError!,
              onRetry: () => feed.loadPlaylists(),
            )
          else if (feed.playlists.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32),
              child: EmptyStateWidget(message: t.t('noPlaylistsYet')),
            )
          else
            ...feed.playlists.map((pl) {
              final cover = pl.effectiveCoverUrl;
              final canDelete = pl.ownerType == 'local' ||
                  (session != null &&
                      ((session.isStaff && session.isOwnerOrAdmin) ||
                          (pl.ownerType == auth.actorType &&
                              pl.ownerId == session.user.id)));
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
                      if (pl.isPending)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 6),
                          color: const Color(0xFFFFF8E1),
                          child: Text(
                            t.t('postPendingApproval'),
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF92400E),
                            ),
                          ),
                        ),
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
                            if (canDelete)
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
            }),
        ],
      ),
    );
  }
}

class _PlaylistPreviewTile extends StatelessWidget {
  const _PlaylistPreviewTile({required this.preview});

  final ResolvedVideoPreview preview;

  @override
  Widget build(BuildContext context) {
    final isYt = preview.sourcePlatform == 'youtube';
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFD0D5DD)),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Container(
              width: 64,
              height: 44,
              color: const Color(0xFF101828),
              child: preview.thumbnailUrl.isNotEmpty
                  ? AuthNetworkImage(
                      url: preview.thumbnailUrl,
                      fit: BoxFit.cover,
                      memCacheWidth: 180,
                      showSpinner: false,
                      fallback: const Icon(Icons.play_circle_fill_rounded,
                          color: Colors.white),
                    )
                  : Icon(
                      isYt
                          ? Icons.play_circle_fill_rounded
                          : Icons.facebook_rounded,
                      color: Colors.white,
                    ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isYt ? 'YouTube' : 'Facebook',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: isYt
                        ? const Color(0xFFD92D20)
                        : const Color(0xFF1877F2),
                  ),
                ),
                Text(
                  preview.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
