import '../../../../core/utils/parsers.dart';

class FeedMediaModel {
  const FeedMediaModel({
    required this.id,
    required this.mediaType,
    required this.url,
    required this.thumbnailUrl,
    this.hlsManifestUrl = '',
    this.width,
    this.height,
    this.durationSeconds,
  });

  final int id;
  final String mediaType; // image | video
  final String url;
  final String thumbnailUrl;
  final String hlsManifestUrl;
  final int? width;
  final int? height;
  final int? durationSeconds;

  bool get isVideo => mediaType == 'video';

  factory FeedMediaModel.fromJson(Map<String, dynamic> json) => FeedMediaModel(
        id: parseInt(json['id']),
        mediaType: parseString(json['media_type']).isEmpty
            ? 'image'
            : parseString(json['media_type']),
        url: parseString(json['storage_key'] ?? json['url']),
        thumbnailUrl:
            parseString(json['thumbnail_key'] ?? json['thumbnail_url']),
        hlsManifestUrl: parseString(
            json['hls_manifest_key'] ?? json['hls_manifest_url']),
        width: json['width'] == null ? null : parseInt(json['width']),
        height: json['height'] == null ? null : parseInt(json['height']),
        durationSeconds: json['duration_seconds'] == null
            ? null
            : parseInt(json['duration_seconds']),
      );
}

class InstallmentPlanOption {
  const InstallmentPlanOption({
    required this.months,
    required this.monthlyPayment,
  });

  final int months;
  final double monthlyPayment;

  Map<String, dynamic> toJson() => {
        'months': months,
        'monthly_payment': monthlyPayment,
      };

  factory InstallmentPlanOption.fromJson(Map<String, dynamic> json) =>
      InstallmentPlanOption(
        months: parseInt(json['months']),
        monthlyPayment: parseDouble(json['monthly_payment']),
      );
}

class FeedCommentModel {
  const FeedCommentModel({
    required this.id,
    required this.postId,
    this.parentCommentId,
    required this.actorType,
    required this.actorId,
    required this.actorName,
    required this.actorAvatarUrl,
    required this.content,
    required this.likesCount,
    required this.repliesCount,
    required this.createdAt,
  });

  final int id;
  final int postId;
  final int? parentCommentId;
  final String actorType;
  final int actorId;
  final String actorName;
  final String actorAvatarUrl;
  final String content;
  final int likesCount;
  final int repliesCount;
  final String createdAt;

  factory FeedCommentModel.fromJson(Map<String, dynamic> json) =>
      FeedCommentModel(
        id: parseInt(json['id']),
        postId: parseInt(json['post_id']),
        parentCommentId: json['parent_comment_id'] == null
            ? null
            : parseInt(json['parent_comment_id']),
        actorType: parseString(json['actor_type']),
        actorId: parseInt(json['actor_id']),
        actorName: parseString(json['actor_name_snapshot']).isEmpty
            ? 'User'
            : parseString(json['actor_name_snapshot']),
        actorAvatarUrl: parseString(json['actor_avatar_snapshot']),
        content: parseString(json['content']),
        likesCount: parseInt(json['likes_count']),
        repliesCount: parseInt(json['replies_count']),
        createdAt: parseString(json['created_at']),
      );
}

class FeedPostModel {
  const FeedPostModel({
    required this.id,
    required this.uuid,
    this.businessId,
    this.locationId,
    this.locationName = '',
    required this.authorType,
    required this.authorId,
    required this.authorName,
    this.authorAvatarUrl = '',
    required this.postType,
    this.sharedPost,
    required this.title,
    required this.content,
    this.posProductId,
    this.price,
    this.downPayment,
    this.currency = 'USD',
    this.estimatedMonthlyPayment,
    this.installmentPlans = const [],
    this.ctaType = 'chat',
    this.ctaPhone = '',
    this.mediaUrls = const [],
    this.media = const [],
    this.thumbnailUrl = '',
    this.isPinned = false,
    this.status = 'published',
    this.likesCount = 0,
    this.commentsCount = 0,
    this.sharesCount = 0,
    this.viewsCount = 0,
    this.isLiked = false,
    this.myReaction,
    this.isBookmarked = false,
    this.publishedAt = '',
  });

  final int id;
  final String uuid;
  final int? businessId;
  final int? locationId;
  final String locationName;
  final String authorType; // shop | staff | customer
  final int authorId;
  final String authorName;
  final String authorAvatarUrl;
  final String postType;
  final FeedPostModel? sharedPost;
  final String title;
  final String content;
  final int? posProductId;
  final double? price;
  final double? downPayment;
  final String currency;
  final double? estimatedMonthlyPayment;
  final List<InstallmentPlanOption> installmentPlans;
  final String ctaType;
  final String ctaPhone;
  final List<String> mediaUrls;
  final List<FeedMediaModel> media;
  final String thumbnailUrl;
  final bool isPinned;
  final String status;
  final int likesCount;
  final int commentsCount;
  final int sharesCount;
  final int viewsCount;
  final bool isLiked;
  final String? myReaction;
  final bool isBookmarked;
  final String publishedAt;

