import '../../../../core/utils/parsers.dart';

class ResolvedVideoPreview {
  const ResolvedVideoPreview({
    required this.sourcePlatform,
    required this.sourceUrl,
    required this.embedUrl,
    this.externalVideoId,
    required this.title,
    this.thumbnailUrl = '',
  });

  final String sourcePlatform; // youtube | facebook | direct
  final String sourceUrl;
  final String embedUrl;
  final String? externalVideoId;
  final String title;
  final String thumbnailUrl;

  factory ResolvedVideoPreview.fromJson(Map<String, dynamic> json) =>
      ResolvedVideoPreview(
        sourcePlatform: parseString(json['source_platform']).isEmpty
            ? 'youtube'
            : parseString(json['source_platform']),
        sourceUrl: parseString(json['source_url']),
        embedUrl: parseString(json['embed_url']),
        externalVideoId: json['external_video_id']?.toString(),
        title: parseString(json['title']),
        thumbnailUrl: parseString(json['thumbnail_url']),
      );

  /// Fast local link detector for YouTube / Facebook URLs while typing or offline.
  static ResolvedVideoPreview? tryParseUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) return null;
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') return null;

    final host = uri.host.toLowerCase();
    if (_youtubeHosts.contains(host)) {
      final id = _extractYouTubeId(uri);
      if (id == null) return null;
      return ResolvedVideoPreview(
        sourcePlatform: 'youtube',
        sourceUrl: 'https://www.youtube.com/watch?v=$id',
        embedUrl:
            'https://www.youtube.com/embed/$id?rel=0&playsinline=1&autoplay=1',
        externalVideoId: id,
        title: 'YouTube Video ($id)',
        thumbnailUrl: 'https://img.youtube.com/vi/$id/hqdefault.jpg',
      );
    }

    if (_facebookHosts.contains(host)) {
      final encoded = Uri.encodeComponent(trimmed);
      return ResolvedVideoPreview(
        sourcePlatform: 'facebook',
        sourceUrl: trimmed,
        embedUrl:
            'https://www.facebook.com/plugins/video.php?href=$encoded&show_text=false&autoplay=1',
        externalVideoId: null,
        title: 'Facebook Video',
        thumbnailUrl: '',
      );
    }

    final lowerPath = uri.path.toLowerCase();
    if (_directVideoExtensions.any(lowerPath.endsWith)) {
      final fileName =
          uri.pathSegments.isNotEmpty ? uri.pathSegments.last : 'Video.mp4';
      return ResolvedVideoPreview(
        sourcePlatform: 'direct',
        sourceUrl: trimmed,
        embedUrl: trimmed,
        externalVideoId: null,
        title: fileName.isEmpty ? 'Direct Video' : fileName,
        thumbnailUrl: '',
      );
    }

    return null;
  }

  static const _directVideoExtensions = {
    '.mp4',
    '.m4v',
    '.mov',
    '.webm',
  };

  static const _youtubeHosts = {
    'youtube.com',
    'www.youtube.com',
    'm.youtube.com',
    'music.youtube.com',
    'youtu.be',
    'www.youtu.be',
  };

  static const _facebookHosts = {
    'facebook.com',
    'www.facebook.com',
    'm.facebook.com',
    'mbasic.facebook.com',
    'web.facebook.com',
    'fb.watch',
    'www.fb.watch',
  };

  static String? _extractYouTubeId(Uri uri) {
    final host = uri.host.toLowerCase();
    if (host == 'youtu.be' || host == 'www.youtu.be') {
      final seg = uri.pathSegments.isNotEmpty ? uri.pathSegments.first : '';
      return _validVideoId(seg);
    }
    final v = uri.queryParameters['v'];
    if (v != null) {
      return _validVideoId(v);
    }
    if (uri.pathSegments.length >= 2 &&
        const {'shorts', 'embed', 'live', 'v'}
            .contains(uri.pathSegments.first)) {
      return _validVideoId(uri.pathSegments[1]);
    }
    return null;
  }

  static String? _validVideoId(String candidate) {
    final c = candidate.trim();
    if (RegExp(r'^[A-Za-z0-9_-]{6,32}$').hasMatch(c)) return c;
    return null;
  }
}

class SocialPlaylistItemModel {
  const SocialPlaylistItemModel({
    required this.id,
    required this.playlistId,
    required this.sourcePlatform,
    required this.sourceUrl,
    required this.embedUrl,
    this.externalVideoId,
    required this.title,
    this.thumbnailUrl = '',
    this.localFilePath,
    this.fileSizeBytes,
    this.savedToGallery = false,
    this.sortOrder = 0,
  });

  final int id;
  final int playlistId;
  final String sourcePlatform; // youtube | facebook | direct
  final String sourceUrl;
  final String embedUrl;
  final String? externalVideoId;
  final String title;
  final String thumbnailUrl;
  final String? localFilePath;
  final int? fileSizeBytes;
  final bool savedToGallery;
  final int sortOrder;

  SocialPlaylistItemModel copyWith({bool? savedToGallery}) =>
      SocialPlaylistItemModel(
        id: id,
        playlistId: playlistId,
        sourcePlatform: sourcePlatform,
        sourceUrl: sourceUrl,
        embedUrl: embedUrl,
        externalVideoId: externalVideoId,
        title: title,
        thumbnailUrl: thumbnailUrl,
        localFilePath: localFilePath,
        fileSizeBytes: fileSizeBytes,
        savedToGallery: savedToGallery ?? this.savedToGallery,
        sortOrder: sortOrder,
      );

