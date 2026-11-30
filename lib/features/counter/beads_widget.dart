// حبات السبحة المتحركة — Animated tasbih beads.
// دائرة من 33 حبة؛ كلما زاد العد امتلأت حبة تلو الأخرى.
// Beads circle: 33 beads fill up as the count progresses.

import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../../core/utils/arabic_numbers.dart';

class BeadsWidget extends StatelessWidget {
  final double progress; // 0.0 .. 1.0
  final int totalBeads;
  final bool reduceAnimations;
  final bool useArabicDigits;

  const BeadsWidget({
    super.key,
    required this.progress,
    required this.useArabicDigits,
    this.totalBeads = 33,
    this.reduceAnimations = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final filled = (progress.clamp(0.0, 1.0) * totalBeads).floor();
    return SizedBox(
      height: 120,
      child: CustomPaint(
        painter: _BeadsPainter(
          filled: filled,
          total: totalBeads,
          filledColor: colors.primary,
          emptyColor: colors.surfaceContainerHighest,
        ),
        child: Center(
          child: Text(
            '${formatCount((progress * 100).round(), useArabicDigits: useArabicDigits)}٪',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

class _BeadsPainter extends CustomPainter {
  final int filled;
  final int total;
  final Color filledColor;
  final Color emptyColor;

  _BeadsPainter({
    required this.filled,
    required this.total,
    required this.filledColor,
    required this.emptyColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2 - 10;
    const beadRadius = 5.5;
    for (var i = 0; i < total; i++) {
      final angle = (i / total) * 2 * math.pi - math.pi / 2;
      final pos = Offset(
        center.dx + radius * math.cos(angle),
        center.dy + radius * math.sin(angle),
      );
      final paint = Paint()
        ..color = i < filled ? filledColor : emptyColor
        ..style = PaintingStyle.fill;
      canvas.drawCircle(pos, beadRadius, paint);
    }
    // حبة الإمام (أكبر قليلاً) في الأعلى.
    final top = Offset(center.dx, center.dy - radius);
    canvas.drawCircle(
        top,
        beadRadius + 2,
        Paint()..color = filledColor.withOpacity(0.9));
  }

  @override
  bool shouldRepaint(covariant _BeadsPainter old) =>
      old.filled != filled || old.total != total;
}
