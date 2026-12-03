import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../core/network/api_error_helper.dart';
import '../features/feed/data/feed_media_cache_service.dart';
import '../features/feed/data/feed_repository.dart';
import '../features/feed/data/local_playlist_repository.dart';
import '../features/feed/domain/models/feed_post_model.dart';
import '../features/feed/domain/models/social_playlist_model.dart';

class FeedProvider extends ChangeNotifier {
  FeedProvider(
    this._repo, {
    LocalPlaylistRepository? playlistRepo,
    FeedMediaCacheService? mediaCache,
  })  : _playlistRepo = playlistRepo ?? LocalPlaylistRepository(),
        _mediaCache = mediaCache ?? FeedMediaCacheService();

  FeedRepository _repo;
  final LocalPlaylistRepository _playlistRepo;
  final FeedMediaCacheService _mediaCache;
  String? _lastBaseUrl;

  FeedMediaCacheService get mediaCache => _mediaCache;

  String get currentServerUrl => _repo.serverBaseUrl;

  void updateRepository(FeedRepository repo, {String? baseUrl}) {
    _repo = repo;
    final nextUrl = (baseUrl ?? repo.serverBaseUrl).trim();
    if (_lastBaseUrl != null &&
        nextUrl.isNotEmpty &&
        _lastBaseUrl != nextUrl) {
      _lastBaseUrl = nextUrl;
      error = null;
      Future.microtask(initAndRefresh);
      return;
    }
    if (nextUrl.isNotEmpty) {
      _lastBaseUrl = nextUrl;
    }
  }

  bool loading = false;
  bool loadingMore = false;
  String? error;
  String selectedType = 'all';
  int? _nextCursor;
  bool hasMore = false;
  List<FeedPostModel> posts = const [];
  bool playlistsLoading = false;
  String? playlistsError;
  double? downloadProgress;
  double? uploadProgress;
  String? uploadStage;
  String? uploadingTitle;
  String? uploadingSizeSummary;
  File? uploadingPreviewFile;
  final Map<int, File> _localPostPreviewFiles = <int, File>{};
  List<SocialPlaylistModel> playlists = const [];

  File? localPreviewForPost(int postId) => _localPostPreviewFiles[postId];
  bool allowPublicFeed = true;
  bool allowPublicPlaylists = true;

  void _applyAccessPolicy(SocialAccessPolicy policy) {
    final changed = allowPublicFeed != policy.publicFeedEnabled ||
        allowPublicPlaylists != policy.publicPlaylistsEnabled;
    allowPublicFeed = policy.publicFeedEnabled;
    allowPublicPlaylists = policy.publicPlaylistsEnabled;
    if (changed) notifyListeners();
  }

  Future<void> refreshAccessPolicy() async {
    final cached = await _repo.loadCachedAccessPolicy();
    if (cached != null) {
      _applyAccessPolicy(cached);
    }
    try {
      final live = await _repo.getAccessPolicy();
      _applyAccessPolicy(live);
    } catch (_) {
      // Offline / unreachable: keep last cached Admin policy (defaults allow public).
    }
  }

  Future<void> initAndRefresh({int? locationId}) async {
    final cachedPolicy = await _repo.loadCachedAccessPolicy();
    if (cachedPolicy != null) {
      _applyAccessPolicy(cachedPolicy);
    }
    if (allowPublicFeed && posts.isEmpty) {
      final cached = await _repo.loadCachedFeed();
      if (cached.isNotEmpty) {
        posts = cached;
        notifyListeners();
      }
    }
    await refreshAccessPolicy();
    if (!allowPublicFeed && _lastAuthKey == null) {
      error = null;
      loading = false;
      notifyListeners();
      return;
    }
    await refresh(locationId: locationId);
  }

