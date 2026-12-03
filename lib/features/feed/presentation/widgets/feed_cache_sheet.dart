import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/lang/app_localizations.dart';
import '../../../../core/utils/feed_image_compressor.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../providers/feed_provider.dart';
import '../../data/feed_media_cache_service.dart';

/// Telegram-style Storage Usage & Selective Clear Cache bottom sheet for Social Feed.
Future<void> showFeedCacheManagerSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => const _FeedCacheManagerSheet(),
  );
}

class _FeedCacheManagerSheet extends StatefulWidget {
  const _FeedCacheManagerSheet();

  @override
  State<_FeedCacheManagerSheet> createState() => _FeedCacheManagerSheetState();
}

class _FeedCacheManagerSheetState extends State<_FeedCacheManagerSheet> {
  FeedCacheStats? _stats;
  bool _loading = true;
  bool _clearing = false;
  bool _clearPhotos = true;
  bool _clearVideos = true;
  bool _clearThumbnails = true;
  bool _clearFeedData = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    setState(() => _loading = true);
    final stats = await context.read<FeedProvider>().mediaCache.getCacheStats();
    if (!mounted) return;
    setState(() {
      _stats = stats;
      _loading = false;
    });
  }

  int get _selectedBytes {
    final s = _stats;
    if (s == null) return 0;
    var sum = 0;
    if (_clearPhotos) sum += s.photosBytes;
    if (_clearVideos) sum += s.videosBytes;
    if (_clearThumbnails) sum += s.thumbnailsBytes;
    if (_clearFeedData) sum += s.feedDataBytes;
    return sum;
  }

  Future<void> _clearSelected() async {
    if (_selectedBytes <= 0) {
      final freed = await context.read<FeedProvider>().mediaCache.clearCache(
            clearPhotos: _clearPhotos,
            clearVideos: _clearVideos,
            clearThumbnails: _clearThumbnails,
            clearFeedData: _clearFeedData,
          );
      if (!mounted) return;
      final t = AppLocalizations.of(context);
      AppSnackBar.showSuccess(
        context,
        freed > 0
            ? '${t.t('cacheClearedMessage')} ${FeedImageCompressor.formatBytes(freed)}'
            : t.t('nothingToClear'),
      );
      await _reload();
      return;
    }

    setState(() => _clearing = true);
    try {
      final freed = await context.read<FeedProvider>().mediaCache.clearCache(
            clearPhotos: _clearPhotos,
            clearVideos: _clearVideos,
            clearThumbnails: _clearThumbnails,
            clearFeedData: _clearFeedData,
          );
      if (!mounted) return;
      final t = AppLocalizations.of(context);
      AppSnackBar.showSuccess(
        context,
        '${t.t('cacheClearedMessage')} ${FeedImageCompressor.formatBytes(freed)}',
      );
      await _reload();
    } finally {
      if (mounted) setState(() => _clearing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final cache = context.read<FeedProvider>().mediaCache;
    final stats = _stats ?? const FeedCacheStats();
    final total = stats.totalBytes;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        18,
        12,
        18,
        MediaQuery.viewPaddingOf(context).bottom + 18,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFFD0D5DD),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: const BoxDecoration(
                    color: Color(0xFFE7F3FF),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.storage_rounded,
                      color: Color(0xFF1877F2)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t.t('storageUsageTitle'),
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        _loading
                            ? t.t('loading')
                            : FeedImageCompressor.formatBytes(total),
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF1877F2),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: _loading ? null : _reload,
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ],
            ),
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                height: 10,
                child: total <= 0
                    ? Container(color: const Color(0xFFF0F2F5))
                    : Row(
                        children: [
                          if (stats.photosBytes > 0)
                            Expanded(
                              flex: stats.photosBytes,
                              child: Container(color: const Color(0xFF1877F2)),
                            ),
                          if (stats.videosBytes > 0)
                            Expanded(
                              flex: stats.videosBytes,
                              child: Container(color: const Color(0xFF8B5CF6)),
                            ),
                          if (stats.thumbnailsBytes > 0)
                            Expanded(
                              flex: stats.thumbnailsBytes,
                              child: Container(color: const Color(0xFF10B981)),
                            ),
                          if (stats.feedDataBytes > 0)
                            Expanded(
                              flex: stats.feedDataBytes,
                              child: Container(color: const Color(0xFFF59E0B)),
                            ),
                        ],
                      ),
              ),
            ),
            const SizedBox(height: 12),
            _CacheCategoryTile(
              color: const Color(0xFF1877F2),
              label: t.t('cachedPhotos'),
              bytes: stats.photosBytes,
              checked: _clearPhotos,
              onChanged: (v) => setState(() => _clearPhotos = v ?? true),
            ),
            _CacheCategoryTile(
              color: const Color(0xFF8B5CF6),
              label: t.t('cachedVideos'),
              bytes: stats.videosBytes,
              checked: _clearVideos,
              onChanged: (v) => setState(() => _clearVideos = v ?? true),
            ),
            _CacheCategoryTile(
              color: const Color(0xFF10B981),
              label: t.t('cachedThumbnails'),
              bytes: stats.thumbnailsBytes,
              checked: _clearThumbnails,
              onChanged: (v) => setState(() => _clearThumbnails = v ?? true),
            ),
            _CacheCategoryTile(
              color: const Color(0xFFF59E0B),
              label: t.t('cachedFeedData'),
              bytes: stats.feedDataBytes,
              checked: _clearFeedData,
              onChanged: (v) => setState(() => _clearFeedData = v ?? false),
            ),
            const Divider(height: 22),
            Text(
              t.t('autoCacheSectionTitle'),
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: Color(0xFF65676B),
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(t.t('autoCachePhotos')),
              value: cache.autoCachePhotos,
              onChanged: (v) async {
                await cache.setAutoCachePhotos(v);
                if (mounted) setState(() {});
              },
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(t.t('autoCacheVideos')),
              value: cache.autoCacheVideos,
              onChanged: (v) async {
                await cache.setAutoCacheVideos(v);
                if (mounted) setState(() {});
              },
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFEF4444),
                padding: const EdgeInsets.symmetric(vertical: 13),
              ),
              onPressed: (_clearing || _loading) ? null : _clearSelected,
              icon: _clearing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.cleaning_services_rounded),
              label: Text(
                '${t.t('clearFeedCache')} (${FeedImageCompressor.formatBytes(_selectedBytes)})',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CacheCategoryTile extends StatelessWidget {
  const _CacheCategoryTile({
    required this.color,
    required this.label,
    required this.bytes,
    required this.checked,
    required this.onChanged,
  });

  final Color color;
  final String label;
  final int bytes;
  final bool checked;
  final ValueChanged<bool?> onChanged;

  @override
  Widget build(BuildContext context) {
    return CheckboxListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      controlAffinity: ListTileControlAffinity.leading,
      value: checked,
      onChanged: onChanged,
      title: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
            ),
          ),
          Text(
            FeedImageCompressor.formatBytes(bytes),
            style: const TextStyle(
              color: Color(0xFF65676B),
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}
