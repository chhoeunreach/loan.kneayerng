import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/lang/app_localizations.dart';
import '../../../../core/utils/feed_image_compressor.dart';

String formatFeedUploadStage(AppLocalizations t, String? stage) {
  switch (stage) {
    case 'compressing':
      return t.t('compressingPhoto');
    case 'uploading':
      return t.t('uploadingPhoto');
    case 'publishing':
    default:
      return t.t('publishingPost');
  }
}

/// Picks an image or video from [source], compresses images, and automatically
/// generates a JPEG thumbnail ready for preview and upload.
Future<CompressedFeedImage?> pickAndCompressFeedImage({
  required ImagePicker picker,
  required ImageSource source,
  bool isVideo = false,
}) async {
  final picked = isVideo
      ? await picker.pickVideo(source: source)
      : await picker.pickImage(source: source);
  if (picked == null) return null;
  return FeedImageCompressor.prepareMediaForUpload(File(picked.path));
}

class FeedUploadProgressBanner extends StatelessWidget {
  const FeedUploadProgressBanner({
    super.key,
    required this.progress,
    this.stage,
    this.sizeSummary,
    this.compact = false,
  });

  final double progress;
  final String? stage;
  final String? sizeSummary;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final clamped = progress.clamp(0.0, 1.0);
    final percent = (clamped * 100).round();
    final stageLabel = formatFeedUploadStage(t, stage);
    final icon = stage == 'compressing'
        ? Icons.compress_rounded
        : stage == 'uploading'
            ? Icons.cloud_upload_outlined
            : Icons.check_circle_outline_rounded;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 12 : 14,
        vertical: compact ? 8 : 10,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFFE7F3FF),
        borderRadius: BorderRadius.circular(compact ? 0 : 12),
        border: compact
            ? const Border(bottom: BorderSide(color: Color(0xFFCCE4FF)))
            : Border.all(color: const Color(0xFFCCE4FF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(icon, size: 17, color: const Color(0xFF1877F2)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  stageLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF1C1E21),
                  ),
                ),
              ),
              if (sizeSummary != null && sizeSummary!.isNotEmpty) ...[
                Text(
                  sizeSummary!,
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xFF65676B),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Text(
                '$percent%',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF1877F2),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: clamped,
              minHeight: 5,
              backgroundColor: Colors.white,
              valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF1877F2)),
            ),
          ),
        ],
      ),
    );
  }
}

class FeedImagePreviewBox extends StatelessWidget {
  const FeedImagePreviewBox({
    super.key,
    required this.image,
    required this.onRemove,
    this.thumbnailFile,
    this.isVideo = false,
    this.sizeSummary,
    this.compressing = false,
  });

  final File? image;
  final File? thumbnailFile;
  final bool isVideo;
  final VoidCallback onRemove;
  final String? sizeSummary;
  final bool compressing;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    if (compressing) {
      return Container(
        height: 140,
        decoration: BoxDecoration(
          color: const Color(0xFFF0F2F5),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFE4E6EB)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2.4),
            ),
            const SizedBox(height: 8),
            Text(
              t.t('compressingPhoto'),
              style: const TextStyle(
                fontSize: 12.5,
                color: Color(0xFF65676B),
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );
    }

    if (image == null) return const SizedBox.shrink();

    final displayImage = isVideo ? thumbnailFile : image;

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: double.infinity,
            constraints: const BoxConstraints(maxHeight: 220),
            color: const Color(0xFF101828),
            child: displayImage != null && displayImage.existsSync()
                ? Image.file(
                    displayImage,
                    width: double.infinity,
                    fit: BoxFit.cover,
                  )
                : SizedBox(
                    height: 160,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.videocam_rounded,
                            size: 40, color: Colors.white70),
                        const SizedBox(height: 8),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Text(
                            image!.path.split('/').last,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
          if (isVideo)
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.58),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.play_arrow_rounded,
                size: 32,
                color: Colors.white,
              ),
            ),
          if (isVideo)
            Positioned(
              top: 8,
              left: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF1877F2).withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  'VIDEO',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          Positioned(
            top: 8,
            right: 8,
            child: Material(
              color: Colors.black.withValues(alpha: 0.65),
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onRemove,
                child: const Padding(
                  padding: EdgeInsets.all(6),
                  child: Icon(Icons.close, size: 18, color: Colors.white),
                ),
              ),
            ),
          ),
          if (sizeSummary != null && sizeSummary!.isNotEmpty)
            Positioned(
              left: 8,
              bottom: 8,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.68),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.auto_awesome,
                        size: 13, color: Color(0xFF4ADE80)),
                    const SizedBox(width: 5),
                    Text(
                      '${t.t('compressedReady')} • $sizeSummary',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