  Future<void> refresh({int? locationId, String? postType}) async {
    if (postType != null) selectedType = postType;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final page = await _repo.getPublicFeed(
        locationId: locationId,
        postType: selectedType,
      );
      posts = page.items;
      _nextCursor = page.nextCursor;
      hasMore = page.hasMore;
      if (page.accessPolicy != null) {
        _applyAccessPolicy(page.accessPolicy!);
      }
      unawaited(_mediaCache.warmUpFeedMedia(posts));
    } catch (e) {
      final msg = extractApiMessage(e);
      final lower = msg.toLowerCase();
      final isAuthGateError =
          lower.contains('public social feed is disabled') ||
              lower.contains('authentication required') ||
              lower.contains('unauthorized');
      if (isAuthGateError && allowPublicFeed && _lastAuthKey == null) {
        allowPublicFeed = false;
        await _repo.saveCachedAccessPolicy(
          SocialAccessPolicy(
            publicFeedEnabled: false,
            publicPlaylistsEnabled: allowPublicPlaylists,
          ),
        );
        error = null;
      } else {
        error = msg;
      }
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> loadMore({int? locationId}) async {
    if (loadingMore || !hasMore || _nextCursor == null) return;
    loadingMore = true;
    notifyListeners();
    try {
      final page = await _repo.getPublicFeed(
        locationId: locationId,
        postType: selectedType,
        cursor: _nextCursor,
      );
      posts = [...posts, ...page.items];
      _nextCursor = page.nextCursor;
      hasMore = page.hasMore;
      unawaited(_mediaCache.warmUpFeedMedia(page.items));
    } catch (_) {
      // Keep existing list on pagination failure.
    } finally {
      loadingMore = false;
      notifyListeners();
    }
  }

  Future<void> react(int postId, String reactionType) async {
    final index = posts.indexWhere((p) => p.id == postId);
    if (index < 0) return;
    final current = posts[index];

    final removing = current.myReaction == reactionType;
    final adding = current.myReaction == null;
    final nextLikes = removing
        ? (current.likesCount > 0 ? current.likesCount - 1 : 0)
        : (adding ? current.likesCount + 1 : current.likesCount);

    posts = List<FeedPostModel>.of(posts)
      ..[index] = current.copyWith(
        isLiked: !removing,
        myReaction: removing ? null : reactionType,
        clearReaction: removing,
        likesCount: nextLikes,
      );
    notifyListeners();

    try {
      final res = await _repo.toggleReaction(postId, reactionType);
      final latestIdx = posts.indexWhere((p) => p.id == postId);
      if (latestIdx >= 0) {
        final serverLiked = res['liked'] == true;
        final serverReaction = res['my_reaction']?.toString();
        final serverCount =
            int.tryParse('${res['likes_count'] ?? nextLikes}') ?? nextLikes;
        posts = List<FeedPostModel>.of(posts)
          ..[latestIdx] = posts[latestIdx].copyWith(
            isLiked: serverLiked,
            myReaction: serverReaction,
            clearReaction: !serverLiked,
            likesCount: serverCount,
          );
        notifyListeners();
      }
    } catch (_) {
      // Revert on failure.
      final latestIdx = posts.indexWhere((p) => p.id == postId);
      if (latestIdx >= 0) {
        posts = List<FeedPostModel>.of(posts)..[latestIdx] = current;
        notifyListeners();
      }
    }
  }

  Future<void> toggleBookmark(int postId) async {
    final index = posts.indexWhere((p) => p.id == postId);
    if (index < 0) return;
    final current = posts[index];
    posts = List<FeedPostModel>.of(posts)
      ..[index] = current.copyWith(isBookmarked: !current.isBookmarked);
    notifyListeners();
    try {
      final saved = await _repo.toggleBookmark(postId);
      final idx = posts.indexWhere((p) => p.id == postId);
      if (idx >= 0) {
        posts = List<FeedPostModel>.of(posts)
          ..[idx] = posts[idx].copyWith(isBookmarked: saved);
        notifyListeners();
      }
    } catch (_) {
      final idx = posts.indexWhere((p) => p.id == postId);
      if (idx >= 0) {
        posts = List<FeedPostModel>.of(posts)..[idx] = current;
        notifyListeners();
      }
    }
  }

  Future<FeedPostModel> createCustomerPost({
    required String title,
    String? content,
    String postType = 'photo',
    Map<String, String>? installmentAmounts,
    File? mediaFile,
    File? thumbnailFile,
    String? sizeSummary,
  }) async {
    uploadProgress = 0.05;
    uploadStage = mediaFile != null ? 'compressing' : 'publishing';
    uploadingTitle = title.trim();
    uploadingSizeSummary = sizeSummary;
    uploadingPreviewFile = thumbnailFile ??
        (mediaFile != null && !mediaFile.path.toLowerCase().endsWith('.mp4')
            ? mediaFile
            : null);
    notifyListeners();
    try {
      final created = await _repo.createCustomerPost(
        title: title,
        content: content,
        postType: postType,
        installmentAmounts: installmentAmounts,
        mediaFile: mediaFile,
        thumbnailFile: thumbnailFile,
        onProgress: (progress, stage) {
          uploadProgress = progress;
          uploadStage = stage;
          notifyListeners();
        },
      );
      final localPreview = thumbnailFile ??
          (mediaFile != null && !mediaFile.path.toLowerCase().endsWith('.mp4')
              ? mediaFile
              : null);
      if (localPreview != null) {
        _localPostPreviewFiles[created.id] = localPreview;
      }
      posts = [created, ...posts];
      return created;
    } finally {
      uploadProgress = null;
      uploadStage = null;
      uploadingTitle = null;
      uploadingSizeSummary = null;
      uploadingPreviewFile = null;
      notifyListeners();
    }
  }

  Future<void> deleteCustomerPost(int postId) async {
    await _repo.deleteCustomerPost(postId);
    posts = posts.where((p) => p.id != postId).toList();
    notifyListeners();
  }

  Future<void> sharePost(int postId, {String? caption}) async {
    final shared = await _repo.sharePost(postId, caption: caption);
    posts = posts.map((p) {
      if (p.id == postId) {
        return p.copyWith(sharesCount: p.sharesCount + 1);
      }
      return p;
    }).toList();
    posts = [shared, ...posts];
    notifyListeners();
  }

  Future<List<FeedCommentModel>> loadComments(int postId) =>
      _repo.getComments(postId);

  Future<FeedCommentModel> addComment(int postId, String content,
      {int? parentCommentId}) async {
    final comment = await _repo.addComment(postId, content,
        parentCommentId: parentCommentId);
    posts = posts
        .map((p) => p.id == postId
            ? p.copyWith(commentsCount: p.commentsCount + 1)
            : p)
        .toList();
    notifyListeners();
    return comment;
  }

  Future<void> blockAuthor(String authorType, int authorId) async {
    await _repo.blockUser(blockedType: authorType, blockedId: authorId);
    posts = posts
        .where(
            (p) => !(p.authorType == authorType && p.authorId == authorId))
        .toList();
    notifyListeners();
  }

  Future<void> reportPost(int postId, String reason, {String? details}) =>
      _repo.reportTarget(
        targetType: 'post',
        targetId: postId,
        reason: reason,
        details: details,
      );

  void recordView(int postId) => _repo.recordView(postId);

  String? _lastAuthKey;
  bool _hasSyncedAuth = false;

  /// Clears author-only pending posts on logout and refreshes personal visibility on login changes.
  void syncAuthSession({String? authKey}) {
    if (!_hasSyncedAuth) {
      _hasSyncedAuth = true;
      _lastAuthKey = authKey;
      return;
    }
    if (_lastAuthKey == authKey) return;
    _lastAuthKey = authKey;

    if (authKey == null) {
      final filtered = posts.where((p) => p.isPublished).toList();
      if (filtered.length != posts.length) {
        posts = filtered;
        notifyListeners();
      }
      return;
    }

    if (posts.isNotEmpty) {
      refresh();
    }
  }

  Future<void> loadPlaylists() async {
    playlistsLoading = true;
    playlistsError = null;
    notifyListeners();
    try {
      playlists = await _playlistRepo.loadPlaylists();
    } catch (e) {
      playlistsError = e.toString();
    } finally {
      playlistsLoading = false;
      notifyListeners();
    }
  }

  Future<SocialPlaylistModel> getPlaylistDetail(int playlistId) async {
    playlists = await _playlistRepo.incrementViews(playlistId);
    notifyListeners();
    return playlists.firstWhere(
      (p) => p.id == playlistId,
      orElse: () => SocialPlaylistModel(id: playlistId, title: ''),
    );
  }

  Future<ResolvedVideoPreview> resolveVideoLink(
    String sourceUrl, {
    String? title,
  }) =>
      _playlistRepo.resolveVideoLink(sourceUrl, customTitle: title);

  void _updateDownloadProgress(int received, int total) {
    if (total <= 0) {
      downloadProgress = -1;
    } else {
      downloadProgress = (received / total).clamp(0.0, 1.0);
    }
    notifyListeners();
  }

  void _clearDownloadProgress() {
    if (downloadProgress != null) {
      downloadProgress = null;
      notifyListeners();
    }
  }

  Future<SocialPlaylistModel> createPlaylist({
    required String title,
    String? description,
    String? sourceUrl,
    String? videoTitle,
    String ownerName = 'Local Device',
  }) async {
    try {
      playlists = await _playlistRepo.createPlaylist(
        title: title,
        description: description,
        sourceUrl: sourceUrl,
        videoTitle: videoTitle,
        ownerName: ownerName,
        onProgress: _updateDownloadProgress,
      );
      notifyListeners();
      return playlists.first;
    } finally {
      _clearDownloadProgress();
    }
  }

  Future<SocialPlaylistModel> quickSaveVideoLink(
    String sourceUrl, {
    String? videoTitle,
    int? targetPlaylistId,
    String? defaultPlaylistTitle,
    String ownerName = 'Local Device',
  }) async {
    try {
      playlists = await _playlistRepo.quickSaveLink(
        sourceUrl: sourceUrl,
        videoTitle: videoTitle,
        targetPlaylistId: targetPlaylistId,
        defaultPlaylistTitle: defaultPlaylistTitle,
        ownerName: ownerName,
        onProgress: _updateDownloadProgress,
      );
      notifyListeners();
      if (targetPlaylistId != null) {
        return playlists.firstWhere(
          (p) => p.id == targetPlaylistId,
          orElse: () => playlists.first,
        );
      }
      return playlists.first;
    } finally {
      _clearDownloadProgress();
    }
  }

  Future<SocialPlaylistItemModel> addVideoToPlaylist(
    int playlistId, {
    required String sourceUrl,
    String? title,
  }) async {
    try {
      playlists = await _playlistRepo.addVideoToPlaylist(
        playlistId,
        sourceUrl: sourceUrl,
        title: title,
        onProgress: _updateDownloadProgress,
      );
      notifyListeners();
      final updated = playlists.firstWhere((p) => p.id == playlistId);
      return updated.items.last;
    } finally {
      _clearDownloadProgress();
    }
  }

  Future<void> removeVideoFromPlaylist(int playlistId, int itemId) async {
    playlists =
        await _playlistRepo.removeVideoFromPlaylist(playlistId, itemId);
    notifyListeners();
  }

  Future<void> deletePlaylist(int playlistId) async {
    playlists = await _playlistRepo.deletePlaylist(playlistId);
    notifyListeners();
  }

  Future<bool> savePlaylistItemToGallery(int playlistId, int itemId) async {
    final res = await _playlistRepo.saveItemToGallery(playlistId, itemId);
    playlists = res.playlists;
    notifyListeners();
    return res.saved;
  }

  Future<SocialPlaylistModel> importLocalVideoFile(
    String sourcePath, {
    String? title,
    int? targetPlaylistId,
    String? defaultPlaylistTitle,
    String ownerName = 'Local Device',
  }) async {
    playlists = await _playlistRepo.importLocalVideoFile(
      sourcePath: sourcePath,
      title: title,
      targetPlaylistId: targetPlaylistId,
      defaultPlaylistTitle: defaultPlaylistTitle,
      ownerName: ownerName,
    );
    notifyListeners();
    if (targetPlaylistId != null) {
      return playlists.firstWhere(
        (p) => p.id == targetPlaylistId,
        orElse: () => playlists.first,
      );
    }
    return playlists.first;
  }
}
