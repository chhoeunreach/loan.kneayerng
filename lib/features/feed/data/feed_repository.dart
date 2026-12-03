import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../../core/network/api_response.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/utils/feed_image_compressor.dart';
import '../../../core/utils/parsers.dart';
import '../domain/models/feed_post_model.dart';

typedef FeedUploadProgressCallback = void Function(
    double progress, String stage);

class SocialAccessPolicy {
  const SocialAccessPolicy({
    this.publicFeedEnabled = true,
    this.publicPlaylistsEnabled = true,
    this.postingEnabled = true,
    this.installmentsEnabled = false,
  });

  final bool publicFeedEnabled;
  final bool publicPlaylistsEnabled;
  final bool postingEnabled;
  final bool installmentsEnabled;

  factory SocialAccessPolicy.fromJson(Map<String, dynamic> json) =>
      SocialAccessPolicy(
        publicFeedEnabled: json['public_feed_enabled'] == null
            ? true
            : parseBool(json['public_feed_enabled']),
        publicPlaylistsEnabled: json['public_playlists_enabled'] == null
            ? true
            : parseBool(json['public_playlists_enabled']),
        postingEnabled: json['customer_posting_enabled'] == null
            ? true
            : parseBool(json['customer_posting_enabled']),
        installmentsEnabled:
            parseBool(json['customer_installment_posting_enabled']),
      );

  Map<String, dynamic> toJson() => {
        'public_feed_enabled': publicFeedEnabled,
        'public_playlists_enabled': publicPlaylistsEnabled,
        'customer_posting_enabled': postingEnabled,
        'customer_installment_posting_enabled': installmentsEnabled,
      };
}

class FeedPageResult {
  const FeedPageResult({
    required this.items,
    required this.nextCursor,
    required this.hasMore,
    this.accessPolicy,
  });

  final List<FeedPostModel> items;
  final int? nextCursor;
  final bool hasMore;
  final SocialAccessPolicy? accessPolicy;
}

class FeedRepository {
  FeedRepository(this._client);

  final DioClient _client;
  static const _cacheBoxName = 'public_feed_cache';
  static const _cacheKey = 'latest_posts';
  static const _accessCacheKey = 'social_access_policy';

  String get serverBaseUrl => _client.baseUrl;

  String _socialUrl(String path) => _client.resolvePublicUrl('/api/social$path');

  Future<SocialAccessPolicy?> loadCachedAccessPolicy() async {
    try {
      final box = await Hive.openBox<dynamic>(_cacheBoxName);
      final raw = box.get(_accessCacheKey);
      if (raw is String && raw.isNotEmpty) {
        return SocialAccessPolicy.fromJson(parseMap(jsonDecode(raw)));
      }
    } catch (_) {}
    return null;
  }

  Future<void> saveCachedAccessPolicy(SocialAccessPolicy policy) async {
    try {
      final box = await Hive.openBox<dynamic>(_cacheBoxName);
      await box.put(_accessCacheKey, jsonEncode(policy.toJson()));
    } catch (_) {}
  }

  Future<SocialAccessPolicy> getAccessPolicy() async {
    Response<dynamic> res;
    try {
      res = await _client.get<dynamic>(_socialUrl('/health'));
    } catch (_) {
      res = await _client.get<dynamic>(_socialUrl('/public/config'));
    }
    final data = parseMap(parseMap(res.data)['data']);
    final policy = SocialAccessPolicy.fromJson(data);
    await saveCachedAccessPolicy(policy);
    return policy;
  }

