import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../../core/constants/storage_keys.dart';

class ImageMessageWidget extends StatefulWidget {
  const ImageMessageWidget({
    super.key,
    required this.url,
    required this.onOpen,
    this.width = 220,
    this.height = 220,
    this.fit = BoxFit.cover,
  });

  final String url;
  final VoidCallback? onOpen;
  final double width;
  final double height;
  final BoxFit fit;

  @override
  State<ImageMessageWidget> createState() => _ImageMessageWidgetState();
}

class _ImageMessageWidgetState extends State<ImageMessageWidget> {
  late final Future<String?> _tokenFuture =
      const FlutterSecureStorage().read(key: StorageKeys.token);

  @override
  Widget build(BuildContext context) {
    final u = widget.url.trim();
    if (u.isEmpty) return const SizedBox.shrink();

    return FutureBuilder<String?>(
      future: _tokenFuture,
      builder: (context, snapshot) {
        if (!snapshot.hasData && !snapshot.hasError) {
          return Container(
            width: widget.width,
            height: widget.height,
            color: Colors.black12,
          );
        }
        final token = snapshot.data?.trim() ?? '';
        return InkWell(
          onTap: widget.onOpen,
          borderRadius: BorderRadius.circular(14),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: CachedNetworkImage(
              imageUrl: u,
              httpHeaders:
                  token.isEmpty ? const {} : {'Authorization': 'Bearer $token'},
              width: widget.width,
              height: widget.height,
              fit: widget.fit,
              placeholder: (_, __) => Container(
                width: widget.width,
                height: widget.height,
                color: Colors.black12,
              ),
              errorWidget: (_, __, ___) => Container(
                width: widget.width,
                height: widget.height,
                color: Colors.black12,
                child: const Icon(Icons.broken_image),
              ),
            ),
          ),
        );
      },
    );
  }
}
