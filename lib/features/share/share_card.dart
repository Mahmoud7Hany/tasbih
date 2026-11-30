// كارت مشاركة الإنجاز — Share achievement card.
// يُرسم داخل RepaintBoundary مع زخرفة حبات بـ CustomPainter،
// ثم يُلتقط كصورة PNG للتحميل (الويب لا يشارك ملفات بموثوقية).

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../core/utils/arabic_numbers.dart';

class ShareCard extends StatelessWidget {
  final String dhikrText;
  final int count;
  final DateTime date;
  final bool useArabicDigits;

  const ShareCard({
    super.key,
    required this.dhikrText,
    required this.count,
    required this.date,
    required this.useArabicDigits,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: 340,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 44,
            child: CustomPaint(
              painter: _BeadsArcPainter(color: colors.primary),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            dhikrText,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.bold,
              color: colors.onPrimaryContainer,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            formatCount(count, useArabicDigits: useArabicDigits),
            style: TextStyle(
              fontSize: 52,
              fontWeight: FontWeight.bold,
              color: colors.primary,
            ),
          ),
          Text(
            'تسبيحة',
            style: TextStyle(
              fontSize: 18,
              color: colors.onPrimaryContainer,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            formatDateAr(date, useArabicDigits: useArabicDigits),
            style: TextStyle(
              fontSize: 15,
              color: colors.onPrimaryContainer,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'سبحة إلكترونية ذكية',
            style: TextStyle(
              fontSize: 13,
              color: colors.onPrimaryContainer.withOpacity(0.7),
            ),
          ),
        ],
      ),
    );
  }
}

class _BeadsArcPainter extends CustomPainter {
  final Color color;
  _BeadsArcPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height + 10);
    final radius = size.width / 2 - 6;
    for (var i = 0; i < 9; i++) {
      final angle = math.pi + (i / 8) * math.pi;
      final pos = Offset(
        center.dx + radius * math.cos(angle),
        center.dy + radius * math.sin(angle) * 0.45,
      );
      canvas.drawCircle(
          pos, 6, Paint()..color = color.withOpacity(0.55 + i * 0.05));
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// التقاط محتوى RepaintBoundary كـ PNG.
Future<List<int>?> capturePng(GlobalKey boundaryKey) async {
  try {
    final boundary = boundaryKey.currentContext?.findRenderObject()
        as RenderRepaintBoundary?;
    if (boundary == null) return null;
    final image = await boundary.toImage(pixelRatio: 2.0);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    return byteData?.buffer.asUint8List();
  } catch (_) {
    return null;
  }
}