  Future<({bool postingEnabled, bool installmentsEnabled})>
      getCustomerPostingSettings() async {
    final policy = await getAccessPolicy();
    return (
      postingEnabled: policy.postingEnabled,
      installmentsEnabled: policy.installmentsEnabled,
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
    SocialAccessPolicy? policy;
    if (meta['access'] is Map) {
      policy = SocialAccessPolicy.fromJson(parseMap(meta['access']));
      await saveCachedAccessPolicy(policy);
    }
    return FeedPageResult(
      items: items,
      nextCursor: meta['next_cursor'] == null
          ? null
          : parseInt(meta['next_cursor']),
      hasMore: parseBool(meta['has_more']),
      accessPolicy: policy,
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
    File? thumbnailFile,
    FeedUploadProgressCallback? onProgress,
  }) =>
      _createPostWithMedia(
        endpoint: '/posts',
        isCustomer: true,
        mediaFile: mediaFile,
        thumbnailFile: thumbnailFile,
        onProgress: onProgress,
        errorFallback: 'Failed to publish post',
        buildPayload: ({
          required bool asFormData,
          String? uploadedUrl,
          String? uploadedThumbnailUrl,
        }) {
          final isVideo =
              mediaFile != null && FeedImageCompressor.isVideoFile(mediaFile.path);
          final resolvedType = installmentAmounts != null
              ? 'installment'
              : (isVideo ? 'video' : postType);
          return {
            'title': title.trim(),
            if (content != null && content.trim().isNotEmpty)
              'content': content.trim(),
            'post_type': resolvedType,
            if (installmentAmounts != null) ...installmentAmounts,
            if (!asFormData && uploadedUrl != null) 'media_urls': [uploadedUrl],
            if (!asFormData && uploadedThumbnailUrl != null)
              'thumbnail_url': uploadedThumbnailUrl,
          };
        },
      );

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
    File? thumbnailFile,
    FeedUploadProgressCallback? onProgress,
  }) =>
      _createPostWithMedia(
        endpoint: '/feed',
        isCustomer: false,
        mediaFile: mediaFile,
        thumbnailFile: thumbnailFile,
        onProgress: onProgress,
        errorFallback: 'Failed to create post',
        buildPayload: ({
          required bool asFormData,
          String? uploadedUrl,
          String? uploadedThumbnailUrl,
        }) =>
            {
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
          'is_pinned': asFormData ? (isPinned ? 1 : 0) : isPinned,
          'send_push': asFormData ? (sendPush ? 1 : 0) : sendPush,
          if (!asFormData && uploadedUrl != null) 'media_urls': [uploadedUrl],
          if (!asFormData && uploadedThumbnailUrl != null)
            'thumbnail_url': uploadedThumbnailUrl,
        },
      );

  Future<FeedPostModel> _createPostWithMedia({
    required String endpoint,
    required bool isCustomer,
    required Map<String, dynamic> Function({
      required bool asFormData,
      String? uploadedUrl,
      String? uploadedThumbnailUrl,
    }) buildPayload,
    required String errorFallback,
    File? mediaFile,
    File? thumbnailFile,
    FeedUploadProgressCallback? onProgress,
  }) async {
    File? uploadFile = mediaFile;
    File? resolvedThumb = thumbnailFile;

    if (uploadFile != null) {
      onProgress?.call(0.08, 'compressing');
      if (FeedImageCompressor.isImageFile(uploadFile.path) ||
          resolvedThumb == null) {
        final prepared = await FeedImageCompressor.prepareMediaForUpload(
          uploadFile,
        );
        uploadFile = prepared.file;
        resolvedThumb ??= prepared.thumbnailFile;
      }
      onProgress?.call(0.18, 'uploading');
    } else {
      onProgress?.call(0.5, 'publishing');
    }

    final uploadedUrl = uploadFile == null
        ? null
        : await _tryPresignedUpload(
            uploadFile,
            isCustomer: isCustomer,
            onSendProgress: (sent, total) {
              if (total > 0) {
                final frac = (sent / total).clamp(0.0, 1.0);
                onProgress?.call(0.18 + frac * 0.62, 'uploading');
              }
            },
          );

    String? uploadedThumbnailUrl;
    if (uploadedUrl != null && resolvedThumb != null) {
      uploadedThumbnailUrl = await _tryPresignedUpload(
        resolvedThumb,
        isCustomer: isCustomer,
      );
    }

    final bool usesMultipart = uploadFile != null && uploadedUrl == null;
    final dynamic body;
    if (usesMultipart) {
      body = FormData.fromMap({
        ...buildPayload(asFormData: true),
        'file': await MultipartFile.fromFile(uploadFile.path),
        if (resolvedThumb != null && await resolvedThumb.exists())
          'thumbnail': await MultipartFile.fromFile(resolvedThumb.path),
      });
    } else {
      onProgress?.call(uploadFile == null ? 0.65 : 0.88, 'publishing');
      body = buildPayload(
        asFormData: false,
        uploadedUrl: uploadedUrl,
        uploadedThumbnailUrl: uploadedThumbnailUrl,
      );
    }

    final res = await _client.post<dynamic>(
      _socialUrl(endpoint),
      data: body,
      onSendProgress: usesMultipart
          ? (sent, total) {
              if (total > 0) {
                final frac = (sent / total).clamp(0.0, 1.0);
                final mapped = 0.18 + frac * 0.72;
                onProgress?.call(
                  mapped,
                  frac >= 0.99 ? 'publishing' : 'uploading',
                );
              }
            }
          : null,
    );
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? errorFallback : api.message;
    }
    onProgress?.call(1.0, 'publishing');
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

  Future<String?> _tryPresignedUpload(
    File file, {
    required bool isCustomer,
    ProgressCallback? onSendProgress,
  }) async {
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
        onSendProgress: onSendProgress,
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
