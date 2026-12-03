import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:path_provider/path_provider.dart';

class CompressedFeedImage {
  const CompressedFeedImage({
    required this.file,
    required this.originalBytes,
    required this.compressedBytes,
    this.thumbnailFile,
    this.thumbnailBytes,
    this.isVideo = false,
  });

  final File file;
  final int originalBytes;
  final int compressedBytes;
  final File? thumbnailFile;
  final int? thumbnailBytes;
  final bool isVideo;

  bool get wasReduced => !isVideo && compressedBytes < originalBytes;

  bool get hasThumbnail => thumbnailFile != null && (thumbnailBytes ?? 0) > 0;

  String get sizeComparisonText {
    final orig = FeedImageCompressor.formatBytes(originalBytes);
    final next = FeedImageCompressor.formatBytes(compressedBytes);
    final base = wasReduced ? '$orig -> $next' : next;
    if (hasThumbnail) {
      return '$base • Thumb ${FeedImageCompressor.formatBytes(thumbnailBytes!)}';
    }
    return base;
  }
}

/// Compresses Social Feed photos and auto-generates JPEG thumbnails for both
/// image and video uploads to minimize bandwidth and show crisp feed previews.
class FeedImageCompressor {
  FeedImageCompressor._();

  static const MethodChannel _mediaToolsChannel =
      MethodChannel('knea_yerng/media_tools');

  static bool isImageFile(String path) {
    final lower = path.trim().toLowerCase();
    return lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png') ||
        lower.endsWith('.webp') ||
        lower.endsWith('.heic');
  }

  static bool isVideoFile(String path) {
    final lower = path.trim().toLowerCase();
    return lower.endsWith('.mp4') ||
        lower.endsWith('.mov') ||
        lower.endsWith('.m4v') ||
        lower.endsWith('.webm') ||
        lower.endsWith('.mkv') ||
        lower.endsWith('.3gp');
  }