  bool get isPending => status == 'pending';
  bool get isPublished => status == 'published';
  bool get isRejected => status == 'rejected';

  double? get effectiveDownPayment =>
      downPayment ?? _extractDownPaymentFromContent(content);

  List<InstallmentPlanOption> get effectiveInstallmentPlans {
    if (installmentPlans.isNotEmpty) return installmentPlans;
    return _extractPlansFromContent(content);
  }

  bool get hasInstallmentPlans =>
      postType == 'installment' ||
      effectiveInstallmentPlans.isNotEmpty ||
      (effectiveDownPayment != null && effectiveDownPayment! > 0);

  static double? _extractDownPaymentFromContent(String text) {
    if (text.trim().isEmpty) return null;
    final m = RegExp(
      r'(?:កក់មុន|កក់|down\s*payment)[:\s]*\$?\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)',
      caseSensitive: false,
    ).firstMatch(text);
    if (m == null) return null;
    return double.tryParse((m.group(1) ?? '').replaceAll(',', ''));
  }

  static List<InstallmentPlanOption> _extractPlansFromContent(String text) {
    if (text.trim().isEmpty) return const [];
    final monthPattern = RegExp(
      r'(?:រយៈពេល\s*)?(\d{1,2})\s*(?:ខែ|mo|months?)',
      caseSensitive: false,
    );
    final amountPattern = RegExp(
      r'(?:(?:/|▸|:)\s*\$?\s*|\$\s*)([0-9][0-9,]*(?:\.[0-9]{1,2})?)|([0-9][0-9,]*(?:\.[0-9]{1,2})?)\s*\$',
      caseSensitive: false,
    );

    final byMonths = <int, double>{};
    for (final rawLine in text.split(RegExp(r'[\r\n]+'))) {
      final monthMatch = monthPattern.firstMatch(rawLine);
      if (monthMatch == null) continue;
      final months = int.tryParse(monthMatch.group(1) ?? '');
      if (months == null || months <= 0 || months > 120) continue;

      final afterMonth = rawLine.substring(monthMatch.end);
      final amountMatches = amountPattern.allMatches(afterMonth).toList();
      if (amountMatches.isEmpty) continue;
      final last = amountMatches.last;
      final rawAmt = last.group(1) ?? last.group(2) ?? '';
      final amount = double.tryParse(rawAmt.replaceAll(',', ''));
      if (amount != null && amount > 0) {
        byMonths[months] = amount;
      }
    }
    final sorted = byMonths.entries.toList()
      ..sort((a, b) => b.key.compareTo(a.key));
    return sorted
        .map((e) => InstallmentPlanOption(months: e.key, monthlyPayment: e.value))
        .toList();
  }

  static bool _isDirectVideoUrl(String raw) {
    final lower = raw.trim().toLowerCase().split('?').first;
    return lower.endsWith('.mp4') ||
        lower.endsWith('.m4v') ||
        lower.endsWith('.mov') ||
        lower.endsWith('.webm');
  }

  static bool _isImageExtUrl(String raw) {
    final lower = raw.trim().toLowerCase().split('?').first;
    return lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png') ||
        lower.endsWith('.webp') ||
        lower.endsWith('.gif');
  }

  String? get primaryVideoUrl {
    for (final m in media) {
      if (m.isVideo && m.url.trim().isNotEmpty) return m.url.trim();
    }
    for (final u in mediaUrls) {
      final trimmed = u.trim();
      if (trimmed.isNotEmpty && _isDirectVideoUrl(trimmed)) return trimmed;
    }
    if (postType == 'video' && mediaUrls.isNotEmpty) {
      for (final u in mediaUrls) {
        final trimmed = u.trim();
        if (trimmed.isNotEmpty && !_isImageExtUrl(trimmed)) return trimmed;
      }
    }
    return null;
  }

  bool get hasVideo => primaryVideoUrl != null;

  List<String> get displayImageUrls {
    final urls = <String>[];
    for (final m in media) {
      if (!m.isVideo && m.url.isNotEmpty) urls.add(m.url);
    }
    if (urls.isEmpty) {
      final videoUrl = primaryVideoUrl;
      for (final u in mediaUrls) {
        final trimmed = u.trim();
        if (trimmed.isNotEmpty &&
            !_isDirectVideoUrl(trimmed) &&
            trimmed != videoUrl) {
          urls.add(trimmed);
        }
      }
    }
    if (urls.isEmpty && !hasVideo && thumbnailUrl.trim().isNotEmpty) {
      urls.add(thumbnailUrl.trim());
    }
    return urls;
  }

