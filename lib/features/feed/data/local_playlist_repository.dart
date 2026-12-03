import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../../../core/utils/parsers.dart';
import '../domain/models/social_playlist_model.dart';

/// Stores YouTube & Facebook video playlists strictly on the local device (Hive).
/// Nothing is uploaded to or saved on the Laravel server.
class LocalPlaylistRepository {
  LocalPlaylistRepository({Dio? externalHttp})
      : _http = externalHttp ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 5),
                receiveTimeout: const Duration(seconds: 5),
              ),
            );

  static const _boxName = 'local_video_playlists';
  static const _storageKey = 'playlists_v1';

  final Dio _http;

  Future<List<SocialPlaylistModel>> loadPlaylists() async {
    try {
      final box = await Hive.openBox<dynamic>(_boxName);
      final raw = box.get(_storageKey);
      if (raw is String && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        return parseList(
          decoded,
          (e) => SocialPlaylistModel.fromJson(parseMap(e)),
        );
      }
    } catch (_) {}
    return const [];
  }

  Future<void> savePlaylists(List<SocialPlaylistModel> playlists) async {
    try {
      final box = await Hive.openBox<dynamic>(_boxName);
      final encoded = jsonEncode(playlists.map((e) => e.toJson()).toList());
      await box.put(_storageKey, encoded);
    } catch (_) {}
  }

  /// Resolves YouTube / Facebook link metadata directly on-device.
  Future<ResolvedVideoPreview> resolveVideoLink(
    String rawUrl, {
    String? customTitle,
  }) async {
    final parsed = ResolvedVideoPreview.tryParseUrl(rawUrl);
    if (parsed == null) {
      throw const FormatException(
          'Only YouTube or Facebook video/reel links are supported.');
    }

    var title = (customTitle ?? '').trim();
    var thumb = parsed.thumbnailUrl;

    if (parsed.sourcePlatform == 'youtube' && title.isEmpty) {
      try {
        final res = await _http.get<dynamic>(
          'https://www.youtube.com/oembed',
          queryParameters: {'url': parsed.sourceUrl, 'format': 'json'},
        );
        final map = parseMap(res.data);
        final ytTitle = parseString(map['title']).trim();
        final ytThumb = parseString(map['thumbnail_url']).trim();
        if (ytTitle.isNotEmpty) title = ytTitle;
        if (ytThumb.isNotEmpty) thumb = ytThumb;
      } catch (_) {
        // Offline / oEmbed unavailable -> keep fallback title & YouTube thumbnail.
      }
    }

    return ResolvedVideoPreview(
      sourcePlatform: parsed.sourcePlatform,
      sourceUrl: parsed.sourceUrl,
      embedUrl: parsed.embedUrl,
      externalVideoId: parsed.externalVideoId,
      title: title.isNotEmpty ? title : parsed.title,
      thumbnailUrl: thumb,
    );
  }

  Future<List<SocialPlaylistModel>> createPlaylist({
    required String title,
    String? description,
    String? sourceUrl,
    String? videoTitle,
    String ownerName = 'My Device',
  }) async {
    final existing = List<SocialPlaylistModel>.of(await loadPlaylists());
    final nowId = DateTime.now().microsecondsSinceEpoch;
    final items = <SocialPlaylistItemModel>[];
    String coverUrl = '';

    if (sourceUrl != null && sourceUrl.trim().isNotEmpty) {
      final resolved =
          await resolveVideoLink(sourceUrl, customTitle: videoTitle);
      coverUrl = resolved.thumbnailUrl;
      items.add(
        SocialPlaylistItemModel(
          id: nowId + 1,
          playlistId: nowId,
          sourcePlatform: resolved.sourcePlatform,
          sourceUrl: resolved.sourceUrl,
          embedUrl: resolved.embedUrl,
          externalVideoId: resolved.externalVideoId,
          title: resolved.title,
          thumbnailUrl: resolved.thumbnailUrl,
          sortOrder: 1,
        ),
      );
    }

    final created = SocialPlaylistModel(
      id: nowId,
      uuid: 'local-$nowId',
      title: title.trim(),
      description: (description ?? '').trim(),
      coverUrl: coverUrl,
      ownerType: 'local',
      ownerId: 0,
      ownerName: ownerName,
      status: 'published',
      itemsCount: items.length,
      viewsCount: 0,
      items: items,
    );

    final updated = [created, ...existing];
    await savePlaylists(updated);
    return updated;
  }

  Future<List<SocialPlaylistModel>> addVideoToPlaylist(
    int playlistId, {
    required String sourceUrl,
    String? title,
  }) async {
    final existing = List<SocialPlaylistModel>.of(await loadPlaylists());
    final idx = existing.indexWhere((p) => p.id == playlistId);
    if (idx < 0) return existing;

    final resolved = await resolveVideoLink(sourceUrl, customTitle: title);
    final current = existing[idx];
    final itemId = DateTime.now().microsecondsSinceEpoch;
    final added = SocialPlaylistItemModel(
      id: itemId,
      playlistId: current.id,
      sourcePlatform: resolved.sourcePlatform,
      sourceUrl: resolved.sourceUrl,
      embedUrl: resolved.embedUrl,
      externalVideoId: resolved.externalVideoId,
      title: resolved.title,
      thumbnailUrl: resolved.thumbnailUrl,
      sortOrder: current.items.length + 1,
    );

    final nextItems = [...current.items, added];
    existing[idx] = current.copyWith(
      items: nextItems,
      itemsCount: nextItems.length,
      coverUrl: current.coverUrl.isEmpty && resolved.thumbnailUrl.isNotEmpty
          ? resolved.thumbnailUrl
          : current.coverUrl,
    );
    await savePlaylists(existing);
    return existing;
  }

  Future<List<SocialPlaylistModel>> removeVideoFromPlaylist(
    int playlistId,
    int itemId,
  ) async {
    final existing = List<SocialPlaylistModel>.of(await loadPlaylists());
    final idx = existing.indexWhere((p) => p.id == playlistId);
    if (idx < 0) return existing;

    final current = existing[idx];
    final remaining = current.items.where((it) => it.id != itemId).toList();
    existing[idx] = current.copyWith(
      items: remaining,
      itemsCount: remaining.length,
    );
    await savePlaylists(existing);
    return existing;
  }

  Future<List<SocialPlaylistModel>> deletePlaylist(int playlistId) async {
    final existing = await loadPlaylists();
    final updated = existing.where((p) => p.id != playlistId).toList();
    await savePlaylists(updated);
    return updated;
  }

  Future<List<SocialPlaylistModel>> incrementViews(int playlistId) async {
    final existing = List<SocialPlaylistModel>.of(await loadPlaylists());
    final idx = existing.indexWhere((p) => p.id == playlistId);
    if (idx < 0) return existing;
    final current = existing[idx];
    existing[idx] = current.copyWith(viewsCount: current.viewsCount + 1);
    await savePlaylists(existing);
    return existing;
  }
}