  static String formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).round()} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  static Future<CompressedFeedImage> compress(
    File source, {
    int maxDimension = 1440,
    int quality = 82,
    bool generateThumb = false,
    Future<Uint8List> Function(Uint8List bytes)? compressorOverride,
    Future<Uint8List> Function(Uint8List bytes)? thumbnailCompressorOverride,
    Future<File?> Function(File videoFile, File outputFile)?
        videoThumbnailOverride,
    Future<Directory> Function()? tempDirProvider,
  }) async {
    final isVideo = isVideoFile(source.path);
    final originalSize = await source.length();

    if (isVideo) {
      File? thumbFile;
      int? thumbBytes;
      if (generateThumb) {
        thumbFile = await generateThumbnail(
          source,
          tempDirProvider: tempDirProvider,
          videoThumbnailOverride: videoThumbnailOverride,
        );
        if (thumbFile != null && await thumbFile.exists()) {
          thumbBytes = await thumbFile.length();
        }
      }
      return CompressedFeedImage(
        file: source,
        originalBytes: originalSize,
        compressedBytes: originalSize,
        thumbnailFile: thumbFile,
        thumbnailBytes: thumbBytes,
        isVideo: true,
      );
    }

    final rawBytes = await source.readAsBytes();
    final rawLength = rawBytes.length;

    File resultFile = source;
    int resultSize = rawLength;

    if (isImageFile(source.path) && rawLength > 140 * 1024) {
      Uint8List? compressedBytes;
      try {
        if (compressorOverride != null) {
          compressedBytes = await compressorOverride(rawBytes);
        } else {
          compressedBytes = await FlutterImageCompress.compressWithList(
            rawBytes,
            minWidth: maxDimension,
            minHeight: maxDimension,
            quality: quality,
            format: CompressFormat.jpeg,
          );
        }
      } on MissingPluginException {
        compressedBytes = null;
      } catch (e) {
        if (kDebugMode) {
          debugPrint('FeedImageCompressor fallback: $e');
        }
        compressedBytes = null;
      }

      if (compressedBytes != null &&
          compressedBytes.isNotEmpty &&
          compressedBytes.length < rawLength) {
        try {
          final dir = await (tempDirProvider ?? getTemporaryDirectory)();
          final outFile = File(
            '${dir.path}/feed_img_${DateTime.now().microsecondsSinceEpoch}.jpg',
          );
          await outFile.writeAsBytes(compressedBytes, flush: true);
          resultFile = outFile;
          resultSize = compressedBytes.length;
        } catch (_) {}
      }
    }

    File? thumbFile;
    int? thumbBytes;
    if (generateThumb && isImageFile(source.path)) {
      thumbFile = await generateThumbnail(
        resultFile,
        tempDirProvider: tempDirProvider,
        imageCompressorOverride: thumbnailCompressorOverride ?? compressorOverride,
      );
      if (thumbFile != null && await thumbFile.exists()) {
        thumbBytes = await thumbFile.length();
      }
    }

    return CompressedFeedImage(
      file: resultFile,
      originalBytes: rawLength,
      compressedBytes: resultSize,
      thumbnailFile: thumbFile,
      thumbnailBytes: thumbBytes,
    );
  }

  /// Convenience helper for preparing any picked photo or video along with an
  /// auto-generated thumbnail file before upload.
  static Future<CompressedFeedImage> prepareMediaForUpload(
    File source, {
    int maxDimension = 1440,
    int quality = 82,
    Future<Uint8List> Function(Uint8List bytes)? compressorOverride,
    Future<Uint8List> Function(Uint8List bytes)? thumbnailCompressorOverride,
    Future<File?> Function(File videoFile, File outputFile)?
        videoThumbnailOverride,
    Future<Directory> Function()? tempDirProvider,
  }) =>
      compress(
        source,
        maxDimension: maxDimension,
        quality: quality,
        generateThumb: true,
        compressorOverride: compressorOverride,
        thumbnailCompressorOverride: thumbnailCompressorOverride,
        videoThumbnailOverride: videoThumbnailOverride,
        tempDirProvider: tempDirProvider,
      );

  /// Auto-generates a compact JPEG thumbnail (`<= 480px`) from a local image or video.
  static Future<File?> generateThumbnail(
    File source, {
    int maxDimension = 480,
    int quality = 74,
    Future<Uint8List> Function(Uint8List bytes)? imageCompressorOverride,
    Future<File?> Function(File videoFile, File outputFile)?
        videoThumbnailOverride,
    Future<Directory> Function()? tempDirProvider,
  }) async {
    try {
      if (!await source.exists()) return null;
      final dir = await (tempDirProvider ?? getTemporaryDirectory)();
      final outFile = File(
        '${dir.path}/feed_thumb_${DateTime.now().microsecondsSinceEpoch}.jpg',
      );

      if (isVideoFile(source.path)) {
        if (videoThumbnailOverride != null) {
          return await videoThumbnailOverride(source, outFile);
        }
        final path = await _mediaToolsChannel.invokeMethod<String>(
          'generateVideoThumbnail',
          {
            'videoPath': source.path,
            'outputPath': outFile.path,
            'maxDimension': maxDimension,
          },
        );
        if (path != null && path.isNotEmpty) {
          final created = File(path);
          if (await created.exists() && await created.length() > 0) {
            return created;
          }
        }
        return null;
      }

      if (!isImageFile(source.path)) return null;
      final rawBytes = await source.readAsBytes();
      Uint8List? thumbBytes;
      if (imageCompressorOverride != null) {
        thumbBytes = await imageCompressorOverride(rawBytes);
      } else {
        thumbBytes = await FlutterImageCompress.compressWithList(
          rawBytes,
          minWidth: maxDimension,
          minHeight: maxDimension,
          quality: quality,
          format: CompressFormat.jpeg,
        );
      }
      if (thumbBytes.isEmpty) return null;
      await outFile.writeAsBytes(thumbBytes, flush: true);
      return outFile;
    } on MissingPluginException {
      return null;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('FeedImageCompressor thumbnail fallback: $e');
      }
      return null;
    }
  }
}
