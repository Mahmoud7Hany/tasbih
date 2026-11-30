// اختبارات الجلسة المتسلسلة — Sequential session tests.
// الانتقال بين الأذكار، الأذكار المحددة بوقت، التخطي، النهاية.

import 'package:flutter_test/flutter_test.dart';
import 'package:tasbih_app/core/logic/session_logic.dart';
import 'package:tasbih_app/data/models/dhikr.dart';

void main() {
  final t0 = DateTime(2026, 11, 30, 10, 0, 0);

  SessionLogic makeSession() => SessionLogic([
        const SessionItem(dhikrId: 'default_1', count: 3),
        const SessionItem(dhikrId: 'default_2', count: 2),
        const SessionItem(dhikrId: 'default_3', count: 5),
      ]);

  test('تبدأ من أول ذكر وتتقدم فيه', () {
    final s = makeSession()..start(t0);
    expect(s.currentItem?.dhikrId, 'default_1');
    expect(s.recordTap(t0), isFalse);
    expect(s.currentCount, 1);
    expect(s.itemProgress, closeTo(1 / 3, 0.001));
  });

  test('عند اكتمال ذكر تنتقل تلقائياً للتالي', () {
    final s = makeSession()..start(t0);
    expect(s.recordTap(t0), isFalse);
    expect(s.recordTap(t0), isFalse);
    expect(s.recordTap(t0), isTrue); // اكتمل الأول
    expect(s.currentItem?.dhikrId, 'default_2');
    expect(s.currentCount, 0);
    expect(s.index, 1);
  });

  test('بعد آخر ذكر تنتهي الجلسة', () {
    final s = makeSession()..start(t0);
    for (var i = 0; i < 3; i++) {
      s.recordTap(t0);
    }
    for (var i = 0; i < 2; i++) {
      s.recordTap(t0);
    }
    for (var i = 0; i < 5; i++) {
      s.recordTap(t0);
    }
    expect(s.isFinished, isTrue);
    expect(s.currentItem, isNull);
    expect(s.overallProgress, 1.0);
  });

  test('التخطي اليدوي ينتقل للذكر التالي', () {
    final s = makeSession()..start(t0);
    s.skip(t0);
    expect(s.currentItem?.dhikrId, 'default_2');
    expect(s.index, 1);
  });

  test('الذكر المحدد بوقت ينتهي بانتهاء مدته', () {
    final s = SessionLogic([
      const SessionItem(dhikrId: 'default_1', count: 0, minutes: 5),
      const SessionItem(dhikrId: 'default_2', count: 10),
    ])
      ..start(t0);
    expect(s.checkTimeExpired(t0.add(const Duration(minutes: 4))), isFalse);
    expect(s.checkTimeExpired(t0.add(const Duration(minutes: 5))), isTrue);
    expect(s.currentItem?.dhikrId, 'default_2');
  });

  test('جلسة فارغة: منتهية فوراً', () {
    final s = SessionLogic([])..start(t0);
    expect(s.isEmpty, isTrue);
    expect(s.isFinished, isTrue);
  });
}
