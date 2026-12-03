import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../../core/network/api_response.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/utils/parsers.dart';
import '../domain/models/feed_post_model.dart';

class FeedPageResult {
  const FeedPageResult({
    required this.items,
    required this.nextCursor,
    required this.hasMore,
  });

  final List<FeedPostModel> items;
  final int? nextCursor;
  final bool hasMore;
}

class FeedRepository {
  FeedRepository(this._client);

  final DioClient _client;
  static const _cacheBoxName = 'public_feed_cache';
  static const _cacheKey = 'latest_posts';

  String _socialUrl(String path) => _client.resolvePublicUrl('/api/social$path');

  Future<({bool postingEnabled, bool installmentsEnabled})>
      getCustomerPostingSettings() async {
    final res = await _client.get<dynamic>(_socialUrl('/health'));
    final data = parseMap(parseMap(res.data)['data']);
    return (
      postingEnabled: data['customer_posting_enabled'] == null ||
          parseBool(data['customer_posting_enabled']),
      installmentsEnabled: parseBool(data['customer_installment_posting_enabled']),
    );
  }

  Future<List<FeedPostModel>> loadCachedFeed() async {
    try {
      final box = await Hive.openBox<dynamic>(_cacheBoxName);
      final raw = box.get(_cacheKey);
      if (raw is String && raw.isNotEmpty) {
        final list = jsonDecode(raw);
        return parseList(
          list,
          (e) => FeedPostModel.fromJson(_normalizePostMap(parseMap(e))),
        );
      }
    } catch (_) {}
    return const [];
  }

  Future<void> _saveCachedFeed(List<FeedPostModel> items) async {
    try {
      final box = await Hive.openBox<dynamic>(_cacheBoxName);
      final encoded = jsonEncode(
        items.where((e) => e.isPublished).take(20).map((e) => e.toJson()).toList(),
      );
      await box.put(_cacheKey, encoded);
    } catch (_) {}
  }

  Future<FeedPageResult> getPublicFeed({
    int? locationId,
    String? postType,
    int? cursor,
    int limit = 15,
  }) async {
    final res = await _client.get<dynamic>(
      _socialUrl('/public/feed'),
      queryParameters: {
        if (locationId != null && locationId > 0) 'location_id': locationId,
        if (postType != null && postType.isNotEmpty && postType != 'all')
          'post_type': postType,
        if (cursor != null && cursor > 0) 'cursor': cursor,
        'limit': limit,
      },
    );
    final raw = parseMap(res.data);
    final api = ApiResponseModel.fromJson(raw);
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to load feed' : api.message;
    }

    final items = parseList(
      api.data,
      (e) => FeedPostModel.fromJson(_normalizePostMap(parseMap(e))),
    );
    if ((cursor == null || cursor == 0) &&
        (postType == null || postType == 'all') &&
        items.isNotEmpty) {
      await _saveCachedFeed(items);
    }