  FeedPostModel copyWith({
    int? likesCount,
    int? commentsCount,
    int? sharesCount,
    int? viewsCount,
    bool? isLiked,
    String? myReaction,
    bool clearReaction = false,
    bool? isBookmarked,
  }) =>
      FeedPostModel(
        id: id,
        uuid: uuid,
        businessId: businessId,
        locationId: locationId,
        locationName: locationName,
        authorType: authorType,
        authorId: authorId,
        authorName: authorName,
        authorAvatarUrl: authorAvatarUrl,
        postType: postType,
        sharedPost: sharedPost,
        title: title,
        content: content,
        posProductId: posProductId,
        price: price,
        downPayment: downPayment,
        currency: currency,
        estimatedMonthlyPayment: estimatedMonthlyPayment,
        installmentPlans: installmentPlans,
        ctaType: ctaType,
        ctaPhone: ctaPhone,
        mediaUrls: mediaUrls,
        media: media,
        thumbnailUrl: thumbnailUrl,
        isPinned: isPinned,
        status: status,
        likesCount: likesCount ?? this.likesCount,
        commentsCount: commentsCount ?? this.commentsCount,
        sharesCount: sharesCount ?? this.sharesCount,
        viewsCount: viewsCount ?? this.viewsCount,
        isLiked: isLiked ?? this.isLiked,
        myReaction: clearReaction ? null : (myReaction ?? this.myReaction),
        isBookmarked: isBookmarked ?? this.isBookmarked,
        publishedAt: publishedAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'uuid': uuid,
        'business_id': businessId,
        'location_id': locationId,
        'location_name': locationName,
        'author_type': authorType,
        'author_id': authorId,
        'author_name': authorName,
        'author_avatar_url': authorAvatarUrl,
        'post_type': postType,
        'title': title,
        'content': content,
        'pos_product_id': posProductId,
        'price': price,
        'down_payment': downPayment,
        'currency': currency,
        'estimated_monthly_payment': estimatedMonthlyPayment,
        'installment_plans': installmentPlans.map((p) => p.toJson()).toList(),
        'cta_type': ctaType,
        'cta_phone': ctaPhone,
        'media_urls': mediaUrls,
        'thumbnail_url': thumbnailUrl,
        'is_pinned': isPinned,
        'status': status,
        'likes_count': likesCount,
        'comments_count': commentsCount,
        'shares_count': sharesCount,
        'views_count': viewsCount,
        'is_liked': isLiked,
        'my_reaction': myReaction,
        'is_bookmarked': isBookmarked,
        'published_at': publishedAt,
      };

  factory FeedPostModel.fromJson(Map<String, dynamic> json) {
    final sharedMap = parseMap(json['shared_post']);
    final mediaList = parseList(
      json['media'],
      (e) => FeedMediaModel.fromJson(parseMap(e)),
    );
    final rawUrls = parseList(json['media_urls'], (e) => parseString(e))
        .where((u) => u.isNotEmpty)
        .toList();
    final plans = parseList(
      json['installment_plans'],
      (e) => InstallmentPlanOption.fromJson(parseMap(e)),
    ).where((p) => p.months > 0 && p.monthlyPayment > 0).toList();

    return FeedPostModel(
      id: parseInt(json['id']),
      uuid: parseString(json['uuid']),
      businessId:
          json['business_id'] == null ? null : parseInt(json['business_id']),
      locationId:
          json['location_id'] == null ? null : parseInt(json['location_id']),
      locationName: parseString(json['location_name']),
      authorType: parseString(json['author_type']).isEmpty
          ? 'shop'
          : parseString(json['author_type']),
      authorId: parseInt(json['author_id']),
      authorName: parseString(json['author_name']).isEmpty
          ? 'KNEAYERNG'
          : parseString(json['author_name']),
      authorAvatarUrl: parseString(json['author_avatar_url']),
      postType: parseString(json['post_type']).isEmpty
          ? 'product_promo'
          : parseString(json['post_type']),
      sharedPost:
          sharedMap.isEmpty ? null : FeedPostModel.fromJson(sharedMap),
      title: parseString(json['title']),
      content: parseString(json['content']),
      posProductId: json['pos_product_id'] == null
          ? null
          : parseInt(json['pos_product_id']),
      price: json['price'] == null ? null : parseDouble(json['price']),
      downPayment: json['down_payment'] == null
          ? null
          : parseDouble(json['down_payment']),
      currency: parseString(json['currency']).isEmpty
          ? 'USD'
          : parseString(json['currency']),
      estimatedMonthlyPayment: json['estimated_monthly_payment'] == null
          ? null
          : parseDouble(json['estimated_monthly_payment']),
      installmentPlans: plans,
      ctaType: parseString(json['cta_type']).isEmpty
          ? 'chat'
          : parseString(json['cta_type']),
      ctaPhone: parseString(json['cta_phone']),
      mediaUrls: rawUrls,
      media: mediaList,
      thumbnailUrl: parseString(json['thumbnail_url']),
      isPinned: parseBool(json['is_pinned']),
      status: parseString(json['status']).isEmpty
          ? 'published'
          : parseString(json['status']),
      likesCount: parseInt(json['likes_count']),
      commentsCount: parseInt(json['comments_count']),
      sharesCount: parseInt(json['shares_count']),
      viewsCount: parseInt(json['views_count']),
      isLiked: parseBool(json['is_liked']),
      myReaction: json['my_reaction'] == null
          ? null
          : parseString(json['my_reaction']),
      isBookmarked: parseBool(json['is_bookmarked']),
      publishedAt:
          parseString(json['published_at'] ?? json['created_at']),
    );
  }
}
