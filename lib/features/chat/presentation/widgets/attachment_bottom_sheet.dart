import 'package:flutter/material.dart';

class AttachmentBottomSheet extends StatelessWidget {
  const AttachmentBottomSheet({
    super.key,
    required this.onCamera,
    required this.onGallery,
    required this.onFile,
    required this.onVoice,
    required this.onLocation,
  });

  final VoidCallback onCamera;
  final VoidCallback onGallery;
  final VoidCallback onFile;
  final VoidCallback onVoice;
  final VoidCallback onLocation;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _row(
              context,
              items: [
                _Action(icon: Icons.photo_camera_outlined, label: 'Camera', onTap: onCamera),
                _Action(icon: Icons.image_outlined, label: 'Gallery', onTap: onGallery),
                _Action(icon: Icons.attach_file, label: 'File', onTap: onFile),
              ],
            ),
            const SizedBox(height: 12),
            _row(
              context,
              items: [
                _Action(icon: Icons.mic_none_outlined, label: 'Voice', onTap: onVoice),
                _Action(icon: Icons.my_location_outlined, label: 'Location', onTap: onLocation),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(BuildContext context, {required List<_Action> items}) {
    return Row(
      children: [
        for (final item in items)
          Expanded(
            child: InkWell(
              onTap: () {
                Navigator.pop(context);
                item.onTap();
              },
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 14),
                margin: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(item.icon, color: const Color(0xFF1877F2)),
                    const SizedBox(height: 8),
                    Text(item.label, style: const TextStyle(fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Action {
  _Action({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
}