    final meta = parseMap(raw['meta']);
    return FeedPageResult(
      items: items,
      nextCursor: meta['next_cursor'] == null
          ? null
          : parseInt(meta['next_cursor']),
      hasMore: parseBool(meta['has_more']),
    );
  }

  Future<void> recordView(int postId) async {
    try {
      await _client.post<dynamic>(_socialUrl('/public/feed/$postId/view'));
    } catch (_) {}
  }

  Future<List<FeedCommentModel>> getComments(int postId,
      {int? parentId}) async {
    final res = await _client.get<dynamic>(
      _socialUrl('/public/feed/$postId/comments'),
      queryParameters: {
        if (parentId != null && parentId > 0) 'parent_id': parentId,
      },
    );
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to load comments' : api.message;
    }
    return parseList(
      api.data,
      (e) => FeedCommentModel.fromJson(parseMap(e)),
    );
  }

  Future<Map<String, dynamic>> toggleReaction(
      int postId, String reactionType) async {
    final res = await _client.post<dynamic>(
      _socialUrl('/posts/$postId/like'),
      data: {'reaction_type': reactionType},
    );
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to react' : api.message;
    }
    return parseMap(api.data);
  }

  Future<bool> toggleBookmark(int postId) async {
    final res = await _client.post<dynamic>(
      _socialUrl('/posts/$postId/bookmark'),
    );
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to bookmark' : api.message;
    }
    return parseBool(parseMap(api.data)['bookmarked']);
  }

  Future<FeedPostModel> sharePost(int postId, {String? caption}) async {
    final res = await _client.post<dynamic>(
      _socialUrl('/posts/$postId/share'),
      data: {
        if (caption != null && caption.trim().isNotEmpty)
          'caption': caption.trim(),
      },
    );
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to share post' : api.message;
    }
    return FeedPostModel.fromJson(_normalizePostMap(parseMap(api.data)));
  }

  Future<FeedCommentModel> addComment(
    int postId,
    String content, {
    int? parentCommentId,
  }) async {
    final res = await _client.post<dynamic>(
      _socialUrl('/posts/$postId/comments'),
      data: {
        'content': content.trim(),
        if (parentCommentId != null) 'parent_comment_id': parentCommentId,
      },
    );
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to post comment' : api.message;
    }
    return FeedCommentModel.fromJson(parseMap(api.data));
  }

  Future<bool> toggleFollow({
    required String targetType,
    required int targetId,
  }) async {
    final res = await _client.post<dynamic>(
      _socialUrl('/posts/follow'),
      data: {'target_type': targetType, 'target_id': targetId},
    );
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to follow' : api.message;
    }
    return parseBool(parseMap(api.data)['following']);
  }

  Future<void> reportTarget({
    required String targetType,
    required int targetId,
    required String reason,
    String? details,
  }) async {
    final res = await _client.post<dynamic>(
      _socialUrl('/posts/report'),
      data: {
        'target_type': targetType,
        'target_id': targetId,
        'reason': reason,
        if (details != null && details.trim().isNotEmpty)
          'details': details.trim(),
      },
    );
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to submit report' : api.message;
    }
  }

  Future<void> blockUser({
    String blockedType = 'customer',
    required int blockedId,
  }) async {
    final res = await _client.post<dynamic>(
      _socialUrl('/posts/block'),
      data: {'blocked_type': blockedType, 'blocked_id': blockedId},
    );
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to block user' : api.message;
    }
  }

  Future<FeedPostModel> createCustomerPost({
    required String title,
    String? content,
    String postType = 'photo',
    Map<String, String>? installmentAmounts,
    File? mediaFile,
  }) async {
    final uploadedUrl = mediaFile == null
        ? null
        : await _tryPresignedUpload(mediaFile, isCustomer: true);

    final dynamic body;
    if (mediaFile != null && uploadedUrl == null) {
      body = FormData.fromMap({
        'title': title.trim(),
        if (content != null && content.trim().isNotEmpty)
          'content': content.trim(),
        'post_type': installmentAmounts == null ? postType : 'installment',
        if (installmentAmounts != null) ...installmentAmounts,
        'file': await MultipartFile.fromFile(mediaFile.path),
      });
    } else {
      body = {
        'title': title.trim(),
        if (content != null && content.trim().isNotEmpty)
          'content': content.trim(),
        'post_type': installmentAmounts == null ? postType : 'installment',
        if (installmentAmounts != null) ...installmentAmounts,
        if (uploadedUrl != null) 'media_urls': [uploadedUrl],
      };
    }

    final res = await _client.post<dynamic>(
      _socialUrl('/posts'),
      data: body,
    );
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to publish post' : api.message;
    }
    return FeedPostModel.fromJson(_normalizePostMap(parseMap(api.data)));
  }

  Future<void> deleteCustomerPost(int postId) async {
    final res = await _client.delete<dynamic>(
      _socialUrl('/posts/$postId'),
    );
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to delete post' : api.message;
    }
  }

  // Staff endpoints
  Future<List<FeedPostModel>> getStaffPosts({int? locationId}) async {
    final res = await _client.get<dynamic>(
      _socialUrl('/feed'),
      queryParameters: {
        if (locationId != null && locationId > 0) 'location_id': locationId,
      },
    );
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to load staff feed' : api.message;
    }
    return parseList(
      api.data,
      (e) => FeedPostModel.fromJson(_normalizePostMap(parseMap(e))),
    );
  }

  Future<FeedPostModel> createStaffPost({
    required String title,
    String? content,
    String postType = 'product_promo',
    int? locationId,
    double? price,
    double? estimatedMonthlyPayment,
    Map<String, String>? installmentAmounts,
    String ctaType = 'chat',
    String? ctaPhone,
    bool isPinned = false,
    bool sendPush = false,
    File? mediaFile,
  }) async {
    final uploadedUrl = mediaFile == null
        ? null
        : await _tryPresignedUpload(mediaFile, isCustomer: false);

    final dynamic body;
    if (mediaFile != null && uploadedUrl == null) {
      body = FormData.fromMap({
        'title': title.trim(),
        if (content != null && content.trim().isNotEmpty)
          'content': content.trim(),
        'post_type': postType,
        if (locationId != null && locationId > 0) 'location_id': locationId,
        if (price != null) 'price': price,
        if (estimatedMonthlyPayment != null)
          'estimated_monthly_payment': estimatedMonthlyPayment,
        if (installmentAmounts != null) ...installmentAmounts,
        'cta_type': ctaType,
        if (ctaPhone != null && ctaPhone.trim().isNotEmpty)
          'cta_phone': ctaPhone.trim(),
        'is_pinned': isPinned ? 1 : 0,
        'send_push': sendPush ? 1 : 0,
        'file': await MultipartFile.fromFile(mediaFile.path),
      });
    } else {
      body = {
        'title': title.trim(),
        if (content != null && content.trim().isNotEmpty)
          'content': content.trim(),
        'post_type': postType,
        if (locationId != null && locationId > 0) 'location_id': locationId,
        if (price != null) 'price': price,
        if (estimatedMonthlyPayment != null)
          'estimated_monthly_payment': estimatedMonthlyPayment,
        if (installmentAmounts != null) ...installmentAmounts,
        'cta_type': ctaType,
        if (ctaPhone != null && ctaPhone.trim().isNotEmpty)
          'cta_phone': ctaPhone.trim(),
        'is_pinned': isPinned,
        'send_push': sendPush,
        if (uploadedUrl != null) 'media_urls': [uploadedUrl],
      };
    }

    final res = await _client.post<dynamic>(_socialUrl('/feed'), data: body);
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to create post' : api.message;
    }
    return FeedPostModel.fromJson(_normalizePostMap(parseMap(api.data)));
  }

  Future<void> deleteStaffPost(int postId) async {
    final res = await _client.delete<dynamic>(_socialUrl('/feed/$postId'));
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to delete post' : api.message;
    }
  }

  Future<FeedPostModel> approveStaffPost(int postId) async {
    final res = await _client.post<dynamic>(_socialUrl('/feed/$postId/approve'));
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to approve post' : api.message;
    }
    return FeedPostModel.fromJson(_normalizePostMap(parseMap(api.data)));
  }

  Future<FeedPostModel> rejectStaffPost(int postId) async {
    final res = await _client.post<dynamic>(_socialUrl('/feed/$postId/reject'));
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to reject post' : api.message;
    }
    return FeedPostModel.fromJson(_normalizePostMap(parseMap(api.data)));
  }

  Future<List<Map<String, dynamic>>> getReports() async {
    final res = await _client.get<dynamic>(_socialUrl('/feed/reports'));
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to load reports' : api.message;
    }
    return parseList(api.data, (e) => parseMap(e));
  }

  Future<void> resolveReport(int reportId, String action) async {
    final res = await _client.post<dynamic>(
      _socialUrl('/feed/reports/$reportId/resolve'),
      data: {'action': action},
    );
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to resolve report' : api.message;
    }
  }

  Future<String?> _tryPresignedUpload(File file,
      {required bool isCustomer}) async {
    try {
      final path = file.path;
      final ext = path.contains('.') ? path.split('.').last : 'jpg';
      final lower = ext.toLowerCase();
      final mime = lower == 'mp4'
          ? 'video/mp4'
          : lower == 'png'
              ? 'image/png'
              : 'image/jpeg';
      final prefix = isCustomer ? '/posts' : '/feed';
      final res = await _client.post<dynamic>(
        _socialUrl('$prefix/presign-upload'),
        data: {'extension': ext, 'mime_type': mime},
      );
      final api = ApiResponseModel.fromJson(parseMap(res.data));
      if (!api.success) return null;
      final data = parseMap(api.data);
      final uploadUrl = parseString(data['upload_url']);
      final publicUrl = parseString(data['public_url']);
      if (uploadUrl.isEmpty || !parseBool(data['direct_s3'])) return null;

      final bytes = await file.readAsBytes();
      await Dio().put<dynamic>(
        uploadUrl,
        data: Stream.fromIterable([bytes]),
        options: Options(headers: {
          'Content-Type': mime,
          'Content-Length': bytes.length,
        }),
      );
      return publicUrl.isNotEmpty ? publicUrl : parseString(data['storage_key']);
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic> _normalizePostMap(Map<String, dynamic> map) {
    final copy = Map<String, dynamic>.from(map);
    for (final key in ['thumbnail_url', 'author_avatar_url']) {
      final v = parseString(copy[key]);
      if (v.isNotEmpty) copy[key] = _client.resolvePublicUrl(v);
    }
    final urls = parseList(copy['media_urls'], (e) => parseString(e))
        .where((e) => e.isNotEmpty)
        .map(_client.resolvePublicUrl)
        .toList();
    if (urls.isNotEmpty) copy['media_urls'] = urls;

    final media =
        parseList(copy['media'], (e) => Map<String, dynamic>.from(parseMap(e)));
    if (media.isNotEmpty) {
      copy['media'] = media.map((m) {
        for (final k in [
          'storage_key',
          'url',
          'thumbnail_key',
          'thumbnail_url',
          'hls_manifest_key',
          'hls_manifest_url'
        ]) {
          final v = parseString(m[k]);
          if (v.isNotEmpty) m[k] = _client.resolvePublicUrl(v);
        }
        return m;
      }).toList();
    }

    final shared = parseMap(copy['shared_post']);
    if (shared.isNotEmpty) {
      copy['shared_post'] = _normalizePostMap(shared);
    }
    return copy;
  }
}
