import 'dart:io';

import 'package:flutter/foundation.dart';

import '../features/feed/data/feed_repository.dart';
import '../features/feed/domain/models/feed_post_model.dart';

class FeedProvider extends ChangeNotifier {
  FeedProvider(this._repo);

  final FeedRepository _repo;

  bool loading = false;
  bool loadingMore = false;
  String? error;
  String selectedType = 'all';
  int? _nextCursor;
  bool hasMore = false;
  List<FeedPostModel> posts = const [];

  Future<void> initAndRefresh({int? locationId}) async {
    if (posts.isEmpty) {
      final cached = await _repo.loadCachedFeed();
      if (cached.isNotEmpty) {
        posts = cached;
        notifyListeners();
      }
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
    } catch (e) {
      error = e.toString();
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

  Future<void> createCustomerPost({
    required String title,
    String? content,
    File? mediaFile,
  }) async {
    final created = await _repo.createCustomerPost(
      title: title,
      content: content,
      mediaFile: mediaFile,
    );
    posts = [created, ...posts];
    notifyListeners();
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
}
