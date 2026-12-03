import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:path_provider/path_provider.dart';

import '../domain/models/feed_post_model.dart';

class FeedCacheStats {
  const FeedCacheStats({
    this.photosBytes = 0,
    this.videosBytes = 0,
    this.thumbnailsBytes = 0,
    this.feedDataBytes = 0,
    this.cachedPhotoCount = 0,
    this.cachedVideoCount = 0,
    this.cachedThumbnailCount = 0,
  });

  final int photosBytes;
  final int videosBytes;
  final int thumbnailsBytes;
  final int feedDataBytes;
  final int cachedPhotoCount;
  final int cachedVideoCount;
  final int cachedThumbnailCount;

  int get totalBytes =>
      photosBytes + videosBytes + thumbnailsBytes + feedDataBytes;
}

/// Telegram-style Social Feed media cache manager:
/// - Automatically warms images, thumbnails, and video previews into disk cache
/// - Measures exact storage usage by category (Photos, Videos, Thumbnails, Data)
/// - Supports selective clearing and auto-cache toggles stored in Hive
class FeedMediaCacheService {
  FeedMediaCacheService({
    Future<Directory> Function()? tempDirProvider,
    Dio? httpClient,
    Future<void> Function(String url)? imageWarmupOverride,
    Future<void> Function()? imageCacheClearerOverride,
  })  : _tempDirProvider = tempDirProvider ?? getTemporaryDirectory,
        _http = httpClient ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 12),
                receiveTimeout: const Duration(seconds: 30),
                followRedirects: true,
              ),
            ),
        _imageWarmupOverride = imageWarmupOverride,
        _imageCacheClearerOverride = imageCacheClearerOverride;

  static const _prefsBoxName = 'feed_cache_prefs';
  static const _feedDataBoxName = 'public_feed_cache';
  static const _autoPhotosKey = 'auto_cache_photos';
  static const _autoVideosKey = 'auto_cache_videos';
  static const int maxAutoCacheVideoBytes = 25 * 1024 * 1024; // 25 MB cap

  final Future<Directory> Function() _tempDirProvider;
  final Dio _http;
  final Future<void> Function(String url)? _imageWarmupOverride;
  final Future<void> Function()? _imageCacheClearerOverride;

  bool autoCachePhotos = true;
  bool autoCacheVideos = true;
  bool _prefsLoaded = false;
  bool _warming = false;
  final Set<String> _warmedUrls = <String>{};

  Future<void> loadPreferences() async {
    if (_prefsLoaded) return;
    _prefsLoaded = true;
    try {
      final box = await Hive.openBox<dynamic>(_prefsBoxName);
      final rawPhotos = box.get(_autoPhotosKey);
      final rawVideos = box.get(_autoVideosKey);
      if (rawPhotos is bool) autoCachePhotos = rawPhotos;
      if (rawVideos is bool) autoCacheVideos = rawVideos;
    } catch (_) {}
  }

  Future<void> setAutoCachePhotos(bool value) async {
    autoCachePhotos = value;
    try {
      final box = await Hive.openBox<dynamic>(_prefsBoxName);
      await box.put(_autoPhotosKey, value);
    } catch (_) {}
  }

  Future<void> setAutoCacheVideos(bool value) async {
    autoCacheVideos = value;
    try {
      final box = await Hive.openBox<dynamic>(_prefsBoxName);
      await box.put(_autoVideosKey, value);
    } catch (_) {}
  }

  /// Deterministic FNV-1a 64-bit hex digest so cached file names match across restarts.
  static String deterministicKey(String url) {
    const int fnvPrime = 0x100000001b3;
    int hash = 0xcbf29ce484222325;
    for (final byte in utf8.encode(url.trim())) {
      hash ^= byte;
      hash = (hash * fnvPrime) & 0xFFFFFFFFFFFFFFFF;
    }
    return hash.toRadixString(16).padLeft(16, '0');
  }

  Future<Directory> _videosDir() async {
    final base = await _tempDirProvider();
    return Directory('${base.path}/feed_video_cache');
  }

  Future<Directory> _thumbsDir() async {
    final base = await _tempDirProvider();
    return Directory('${base.path}/feed_thumb_cache');
  }

  Future<File?> getCachedVideoFileIfPresent(String rawUrl) async {
    final clean = rawUrl.trim();
    if (clean.isEmpty) return null;
    try {
      final dir = await _videosDir();
      final file = File('${dir.path}/vid_${deterministicKey(clean)}.mp4');
      if (await file.exists() && await file.length() > 0) {
        return file;
      }
    } catch (_) {}
    return null;
  }

  /// Downloads and caches [rawUrl] locally in `feed_video_cache` (or returns cached file).
  Future<File?> getOrCacheVideoFile(
    String rawUrl, {
    bool force = false,
  }) async {
    final clean = rawUrl.trim();
    if (clean.isEmpty || !clean.startsWith('http')) return null;

    final existing = await getCachedVideoFileIfPresent(clean);
    if (existing != null) return existing;
    if (!force && !autoCacheVideos) return null;

    try {
      final dir = await _videosDir();
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      final target = File('${dir.path}/vid_${deterministicKey(clean)}.mp4');
      final tmp = File('${target.path}.part');

      // Respect size guard when auto-caching in background.
      if (!force) {
        try {
          final head = await _http.head<dynamic>(clean);
          final len =
              int.tryParse(head.headers.value('content-length') ?? '') ?? 0;
          if (len > maxAutoCacheVideoBytes) return null;
        } catch (_) {
          // Proceed when HEAD is unsupported; check written bytes after download.
        }
      }

      await _http.download(clean, tmp.path, deleteOnError: true);
      if (!await tmp.exists()) return null;
      final size = await tmp.length();
      if (size <= 0 || (!force && size > maxAutoCacheVideoBytes)) {
        await tmp.delete();
        return null;
      }
      if (await target.exists()) await target.delete();
      return await tmp.rename(target.path);
    } catch (_) {
      return null;
    }
  }

  /// Auto-caches visible Feed images, thumbnails, and recent videos cleanly in background.
  Future<void> warmUpFeedMedia(List<FeedPostModel> posts) async {
    await loadPreferences();
    if (_warming || posts.isEmpty) return;
    if (!autoCachePhotos && !autoCacheVideos) return;
    _warming = true;

    try {
      if (autoCachePhotos) {
        final photoUrls = <String>[];
        for (final post in posts.take(15)) {
          if (post.thumbnailUrl.trim().isNotEmpty) {
            photoUrls.add(post.thumbnailUrl.trim());
          }
          if (post.displayImageUrls.isNotEmpty) {
            photoUrls.add(post.displayImageUrls.first);
          }
        }

        final uniquePhotos = photoUrls
            .where((u) => u.startsWith('http') && !_warmedUrls.contains(u))
            .take(20)
            .toList();

        for (var i = 0; i < uniquePhotos.length; i += 2) {
          if (!autoCachePhotos) break;
          final batch = uniquePhotos.skip(i).take(2);
          await Future.wait(batch.map(_warmSingleImage));
        }
      }

      if (autoCacheVideos) {
        final videoUrls = <String>[];
        for (final post in posts) {
          for (final media in post.media) {
            if (media.isVideo && media.url.trim().startsWith('http')) {
              videoUrls.add(media.url.trim());
            }
          }
        }
        for (final url in videoUrls.toSet().take(3)) {
          if (!autoCacheVideos) break;
          if (_warmedUrls.contains('vid:$url')) continue;
          _warmedUrls.add('vid:$url');
          await getOrCacheVideoFile(url);
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('FeedMediaCacheService warmUp notice: $e');
      }
    } finally {
      _warming = false;
    }
  }

  Future<void> _warmSingleImage(String url) async {
    _warmedUrls.add(url);
    try {
      final override = _imageWarmupOverride;
      if (override != null) {
        await override(url);
      } else {
        final temp = await _tempDirProvider();
        final photoDir = Directory('${temp.path}/feed_photo_cache');
        if (!await photoDir.exists()) {
          await photoDir.create(recursive: true);
        }
        final target = File('${photoDir.path}/${deterministicKey(url)}.jpg');
        if (!await target.exists() || await target.length() == 0) {
          await _http.download(url, target.path, deleteOnError: true);
        }
      }
    } catch (_) {
      // Skip individual failures cleanly.
    }
  }

  Future<FeedCacheStats> getCacheStats() async {
    await loadPreferences();
    final temp = await _tempDirProvider();

    int photosBytes = 0;
    int cachedPhotoCount = 0;
    final libCacheDir = Directory('${temp.path}/libCachedImageData');
    final photoCacheDir = Directory('${temp.path}/feed_photo_cache');
    for (final dir in [libCacheDir, photoCacheDir]) {
      final (bytes, count) = await _measureDirectory(dir);
      photosBytes += bytes;
      cachedPhotoCount += count;
    }

    final (videosBytes, cachedVideoCount) =
        await _measureDirectory(await _videosDir());

    var (thumbnailsBytes, cachedThumbnailCount) =
        await _measureDirectory(await _thumbsDir());

    // Include generated temporary thumbnails/compressed files in temp root.
    try {
      await for (final entity in temp.list(followLinks: false)) {
        if (entity is File) {
          final name = entity.uri.pathSegments.last;
          if (name.startsWith('feed_thumb_') || name.startsWith('feed_img_')) {
            thumbnailsBytes += await entity.length();
            cachedThumbnailCount++;
          }
        }
      }
    } catch (_) {}

    int feedDataBytes = 0;
    try {
      if (Hive.isBoxOpen(_feedDataBoxName) ||
          await Hive.boxExists(_feedDataBoxName)) {
        final box = await Hive.openBox<dynamic>(_feedDataBoxName);
        for (final key in box.keys) {
          final v = box.get(key);
          if (v is String) {
            feedDataBytes += utf8.encode(v).length;
          }
        }
      }
    } catch (_) {}

    return FeedCacheStats(
      photosBytes: photosBytes,
      videosBytes: videosBytes,
      thumbnailsBytes: thumbnailsBytes,
      feedDataBytes: feedDataBytes,
      cachedPhotoCount: cachedPhotoCount,
      cachedVideoCount: cachedVideoCount,
      cachedThumbnailCount: cachedThumbnailCount,
    );
  }

  /// Deletes selected cache categories and returns the number of freed bytes.
  Future<int> clearCache({
    bool clearPhotos = true,
    bool clearVideos = true,
    bool clearThumbnails = true,
    bool clearFeedData = false,
  }) async {
    final before = await getCacheStats();
    final temp = await _tempDirProvider();
    var freed = 0;

    if (clearPhotos) {
      freed += before.photosBytes;
      _warmedUrls.removeWhere((u) => !u.startsWith('vid:'));
      try {
        final clearer = _imageCacheClearerOverride;
        if (clearer != null) {
          await clearer();
        } else {
          PaintingBinding.instance.imageCache.clear();
          PaintingBinding.instance.imageCache.clearLiveImages();
        }
      } catch (_) {}
      await _deleteDirectoryContents(Directory('${temp.path}/libCachedImageData'));
      await _deleteDirectoryContents(Directory('${temp.path}/feed_photo_cache'));
    }

    if (clearVideos) {
      freed += before.videosBytes;
      _warmedUrls.removeWhere((u) => u.startsWith('vid:'));
      await _deleteDirectoryContents(await _videosDir());
    }

    if (clearThumbnails) {
      freed += before.thumbnailsBytes;
      await _deleteDirectoryContents(await _thumbsDir());
      try {
        await for (final entity in temp.list(followLinks: false)) {
          if (entity is File) {
            final name = entity.uri.pathSegments.last;
            if (name.startsWith('feed_thumb_') || name.startsWith('feed_img_')) {
              await entity.delete();
            }
          }
        }
      } catch (_) {}
    }

    if (clearFeedData) {
      freed += before.feedDataBytes;
      try {
        final box = await Hive.openBox<dynamic>(_feedDataBoxName);
        await box.clear();
      } catch (_) {}
    }

    return freed;
  }

  static Future<(int, int)> _measureDirectory(Directory dir) async {
    if (!await dir.exists()) return (0, 0);
    int bytes = 0;
    int count = 0;
    try {
      await for (final entity in dir.list(recursive: true, followLinks: false)) {
        if (entity is File) {
          bytes += await entity.length();
          count++;
        }
      }
    } catch (_) {}
    return (bytes, count);
  }

  static Future<void> _deleteDirectoryContents(Directory dir) async {
    if (!await dir.exists()) return;
    try {
      await for (final entity in dir.list(followLinks: false)) {
        await entity.delete(recursive: true);
      }
    } catch (_) {}
  }
}
