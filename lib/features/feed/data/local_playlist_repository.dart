import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:path_provider/path_provider.dart';

import '../../../../core/utils/parsers.dart';
import '../domain/models/social_playlist_model.dart';

/// Stores YouTube, Facebook, and direct-download video playlists strictly on
/// the local device (Hive + local app storage + device Gallery). Nothing is
/// uploaded to or saved on the Laravel server, and no login is required.
class LocalPlaylistRepository {
  LocalPlaylistRepository({
    Dio? externalHttp,
    Future<Directory> Function()? downloadDirProvider,
    Future<bool> Function(String filePath, String title)? gallerySaver,
  })  : _http = externalHttp ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(minutes: 10),
                followRedirects: true,
                maxRedirects: 5,
                headers: {
                  'Accept': '*/*',
                  'User-Agent':
                      'Mozilla/5.0 (Linux; Android 14; Mobile) AppleWebKit/537.36 Chrome/124.0 Safari/537.36',
                },
              ),
            ),
        _downloadDirProvider = downloadDirProvider ?? _defaultDownloadDir,
        _gallerySaver = gallerySaver ?? _defaultSaveToGallery;

  static const _galleryChannel = MethodChannel('knea_yerng/gallery_saver');

  static Future<bool> _defaultSaveToGallery(
    String filePath,
    String title,
  ) async {
    try {
      final ok = await _galleryChannel.invokeMethod<bool>(
        'saveVideoToGallery',
        {'path': filePath, 'title': title},
      );
      return ok == true;
    } catch (_) {
      return false;
    }
  }

  static Future<Directory> _defaultDownloadDir() async {
    if (Platform.isAndroid) {
      final dl = await getDownloadsDirectory();
      if (dl != null) return dl;
    }
    return getApplicationDocumentsDirectory();
  }

  static const _boxName = 'local_video_playlists';
  static const _storageKey = 'playlists_v1';

  final Dio _http;
  final Future<Directory> Function() _downloadDirProvider;
  final Future<bool> Function(String filePath, String title) _gallerySaver;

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

  static bool _hasVideoHeaders(Headers headers, Uri finalUri) {
    final ct = (headers.value('content-type') ?? '').toLowerCase();
    if (ct.startsWith('video/')) return true;
    final cd = (headers.value('content-disposition') ?? '').toLowerCase();
    if (RegExp(r'\.(mp4|m4v|mov|webm)\b').hasMatch(cd)) return true;
    final lowerPath = finalUri.path.toLowerCase();
    return lowerPath.endsWith('.mp4') ||
        lowerPath.endsWith('.m4v') ||
        lowerPath.endsWith('.mov') ||
        lowerPath.endsWith('.webm');
  }

  static bool _hasVideoMagicBytes(List<int> bytes) {
    if (bytes.length >= 8) {
      // ISO Base Media File Format (MP4 / M4V / MOV): bytes[4..7] == 'ftyp'
      if (bytes[4] == 0x66 &&
          bytes[5] == 0x74 &&
          bytes[6] == 0x79 &&
          bytes[7] == 0x70) {
        return true;
      }
    }
    if (bytes.length >= 4) {
      // WebM / Matroska EBML header: 1A 45 DF A3
      if (bytes[0] == 0x1A &&
          bytes[1] == 0x45 &&
          bytes[2] == 0xDF &&
          bytes[3] == 0xA3) {
        return true;
      }
    }
    return false;
  }

  static String _filenameFromProbe(Headers headers, Uri finalUri) {
    final cd = headers.value('content-disposition') ?? '';
    final m = RegExp(r'filename="?([^";]+)"?', caseSensitive: false).firstMatch(cd);
    final raw = m?.group(1)?.trim() ?? '';
    if (raw.isNotEmpty) return raw;
    if (finalUri.pathSegments.isNotEmpty &&
        finalUri.pathSegments.last.trim().isNotEmpty) {
      return finalUri.pathSegments.last.trim();
    }
    return 'Downloaded Video.mp4';
  }

  /// Resolves YouTube / Facebook / direct video link metadata directly on-device.
  Future<ResolvedVideoPreview> resolveVideoLink(
    String rawUrl, {
    String? customTitle,
  }) async {
    final trimmed = rawUrl.trim();
    var parsed = ResolvedVideoPreview.tryParseUrl(trimmed);

    if (parsed == null) {
      final uri = Uri.tryParse(trimmed);
      if (uri != null &&
          (uri.scheme.toLowerCase() == 'http' ||
              uri.scheme.toLowerCase() == 'https') &&
          uri.host.isNotEmpty) {
        // 1) Try HTTP HEAD first (headers or redirected URL extension)
        try {
          final head = await _http.head<dynamic>(
            trimmed,
            options: Options(followRedirects: true, maxRedirects: 5),
          );
          if (_hasVideoHeaders(head.headers, head.realUri)) {
            parsed = ResolvedVideoPreview(
              sourcePlatform: 'direct',
              sourceUrl: trimmed,
              embedUrl: trimmed,
              title: _filenameFromProbe(head.headers, head.realUri),
            );
          }
        } catch (_) {}

        // 2) Fallback for CDNs/APIs that block HEAD (405/403) or return octet-stream:
        //    inspect headers + first 16 magic bytes via Range GET.
        if (parsed == null) {
          try {
            final probe = await _http.get<List<int>>(
              trimmed,
              options: Options(
                responseType: ResponseType.bytes,
                followRedirects: true,
                maxRedirects: 5,
                headers: const {'Range': 'bytes=0-15'},
              ),
            );
            final code = probe.statusCode ?? 0;
            final data = probe.data ?? const <int>[];
            if (code >= 200 &&
                code < 300 &&
                (_hasVideoHeaders(probe.headers, probe.realUri) ||
                    _hasVideoMagicBytes(data))) {
              parsed = ResolvedVideoPreview(
                sourcePlatform: 'direct',
                sourceUrl: trimmed,
                embedUrl: trimmed,
                title: _filenameFromProbe(probe.headers, probe.realUri),
              );
            }
          } catch (_) {}
        }
      }
    }

    if (parsed == null) {
      throw const FormatException(
          'Only YouTube, Facebook, or direct MP4/video links are supported.');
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

  Future<({String? path, int? sizeBytes})> _downloadDirectVideoIfNeeded(
    ResolvedVideoPreview resolved,
    int itemId, {
    void Function(int received, int total)? onProgress,
  }) async {
    if (resolved.sourcePlatform != 'direct') {
      return (path: null, sizeBytes: null);
    }
    final baseDir = await _downloadDirProvider();
    final videosDir = Directory('${baseDir.path}/local_videos');
    if (!videosDir.existsSync()) {
      videosDir.createSync(recursive: true);
    }
    final uri = Uri.tryParse(resolved.sourceUrl);
    final rawName =
        (uri != null && uri.pathSegments.isNotEmpty) ? uri.pathSegments.last : '';
    final extMatch = RegExp(r'\.(mp4|m4v|mov|webm)$', caseSensitive: false)
        .firstMatch(rawName);
    final ext = extMatch != null ? '.${extMatch.group(1)!.toLowerCase()}' : '.mp4';
    final destPath = '${videosDir.path}/video_$itemId$ext';
    final partPath = '$destPath.part';
    try {
      await _http.download(
        resolved.sourceUrl,
        partPath,
        options: Options(followRedirects: true, maxRedirects: 5),
        onReceiveProgress: onProgress,
      );
      final partFile = File(partPath);
      if (!partFile.existsSync() || partFile.lengthSync() == 0) {
        throw const FileSystemException('Downloaded video file is empty.');
      }
      final finalFile = await partFile.rename(destPath);
      return (path: finalFile.path, sizeBytes: finalFile.lengthSync());
    } catch (e) {
      await _deleteLocalFile(partPath);
      rethrow;
    }
  }

  Future<void> _deleteLocalFile(String? path) async {
    if (path == null || path.trim().isEmpty) return;
    try {
      final f = File(path);
      if (f.existsSync()) await f.delete();
    } catch (_) {}
  }

  Future<List<SocialPlaylistModel>> createPlaylist({
    required String title,
    String? description,
    String? sourceUrl,
    String? videoTitle,
    String ownerName = 'My Device',
    void Function(int received, int total)? onProgress,
  }) async {
    final existing = List<SocialPlaylistModel>.of(await loadPlaylists());
    final nowId = DateTime.now().microsecondsSinceEpoch;
    final items = <SocialPlaylistItemModel>[];
    String coverUrl = '';

    if (sourceUrl != null && sourceUrl.trim().isNotEmpty) {
      final resolved =
          await resolveVideoLink(sourceUrl, customTitle: videoTitle);
      final itemId = nowId + 1;
      final dl = await _downloadDirectVideoIfNeeded(
        resolved,
        itemId,
        onProgress: onProgress,
      );
      final savedGallery = dl.path != null
          ? await _gallerySaver(dl.path!, resolved.title)
          : false;
      coverUrl = resolved.thumbnailUrl;
      items.add(
        SocialPlaylistItemModel(
          id: itemId,
          playlistId: nowId,
          sourcePlatform: resolved.sourcePlatform,
          sourceUrl: resolved.sourceUrl,
          embedUrl: resolved.embedUrl,
          externalVideoId: resolved.externalVideoId,
          title: resolved.title,
          thumbnailUrl: resolved.thumbnailUrl,
          localFilePath: dl.path,
          fileSizeBytes: dl.sizeBytes,
          savedToGallery: savedGallery,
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

  /// Resolves or downloads a pasted link directly into [targetPlaylistId], or
  /// creates [defaultPlaylistTitle] automatically if no playlists exist yet.
  Future<List<SocialPlaylistModel>> quickSaveLink({
    required String sourceUrl,
    String? videoTitle,
    int? targetPlaylistId,
    String? defaultPlaylistTitle,
    String ownerName = 'My Device',
    void Function(int received, int total)? onProgress,
  }) async {
    final existing = await loadPlaylists();
    final targetId = targetPlaylistId ??
        (existing.isNotEmpty ? existing.first.id : null);
    if (targetId != null) {
      return addVideoToPlaylist(
        targetId,
        sourceUrl: sourceUrl,
        title: videoTitle,
        onProgress: onProgress,
      );
    }
    return createPlaylist(
      title: (defaultPlaylistTitle ?? '').trim().isNotEmpty
          ? defaultPlaylistTitle!.trim()
          : 'Saved Videos',
      sourceUrl: sourceUrl,
      videoTitle: videoTitle,
      ownerName: ownerName,
      onProgress: onProgress,
    );
  }

  Future<List<SocialPlaylistModel>> addVideoToPlaylist(
    int playlistId, {
    required String sourceUrl,
    String? title,
    void Function(int received, int total)? onProgress,
  }) async {
    final existing = List<SocialPlaylistModel>.of(await loadPlaylists());
    final idx = existing.indexWhere((p) => p.id == playlistId);
    if (idx < 0) return existing;

    final resolved = await resolveVideoLink(sourceUrl, customTitle: title);
    final current = existing[idx];
    final itemId = DateTime.now().microsecondsSinceEpoch;
    final dl = await _downloadDirectVideoIfNeeded(
      resolved,
      itemId,
      onProgress: onProgress,
    );
    final savedGallery = dl.path != null
        ? await _gallerySaver(dl.path!, resolved.title)
        : false;
    final added = SocialPlaylistItemModel(
      id: itemId,
      playlistId: current.id,
      sourcePlatform: resolved.sourcePlatform,
      sourceUrl: resolved.sourceUrl,
      embedUrl: resolved.embedUrl,
      externalVideoId: resolved.externalVideoId,
      title: resolved.title,
      thumbnailUrl: resolved.thumbnailUrl,
      localFilePath: dl.path,
      fileSizeBytes: dl.sizeBytes,
      savedToGallery: savedGallery,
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

  /// Copies a local video picked from the user's phone into offline storage and adds it to a playlist.
  Future<List<SocialPlaylistModel>> importLocalVideoFile({
    required String sourcePath,
    String? title,
    int? targetPlaylistId,
    String? defaultPlaylistTitle,
    String ownerName = 'My Device',
  }) async {
    final src = File(sourcePath);
    if (!src.existsSync()) {
      throw const FileSystemException('Selected video file was not found.');
    }

    final existing = List<SocialPlaylistModel>.of(await loadPlaylists());
    final nowId = DateTime.now().microsecondsSinceEpoch;
    final baseDir = await _downloadDirProvider();
    final videosDir = Directory('${baseDir.path}/local_videos');
    if (!videosDir.existsSync()) {
      videosDir.createSync(recursive: true);
    }

    final rawName = src.uri.pathSegments.isNotEmpty
        ? src.uri.pathSegments.last
        : 'Offline Video.mp4';
    final extMatch =
        RegExp(r'\.(mp4|m4v|mov|webm)$', caseSensitive: false).firstMatch(rawName);
    final ext = extMatch != null ? '.${extMatch.group(1)!.toLowerCase()}' : '.mp4';
    final itemId = nowId + 1;
    final destPath = '${videosDir.path}/video_$itemId$ext';
    await src.copy(destPath);
    final copiedFile = File(destPath);
    final sizeBytes = copiedFile.existsSync() ? copiedFile.lengthSync() : null;
    final cleanTitle = (title ?? '').trim().isNotEmpty ? title!.trim() : rawName;

    final targetId =
        targetPlaylistId ?? (existing.isNotEmpty ? existing.first.id : null);
    if (targetId != null) {
      final idx = existing.indexWhere((p) => p.id == targetId);
      if (idx >= 0) {
        final current = existing[idx];
        final item = SocialPlaylistItemModel(
          id: itemId,
          playlistId: current.id,
          sourcePlatform: 'direct',
          sourceUrl: Uri.file(destPath).toString(),
          embedUrl: Uri.file(destPath).toString(),
          title: cleanTitle,
          localFilePath: destPath,
          fileSizeBytes: sizeBytes,
          savedToGallery: true,
          sortOrder: current.items.length + 1,
        );
        final nextItems = [...current.items, item];
        existing[idx] = current.copyWith(
          items: nextItems,
          itemsCount: nextItems.length,
        );
        await savePlaylists(existing);
        return existing;
      }
    }

    final created = SocialPlaylistModel(
      id: nowId,
      uuid: 'local-$nowId',
      title: (defaultPlaylistTitle ?? '').trim().isNotEmpty
          ? defaultPlaylistTitle!.trim()
          : 'Saved Videos',
      ownerType: 'local',
      ownerId: 0,
      ownerName: ownerName,
      status: 'published',
      itemsCount: 1,
      items: [
        SocialPlaylistItemModel(
          id: itemId,
          playlistId: nowId,
          sourcePlatform: 'direct',
          sourceUrl: Uri.file(destPath).toString(),
          embedUrl: Uri.file(destPath).toString(),
          title: cleanTitle,
          localFilePath: destPath,
          fileSizeBytes: sizeBytes,
          savedToGallery: true,
          sortOrder: 1,
        ),
      ],
    );
    final updated = [created, ...existing];
    await savePlaylists(updated);
    return updated;
  }

  /// Exports an already-downloaded video file into the phone's system Gallery.
  Future<({List<SocialPlaylistModel> playlists, bool saved})> saveItemToGallery(
    int playlistId,
    int itemId,
  ) async {
    final existing = List<SocialPlaylistModel>.of(await loadPlaylists());
    final pIdx = existing.indexWhere((p) => p.id == playlistId);
    if (pIdx < 0) return (playlists: existing, saved: false);
    final current = existing[pIdx];
    final iIdx = current.items.indexWhere((it) => it.id == itemId);
    if (iIdx < 0) return (playlists: existing, saved: false);

    final item = current.items[iIdx];
    final path = item.localFilePath;
    if (path == null || path.isEmpty || !File(path).existsSync()) {
      return (playlists: existing, saved: false);
    }

    final saved = await _gallerySaver(path, item.title);
    if (saved && !item.savedToGallery) {
      final updatedItems = List<SocialPlaylistItemModel>.of(current.items);
      updatedItems[iIdx] = item.copyWith(savedToGallery: true);
      existing[pIdx] = current.copyWith(items: updatedItems);
      await savePlaylists(existing);
    }
    return (playlists: existing, saved: saved);
  }

  Future<List<SocialPlaylistModel>> removeVideoFromPlaylist(
    int playlistId,
    int itemId,
  ) async {
    final existing = List<SocialPlaylistModel>.of(await loadPlaylists());
    final idx = existing.indexWhere((p) => p.id == playlistId);
    if (idx < 0) return existing;

    final current = existing[idx];
    for (final it in current.items) {
      if (it.id == itemId) {
        await _deleteLocalFile(it.localFilePath);
      }
    }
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
    for (final p in existing) {
      if (p.id == playlistId) {
        for (final it in p.items) {
          await _deleteLocalFile(it.localFilePath);
        }
      }
    }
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
