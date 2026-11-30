// خريطة الأيام — Heatmap (آخر 90 يوماً).
// شبكة مربعات صغيرة، لونها يزداد قتامة مع كثافة التسبيح
// نسبة إلى الهدف اليومي.

import 'package:flutter/material.dart';

import '../../core/utils/arabic_numbers.dart';
import '../../data/models/session.dart';

class HeatmapWidget extends StatelessWidget {
  final DailyCounts daily;
  final int dailyGoal;

  const HeatmapWidget({
    super.key,
    required this.daily,
    required this.dailyGoal,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final days = daily.lastDays(90);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'خريطة الأيام (آخر ٩٠ يوماً)',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 3,
          runSpacing: 3,
          children: [
            for (final entry in days)
              Semantics(
                label:
                    '${formatDateAr(entry.key)}: ${formatCount(entry.value, useArabicDigits: true)} تسبيحة',
                child: Tooltip(
                  message:
                      '${formatDateAr(entry.key)}: ${formatCount(entry.value, useArabicDigits: true)}',
                  child: Container(
                    width: 15,
                    height: 15,
                    decoration: BoxDecoration(
                      color: _colorFor(entry.value, colors),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            const Text('أقل', style: TextStyle(fontSize: 12)),
            const SizedBox(width: 6),
            for (final level in [0.0, 0.25, 0.5, 0.75, 1.0])
              Container(
                width: 14,
                height: 14,
                margin: const EdgeInsets.only(left: 3),
                decoration: BoxDecoration(
                  color: _colorForLevel(level, colors),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            const SizedBox(width: 6),
            const Text('أكثر', style: TextStyle(fontSize: 12)),
          ],
        ),
      ],
    );
  }

  double _level(int count) {
    if (count <= 0 || dailyGoal <= 0) return 0;
    return (count / dailyGoal).clamp(0.0, 1.0);
  }

  Color _colorFor(int count, ColorScheme colors) =>
      _colorForLevel(_level(count), colors);

  Color _colorForLevel(double level, ColorScheme colors) {
    if (level <= 0) return colors.surfaceContainerHighest;
    return Color.lerp(
      colors.primary.withOpacity(0.25),
      colors.primary,
      level,
    )!;
  }
}
