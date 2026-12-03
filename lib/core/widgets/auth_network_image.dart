import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';

/// Displays network or `data:image/*` images cleanly, automatically passing the
/// authenticated Bearer token header when available and supporting memory-cached
/// downsampling for fast scrolling in lists.
class AuthNetworkImage extends StatelessWidget {
  const AuthNetworkImage({
    super.key,
    required this.url,
    required this.fallback,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.memCacheWidth,
    this.memCacheHeight,
    this.showSpinner = true,
    this.localFallbackFile,
  });

  final String url;
  final Widget fallback;
  final BoxFit fit;
  final double? width;
  final double? height;
  final int? memCacheWidth;
  final int? memCacheHeight;
  final bool showSpinner;
  final File? localFallbackFile;

  static String? _storageApiFallbackUrl(String rawUrl) {
    final uri = Uri.tryParse(rawUrl);
    if (uri == null || !uri.hasScheme) return null;
    final idx = uri.path.indexOf('/storage/');
    if (idx < 0) return null;
    final rel = uri.path.substring(idx + '/storage/'.length);
    if (rel.isEmpty) return null;
    return uri.replace(
      path: '/api/social/public/media',
      queryParameters: {'path': rel},
    ).toString();
  }

  Widget _buildFallback() {
    final local = localFallbackFile;
    if (local != null && local.existsSync()) {
      return Image.file(
        local,
        width: width,
        height: height,
        cacheWidth: memCacheWidth,
        cacheHeight: memCacheHeight,
        fit: fit,
        errorBuilder: (_, __, ___) => fallback,
      );
    }
    return fallback;
  }

  @override
  Widget build(BuildContext context) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return _buildFallback();

    if (trimmed.startsWith('data:image/')) {
      final bytes = _decodeDataUri(trimmed);
      if (bytes == null || bytes.isEmpty) return _buildFallback();
      return Image.memory(
        bytes,
        width: width,
        height: height,
        cacheWidth: memCacheWidth,
        cacheHeight: memCacheHeight,
        fit: fit,
        errorBuilder: (_, __, ___) => _buildFallback(),
      );
    }

    String? token;
    try {
      token = context.select<AuthProvider, String?>((a) => a.session?.token);
    } catch (_) {
      token = null;
    }

    final headers = <String, String>{
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };

    return CachedNetworkImage(
      imageUrl: trimmed,
      httpHeaders: headers.isEmpty ? null : headers,
      width: width,
      height: height,
      memCacheWidth: memCacheWidth,
      memCacheHeight: memCacheHeight,
      fadeInDuration: const Duration(milliseconds: 120),
      fadeOutDuration: const Duration(milliseconds: 80),
      fit: fit,
      placeholder: (_, __) => showSpinner
          ? Container(
              width: width,
              height: height,
              color: const Color(0xFFF3F6FA),
              child: const Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          : _buildFallback(),
      errorWidget: (_, __, ___) {
        final mediaFallback = _storageApiFallbackUrl(trimmed);
        if (mediaFallback != null && mediaFallback != trimmed) {
          return CachedNetworkImage(
            imageUrl: mediaFallback,
            httpHeaders: headers.isEmpty ? null : headers,
            width: width,
            height: height,
            memCacheWidth: memCacheWidth,
            memCacheHeight: memCacheHeight,
            fit: fit,
            placeholder: (_, __) => _buildFallback(),
            errorWidget: (_, __, ___) => _buildFallback(),
          );
        }
        return _buildFallback();
      },
    );
  }

  static Uint8List? _decodeDataUri(String uri) {
    final commaIndex = uri.indexOf(',');
    if (commaIndex < 0 || commaIndex + 1 >= uri.length) return null;
    try {
      return base64Decode(uri.substring(commaIndex + 1));
    } catch (_) {
      return null;
    }
  }
}
