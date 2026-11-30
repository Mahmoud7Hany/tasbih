// اختبارات المؤقت التلقائي — Auto-timer tests.
// تعارض مؤقتين، الإيقاف والاستئناف، السلوك في الخلفية، تعويض الوقت.

import 'package:flutter_test/flutter_test.dart';
import 'package:tasbih_app/core/logic/auto_timer.dart';

void main() {
  final t0 = DateTime(2026, 11, 30, 10, 0, 0);

  group('تعارض مؤقتين', () {
    test('بدء المؤقت مرتين لا ينشئ مؤقتاً ثانياً', () {
      final timer = AutoTimer(interval: const Duration(seconds: 1));
      expect(timer.start(t0), isTrue);
      expect(timer.start(t0), isFalse); // الثاني مرفوض
      expect(timer.isRunning, isTrue);
    });

    test('بعد الإيقاف الكامل يمكن البدء من جديد', () {
      final timer = AutoTimer(interval: const Duration(seconds: 1));
      timer.start(t0);
      timer.stop();
      expect(timer.isStopped, isTrue);
      expect(timer.start(t0), isTrue);
    });
  });

  group('إيقاف مؤقت واستئناف', () {
    test('الإيقاف المؤقت يوقف التكات، والاستئناف يكمل', () {
      final timer = AutoTimer(interval: const Duration(seconds: 1));
      timer.start(t0);
      expect(timer.pause(t0.add(const Duration(seconds: 2))), isTrue);
      expect(timer.isPaused, isTrue);
      expect(timer.isTickDue(t0.add(const Duration(seconds: 5))), isFalse);
      expect(timer.resume(t0.add(const Duration(seconds: 5))), isTrue);
      expect(timer.isRunning, isTrue);
      expect(timer.isTickDue(t0.add(const Duration(seconds: 5))), isFalse);
      expect(timer.isTickDue(t0.add(const Duration(seconds: 6))), isTrue);
    });

    test('إيقاف مؤقت لمؤقت متوقف يرجع false', () {
      final timer = AutoTimer(interval: const Duration(seconds: 1));
      expect(timer.pause(t0), isFalse);
      expect(timer.resume(t0), isFalse);
    });
  });

  group('السلوك في الخلفية وتعويض الوقت', () {
    test('تكة مستحقة بعد مرور الفاصل', () {
      final timer = AutoTimer(interval: const Duration(seconds: 2));
      timer.start(t0);
      expect(timer.isTickDue(t0.add(const Duration(milliseconds: 1999))),
          isFalse);
      expect(timer.isTickDue(t0.add(const Duration(seconds: 2))), isTrue);
    });

    test('تعويض 10 ثوانٍ بفاصل ثانية = 10 تكات', () {
      final timer = AutoTimer(interval: const Duration(seconds: 1));
      timer.start(t0);
      final missed = timer.catchUp(t0.add(const Duration(seconds: 10)));
      expect(missed, 10);
      // بعد التعويض لا توجد تكات فائتة أخرى.
      expect(timer.catchUp(t0.add(const Duration(seconds: 10))), 0);
    });

    test('تعويض الغياب الطويل محدود بـ 1000 تكة', () {
      final timer = AutoTimer(interval: const Duration(seconds: 1));
      timer.start(t0);
      final missed = timer.catchUp(t0.add(const Duration(hours: 5)));
      expect(missed, 1000);
    });

    test('لا تعويض والمؤقت متوقف مؤقتاً', () {
      final timer = AutoTimer(interval: const Duration(seconds: 1));
      timer.start(t0);
      timer.pause(t0);
      expect(timer.catchUp(t0.add(const Duration(seconds: 30))), 0);
    });

    test('لا تعويض لو مر أقل من فاصل واحد', () {
      final timer = AutoTimer(interval: const Duration(seconds: 2));
      timer.start(t0);
      expect(timer.catchUp(t0.add(const Duration(milliseconds: 1500))), 0);
    });
  });
}
