import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../../core/constants/storage_keys.dart';
import '../../../../core/utils/string_safety.dart';

class ChatAvatar extends StatefulWidget {
  const ChatAvatar({
    super.key,
    required this.size,
    required this.name,
    required this.avatarUrl,
    required this.isOnline,
    this.showOnlineDot = true,
  });

  final double size;
  final String name;
  final String avatarUrl;
  final bool isOnline;
  final bool showOnlineDot;

  @override
  State<ChatAvatar> createState() => _ChatAvatarState();
}

class _ChatAvatarState extends State<ChatAvatar> {
  late final Future<String?> _tokenFuture =
      const FlutterSecureStorage().read(key: StorageKeys.token);

  @override
  Widget build(BuildContext context) {
    final initials = safeInitial(widget.name);
    final image = widget.avatarUrl.trim();

    return Stack(
      clipBehavior: Clip.none,
      children: [
        CircleAvatar(
          radius: widget.size / 2,
          backgroundColor: Colors.grey.shade200,
          child: ClipOval(
            child: image.isEmpty
                ? Center(
                    child: Text(
                      initials,
                      style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: widget.size * 0.38,
                          color: Colors.grey.shade800),
                    ),
                  )
                : FutureBuilder<String?>(
                    future: _tokenFuture,
                    builder: (context, snapshot) {
                      final token = snapshot.data?.trim() ?? '';
                      return CachedNetworkImage(
                        imageUrl: image,
                        httpHeaders: token.isEmpty
                            ? const {}
                            : {'Authorization': 'Bearer $token'},
                        width: widget.size,
                        height: widget.size,
                        fit: BoxFit.cover,
                        placeholder: (_, __) =>
                            Container(color: Colors.grey.shade200),
                        errorWidget: (_, __, ___) => Center(
                          child: Text(
                            initials,
                            style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: widget.size * 0.38,
                                color: Colors.grey.shade800),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ),
        if (widget.showOnlineDot)
          Positioned(
            right: -1,
            bottom: -1,
            child: Container(
              width: widget.size * 0.28,
              height: widget.size * 0.28,
              decoration: BoxDecoration(
                color: widget.isOnline
                    ? const Color(0xFF31A24C)
                    : Colors.grey.shade400,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
            ),
          ),
      ],
    );
  }
}
