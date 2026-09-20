import 'package:flutter/material.dart';

class WaveformPlaceholder extends StatelessWidget {
  const WaveformPlaceholder({
    super.key,
    this.height = 18,
    this.width = 110,
    this.color,
  });

  final double height;
  final double width;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? Colors.white70;
    return SizedBox(
      height: height,
      width: width,
      child: CustomPaint(
        painter: _WavePainter(c),
      ),
    );
  }
}

class _WavePainter extends CustomPainter {
  _WavePainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;

    const bars = 16;
    final gap = size.width / (bars * 2);
    for (var i = 0; i < bars; i++) {
      final x = (i * 2 + 1) * gap;
      final h = (i % 5 + 1) / 6 * size.height;
      canvas.drawLine(Offset(x, size.height / 2 - h / 2), Offset(x, size.height / 2 + h / 2), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
