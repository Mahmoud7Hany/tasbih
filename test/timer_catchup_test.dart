// اختبارات التعويض بعد الغياب واسترجاع الجلسة — Catch-up & restore.
// حساب العدد المتوقع من (وقت البداية + الفاصل + الوقت الفائت)،
// بما فيه تجاوز الحد والانتقال للذكر التالي، واسترجاع الجلسة
// بعد إعادة التشغيل من الحالة المحفوظة.

import 'package:flutter_test/flutter_test.dart';
import 'package:tasbih_app/core/logic/counter_logic.dart';
import 'package:tasbih_app/core/logic/session_logic.dart';
import 'package:tasbih_app/core/logic/timer_engine.dart';
import 'package:tasbih_app/data/models/dhikr.dart';

void main() {
  final start = DateTime(2026, 11, 30, 10, 0, 0);

  group('حساب التكات الفائتة من ساعة الحائط', () {
    test('10 ثوانٍ غياب بفاصل ثانية = 10 تكات', () {
      expect(
        computeMissedTicks(
            lastTickAt: start,
            now: start.add(const Duration(seconds: 10)),
            intervalMs: 1000),
        10,
      );
    });

    test('7.5 ثوانٍ بفاصل 0.5 ثانية = 15 تكة', () {
      expect(
        computeMissedTicks(
            lastTickAt: start,
            now: start.add(const Duration(milliseconds: 7500)),
            intervalMs: 500),
        15,
      );
    });

    test('غياب 90 ثانية بفاصل ثانيتين = 45 تكة', () {
      expect(
        computeMissedTicks(
            lastTickAt: start,
            now: start.add(const Duration(seconds: 90)),
            intervalMs: 2000),
        45,
      );
    });

    test('أقل من فاصل واحد = صفر', () {
      expect(
        computeMissedTicks(
            lastTickAt: start,
            now: start.add(const Duration(milliseconds: 800)),
            intervalMs: 1000),
        0,
      );
    });

    test('وقت سالب (ساعة رجعت) = صفر وليس سالباً', () {
      expect(
        computeMissedTicks(
            lastTickAt: start,
            now: start.subtract(const Duration(seconds: 5)),
            intervalMs: 1000),
        0,
      );
    });
  });

  group('تجاوز الحد أثناء التعويض', () {
    test('التعويض يحترم الحد 33 ولا يتجاوزه', () {
      final counter = CounterLogic()..setTarget(33);
      counter.setCount(30);
      final missed = computeMissedTicks(
        lastTickAt: start,
        now: start.add(const Duration(seconds: 10)),
        intervalMs: 1000,
      );
      final apply = missed.clamp(0, counter.remaining);
      for (var i = 0; i < apply; i++) {
        counter.autoTick();
      }
      expect(counter.count, 33);
      expect(counter.isComplete, isTrue);
    });

    test('التعويض في جلسة متسلسلة ينتقل للذكر التالي بالفائض', () {
      final session = SessionLogic([
        const SessionItem(dhikrId: 'default_1', count: 3),
        const SessionItem(dhikrId: 'default_2', count: 5),
      ])
        ..start(start);
      // 8 تكات فائتة: 3 تكمل الأول، و5 تكمل الثاني.
      var remaining = 8;
      while (remaining > 0 && !session.isFinished) {
        final item = session.currentItem!;
        final need = item.count - session.currentCount;
        final apply = remaining.clamp(0, need);
        for (var i = 0; i < apply; i++) {
          session.recordTap(start);
        }
        remaining -= apply;
      }
      expect(session.isFinished, isTrue);
      expect(remaining, 0);
    });
  });

  group('استرجاع الجلسة بعد إعادة التشغيل', () {
    test('حالة التشغيل التلقائي تُحفظ JSON وتُسترجع كاملة', () {
      final state = AutoRunState(
        startedAt: start,
        lastTickAt: start.add(const Duration(seconds: 5)),
        intervalMs: 1000,
        countAtStart: 12,
        dhikrId: 'default_2',
        target: 33,
      );
      final restored =
          AutoRunState.fromJsonString(state.toJsonString());
      expect(restored, isNotNull);
      expect(restored!.dhikrId, 'default_2');
      expect(restored.countAtStart, 12);
      expect(restored.intervalMs, 1000);
      expect(restored.target, 33);
    });

    test('حالة تالفة ترجع null (لا استئناف خاطئ)', () {
      expect(AutoRunState.fromJsonString('{broken'), isNull);
      expect(AutoRunState.fromJsonString(''), isNull);
      expect(AutoRunState.fromJsonString(null), isNull);
      expect(
          AutoRunState.fromJsonString('{"intervalMs": 5}'), isNull);
    });

    test('من lastTickAt المحفوظ نحسب الفائت عند الفتح من جديد', () {
      final state = AutoRunState(
        startedAt: start,
        lastTickAt: start.add(const Duration(seconds: 5)),
        intervalMs: 1000,
        countAtStart: 12,
        dhikrId: 'default_1',
        target: 33,
      );
      // المستخدم رجع بعد 20 ثانية من آخر تكة محفوظة.
      final reopenedAt = start.add(const Duration(seconds: 25));
      final missed = computeMissedTicks(
        lastTickAt: state.lastTickAt,
        now: reopenedAt,
        intervalMs: state.intervalMs,
      );
      expect(missed, 20);
      expect(state.countAtStart + missed, 32);
    });

    test('محرك المؤقت يحسب المستحق من ساعة الحائط لا من عدّ التكات', () {
      final engine = TimerEngine(
          interval: const Duration(seconds: 1));
      engine.start(start);
      // كأن التبويب اتجمّد 30 ثانية ثم رجع.
      final due = engine.dueTicks(start.add(const Duration(seconds: 30)));
      expect(due, 30);
      // التكة التالية فوراً: لا شيء مستحق.
      expect(engine.dueTicks(start.add(const Duration(seconds: 30))), 0);
    });
  });
}
