import 'package:flutter/material.dart';

import '../theme/mono_tokens.dart';

/// Custom geometric CVFlow continuous ligature logo mark matching the H-CVFlow
/// app launcher icons across Android and Windows.
class HcvFlowLogoMark extends StatelessWidget {
  const HcvFlowLogoMark({
    super.key,
    this.size = 24,
    required this.color,
    this.strokeScale = 1.0,
  });

  final double size;
  final Color color;
  final double strokeScale;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _HcvFlowLogoPainter(
        color: color,
        strokeScale: strokeScale,
      ),
    );
  }
}

/// Monochrome rounded tile wrapping [HcvFlowLogoMark] for app top bars.
class HcvFlowLogoTile extends StatelessWidget {
  const HcvFlowLogoTile({
    super.key,
    this.size = 34,
    this.borderRadius,
  });

  final double size;
  final double? borderRadius;

  @override
  Widget build(BuildContext context) {
    final m = context.mono;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: m.primary,
        borderRadius: BorderRadius.circular(borderRadius ?? size * 0.28),
      ),
      alignment: Alignment.center,
      child: HcvFlowLogoMark(
        size: size * 0.78,
        color: m.onPrimary,
        strokeScale: 1.08,
      ),
    );
  }
}

class _HcvFlowLogoPainter extends CustomPainter {
  const _HcvFlowLogoPainter({
    required this.color,
    required this.strokeScale,
  });

  final Color color;
  final double strokeScale;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 128.0;
    canvas.save();
    canvas.scale(scale, size.height / 128.0);

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10.5 * strokeScale
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    // Stroke 1: C flowing continuously into the undertow S-wave beneath V
    final stroke1 = Path()
      ..moveTo(45, 36)
      ..cubicTo(25, 31, 18, 45, 18, 60)
      ..cubicTo(18, 77, 31, 87, 49, 88)
      ..cubicTo(64, 89, 74, 96.5, 90, 94.5)
      ..cubicTo(100, 93, 106, 89, 111, 83);

    // Stroke 2: V launching cleanly into the upper Flow crest
    final stroke2 = Path()
      ..moveTo(62, 36)
      ..lineTo(78, 73)
      ..lineTo(92, 41)
      ..cubicTo(96, 32, 103, 30.5, 111, 35);

    canvas.drawPath(stroke1, paint);
    canvas.drawPath(stroke2, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _HcvFlowLogoPainter oldDelegate) {
    return oldDelegate.color != color || oldDelegate.strokeScale != strokeScale;
  }
}
