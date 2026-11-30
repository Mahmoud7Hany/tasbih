// اختبارات منطق العداد — Counter logic tests.
// العد، الحد، التراجع (واحدة و10)، debounce للضغط السريع.

import 'package:flutter_test/flutter_test.dart';
import 'package:tasbih_app/core/logic/counter_logic.dart';

void main() {
  group('العد والحد', () {
    test('ضغطة واحدة تزيد العدد 1', () {
      final c = CounterLogic();
      expect(c.tap(nowMs: 1000), isTrue);
      expect(c.count, 1);
    });

    test('يتوقف عند الحد ولا يتجاوزه', () {
      final c = CounterLogic()..setTarget(33);
      for (var i = 0; i < 50; i++) {
        c.tap(nowMs: 1000 + i * 100);
      }
      expect(c.count, 33);
      expect(c.isComplete, isTrue);
      expect(c.remaining, 0);
    });

    test('عداد مفتوح (هدف 0) لا يكتمل أبداً', () {
      final c = CounterLogic()..setTarget(0);
      for (var i = 0; i < 100; i++) {
        c.tap(nowMs: 1000 + i * 100);
      }
      expect(c.count, 100);
      expect(c.isComplete, isFalse);
      expect(c.isOpen, isTrue);
    });

    test('نسبة التقدم والمتبقي صحيحة', () {
      final c = CounterLogic()..setTarget(100);
      c.setCount(25);
      expect(c.progress, 0.25);
      expect(c.remaining, 75);
    });
  });

  group('التراجع', () {
    test('تراجع يشيل آخر ضغطة', () {
      final c = CounterLogic();
      c.tap(nowMs: 1000);
      c.tap(nowMs: 1200);
      expect(c.undo(), isTrue);
      expect(c.count, 1);
    });

    test('تراجع بدون تاريخ يرجع false', () {
      final c = CounterLogic();
      expect(c.undo(), isFalse);
    });

    test('الضغط الطويل يشيل آخر 10', () {
      final c = CounterLogic();
      for (var i = 0; i < 15; i++) {
        c.tap(nowMs: 1000 + i * 100);
      }
      expect(c.undoMany(10), 10);
      expect(c.count, 5);
    });

    test('تراجع 10 من أقل من 10 يشيل الموجود فقط', () {
      final c = CounterLogic();
      for (var i = 0; i < 4; i++) {
        c.tap(nowMs: 1000 + i * 100);
      }
      expect(c.undoMany(10), 4);
      expect(c.count, 0);
    });
  });

  group('الضغط السريع (debounce)', () {
    test('ضغطتان خلال أقل من 50ms: الثانية تُتجاهل', () {
      final c = CounterLogic();
      expect(c.tap(nowMs: 1000), isTrue);
      expect(c.tap(nowMs: 1020), isFalse);
      expect(c.count, 1);
    });

    test('ضغطة بعد 50ms تُحتسب', () {
      final c = CounterLogic();
      expect(c.tap(nowMs: 1000), isTrue);
      expect(c.tap(nowMs: 1060), isTrue);
      expect(c.count, 2);
    });

    test('المؤقت التلقائي لا يتأثر بالـ debounce', () {
      final c = CounterLogic();
      expect(c.autoTick(), isTrue);
      expect(c.autoTick(), isTrue);
      expect(c.count, 2);
    });

    test('إعادة الضبط تصفّر العدد والتاريخ', () {
      final c = CounterLogic();
      c.tap(nowMs: 1000);
      c.reset();
      expect(c.count, 0);
      expect(c.canUndo, isFalse);
    });
  });
}
