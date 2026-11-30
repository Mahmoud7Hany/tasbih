// شاشة الإحصائيات — Stats screen.
// إجمالي اليوم/الأسبوع/الشهر، رسم أعمدة آخر 7 أيام، الهدف والستريك،
// خريطة الأيام، سجل الجلسات، وجلستا الصباح والمساء الجاهزتان.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/utils/arabic_numbers.dart';
import '../counter/counter_controller.dart';
import 'heatmap_widget.dart';

class StatsScreen extends StatelessWidget {
  const StatsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<CounterController>();
    final s = controller.settings;
    final useAr = s.showArabicDigits;
    final now = DateTime.now();
    final today = controller.daily.totalOn(now);
    final week = controller.daily.totalLastDays(7, now: now);
    final month = controller.daily.totalThisMonth(now: now);
    final streak = controller.daily.currentStreak(now: now);
    final goalProgress =
        s.dailyGoal > 0 ? (today / s.dailyGoal).clamp(0.0, 1.0) : 0.0;
    final last7 = controller.daily.lastDays(7, now: now);
    final maxDay = last7.map((e) => e.value).fold(1, (a, b) => a > b ? a : b);

    return Scaffold(
      appBar: AppBar(title: const Text('الإحصائيات')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    _TotalCard(
                        label: 'اليوم',
                        value: formatCount(today, useArabicDigits: useAr)),
                    _TotalCard(
                        label: 'الأسبوع',
                        value: formatCount(week, useArabicDigits: useAr)),
                    _TotalCard(
                        label: 'الشهر',
                        value: formatCount(month, useArabicDigits: useAr)),
                  ],
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('الهدف اليومي',
                                style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.bold)),
                            Text(
                              '${formatCount(today, useArabicDigits: useAr)} / ${formatCount(s.dailyGoal, useArabicDigits: useAr)}',
                              style: const TextStyle(fontSize: 15),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        LinearProgressIndicator(
                          value: goalProgress,
                          minHeight: 10,
                          borderRadius: BorderRadius.circular(5),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            const Icon(Icons.local_fire_department,
                                color: Colors.orange),
                            const SizedBox(width: 6),
                            Text(
                              'أيام متتالية: ${formatCount(streak, useArabicDigits: useAr)}',
                              style: const TextStyle(fontSize: 15),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('آخر ٧ أيام',
                            style: TextStyle(
                                fontSize: 17, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 14),
                        SizedBox(
                          height: 140,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              for (final entry in last7)
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 3),
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      children: [
                                        Text(
                                          formatCount(entry.value,
                                              useArabicDigits: useAr),
                                          style: const TextStyle(fontSize: 11),
                                        ),
                                        const SizedBox(height: 4),
                                        Container(
                                          height: 90 *
                                              (entry.value / maxDay)
                                                  .clamp(0.04, 1.0),
                                          decoration: BoxDecoration(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .primary,
                                            borderRadius:
                                                BorderRadius.circular(6),
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          _weekdayAr(entry.key.weekday),
                                          style: const TextStyle(fontSize: 11),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: HeatmapWidget(
                        daily: controller.daily, dailyGoal: s.dailyGoal),
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('جلسات جاهزة',
                            style: TextStyle(
                                fontSize: 17, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: () async {
                                  await controller.startSession(
                                      controller.morningSession());
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                          content: Text(
                                              'بدأت جلسة أذكار الصباح')),
                                    );
                                  }
                                },
                                icon: const Icon(Icons.wb_sunny),
                                label: const IgnorePointer(child: Text('أذكار الصباح')),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: () async {
                                  await controller.startSession(
                                      controller.eveningSession());
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                          content: Text(
                                              'بدأت جلسة أذكار المساء')),
                                    );
                                  }
                                },
                                icon: const Icon(Icons.nights_stay),
                                label: const IgnorePointer(child: Text('أذكار المساء')),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Text('سجل الجلسات',
                    style:
                        TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                if (controller.sessions.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('لا توجد جلسات بعد، ابدأ التسبيح!'),
                    ),
                  )
                else
                  ...controller.sessions.reversed.take(10).map(
                    (session) => Card(
                      child: ListTile(
                        title: IgnorePointer(child: Text(session.dhikrText)),
                        subtitle: IgnorePointer(child: Text(
                          '${formatDateAr(session.endedAt, useArabicDigits: useAr)} — ${formatTimeAr(session.endedAt, useArabicDigits: useAr)}',
                        )),
                        trailing: Text(
                          formatCount(session.count,
                              useArabicDigits: useAr),
                          style: const TextStyle(
                              fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _weekdayAr(int weekday) {
    const names = ['اثنين', 'ثلاثاء', 'أربعاء', 'خميس', 'جمعة', 'سبت', 'أحد'];
    return names[(weekday - 1) % 7];
  }
}

class _TotalCard extends StatelessWidget {
  final String label;
  final String value;
  const _TotalCard({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
          child: Column(
            children: [
              Text(label,
                  style: const TextStyle(fontSize: 14)),
              const SizedBox(height: 6),
              Text(value,
                  style: const TextStyle(
                      fontSize: 22, fontWeight: FontWeight.bold)),
            ],
          ),
        ),
      ),
    );
  }
}