  bool get isYouTube => sourcePlatform == 'youtube';
  bool get isFacebook => sourcePlatform == 'facebook';
  bool get isDirect => sourcePlatform == 'direct';
  bool get hasLocalFile =>
      localFilePath != null && localFilePath!.trim().isNotEmpty;

  String get formattedFileSize {
    final bytes = fileSizeBytes ?? 0;
    if (bytes <= 0) return '';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(0)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  String get effectiveThumbnailUrl {
    if (thumbnailUrl.trim().isNotEmpty) return thumbnailUrl.trim();
    if (isYouTube &&
        externalVideoId != null &&
        externalVideoId!.trim().isNotEmpty) {
      return 'https://img.youtube.com/vi/${externalVideoId!.trim()}/hqdefault.jpg';
    }
    return '';
  }

  factory SocialPlaylistItemModel.fromJson(Map<String, dynamic> json) =>
      SocialPlaylistItemModel(
        id: parseInt(json['id']),
        playlistId: parseInt(json['playlist_id']),
        sourcePlatform: parseString(json['source_platform']).isEmpty
            ? 'youtube'
            : parseString(json['source_platform']),
        sourceUrl: parseString(json['source_url']),
        embedUrl: parseString(json['embed_url']),
        externalVideoId: json['external_video_id']?.toString(),
        title: parseString(json['title']).isEmpty
            ? 'Video'
            : parseString(json['title']),
        thumbnailUrl: parseString(json['thumbnail_url']),
        localFilePath: json['local_file_path']?.toString(),
        fileSizeBytes: json['file_size_bytes'] == null
            ? null
            : parseInt(json['file_size_bytes']),
        savedToGallery: parseBool(json['saved_to_gallery']),
        sortOrder: parseInt(json['sort_order']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'playlist_id': playlistId,
        'source_platform': sourcePlatform,
        'source_url': sourceUrl,
        'embed_url': embedUrl,
        'external_video_id': externalVideoId,
        'title': title,
        'thumbnail_url': thumbnailUrl,
        'local_file_path': localFilePath,
        'file_size_bytes': fileSizeBytes,
        'saved_to_gallery': savedToGallery,
        'sort_order': sortOrder,
      };
}

class SocialPlaylistModel {
  const SocialPlaylistModel({
    required this.id,
    this.uuid = '',
    required this.title,
    this.description = '',
    this.coverUrl = '',
    this.ownerType = 'staff',
    this.ownerId = 0,
    this.ownerName = '',
    this.status = 'published',
    this.itemsCount = 0,
    this.viewsCount = 0,
    this.items = const [],
  });

  final int id;
  final String uuid;
  final String title;
  final String description;
  final String coverUrl;
  final String ownerType;
  final int ownerId;
  final String ownerName;
  final String status;
  final int itemsCount;
  final int viewsCount;
  final List<SocialPlaylistItemModel> items;

  bool get isPending => status == 'pending';
  bool get isPublished => status == 'published';

  String get effectiveCoverUrl {
    if (coverUrl.trim().isNotEmpty) return coverUrl.trim();
    for (final item in items) {
      final thumb = item.effectiveThumbnailUrl;
      if (thumb.isNotEmpty) return thumb;
    }
    return '';
  }

  SocialPlaylistModel copyWith({
    String? coverUrl,
    int? itemsCount,
    int? viewsCount,
    List<SocialPlaylistItemModel>? items,
  }) =>
      SocialPlaylistModel(
        id: id,
        uuid: uuid,
        title: title,
        description: description,
        coverUrl: coverUrl ?? this.coverUrl,
        ownerType: ownerType,
        ownerId: ownerId,
        ownerName: ownerName,
        status: status,
        itemsCount: itemsCount ?? this.itemsCount,
        viewsCount: viewsCount ?? this.viewsCount,
        items: items ?? this.items,
      );

  factory SocialPlaylistModel.fromJson(Map<String, dynamic> json) =>
      SocialPlaylistModel(
        id: parseInt(json['id']),
        uuid: parseString(json['uuid']),
        title: parseString(json['title']),
        description: parseString(json['description']),
        coverUrl: parseString(json['cover_url']),
        ownerType: parseString(json['owner_type']).isEmpty
            ? 'staff'
            : parseString(json['owner_type']),
        ownerId: parseInt(json['owner_id']),
        ownerName: parseString(json['owner_name']),
        status: parseString(json['status']).isEmpty
            ? 'published'
            : parseString(json['status']),
        itemsCount: parseInt(json['items_count']),
        viewsCount: parseInt(json['views_count']),
        items: parseList(
          json['items'],
          (e) => SocialPlaylistItemModel.fromJson(parseMap(e)),
        ),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'uuid': uuid,
        'title': title,
        'description': description,
        'cover_url': coverUrl,
        'owner_type': ownerType,
        'owner_id': ownerId,
        'owner_name': ownerName,
        'status': status,
        'items_count': itemsCount,
        'views_count': viewsCount,
        'items': items.map((e) => e.toJson()).toList(),
      };
}
