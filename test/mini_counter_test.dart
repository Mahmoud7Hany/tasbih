// اختبارات العداد المصغر — Mini counter tests.
// منطق خالص فقط (اختيار الوضع، دمج IndexedDB، حقول الإعدادات):
// لا واجهات متصفح هنا، فتشتغل في `flutter test` العادي.

import 'package:flutter_test/flutter_test.dart';
import 'package:tasbih_app/core/logic/mini_counter_logic.dart';
import 'package:tasbih_app/data/models/settings.dart';
import 'package:tasbih_app/data/services/mini_counter_service.dart';

void main() {
  group('حقول إعدادات العداد المصغر', () {
    test('الافتراضي: العائم والبالون مقفولان', () {
      const s = AppSettings();
      expect(s.floatEnabled, isFalse);
      expect(s.bubbleEnabled, isFalse);
    });

    test('round-trip: القيمتان تُحفظان وتُسترجعان', () {
      const s = AppSettings(floatEnabled: true, bubbleEnabled: true);
      final restored =
          AppSettings.fromJson(s.toJsonString());
      expect(restored.floatEnabled, isTrue);
      expect(restored.bubbleEnabled, isTrue);
      // باقي الإعدادات لا تتأثر.
      expect(restored.wakeLockEnabled, isFalse);
      expect(restored.dailyGoal, 1000);
    });

    test('fromJson متسامح: قيم تالفة ترجع للافتراضي', () {
      final restored = AppSettings.fromJson(
          '{"floatEnabled": "yes", "bubbleEnabled": 123}');
      expect(restored.floatEnabled, isFalse);
      expect(restored.bubbleEnabled, isFalse);
    });

    test('fromJson متسامح: JSON تالف كلياً يرجع للافتراضي', () {
      final restored = AppSettings.fromJson('{{{تالف');
      expect(restored.floatEnabled, isFalse);
      expect(restored.bubbleEnabled, isFalse);
    });

    test('إعدادات قديمة بلا الحقلين تُقرأ افتراضياً مقفولة', () {
      final restored =
          AppSettings.fromJson('{"dailyGoal": 500}');
      expect(restored.floatEnabled, isFalse);
      expect(restored.bubbleEnabled, isFalse);
      expect(restored.dailyGoal, 500);
    });
  });

  group('اختيار الوضع حسب الدعم', () {
    test('نافذة PiP أولاً لو مدعومة', () {
      expect(
          pickMiniMode(
              documentPip: true, videoPip: true, notification: true),
          MiniMode.documentPip);
    });

    test('فيديو PiP لو نافذة PiP غير مدعومة', () {
      expect(
          pickMiniMode(
              documentPip: false, videoPip: true, notification: true),
          MiniMode.videoPip);
    });

    test('إشعار ثابت احتياطي فقط لو الـ PiP غير مدعوم', () {
      expect(
          pickMiniMode(
              documentPip: false, videoPip: false, notification: true),
          MiniMode.notification);
    });

    test('لا وضع لو لا شيء مدعوم', () {
      expect(
          pickMiniMode(
              documentPip: false, videoPip: false, notification: false),
          MiniMode.none);
    });
  });

  group('دمج حالة IndexedDB (الأحدث يكسب)', () {
    test('حالة بعيدة أحدث وعدد أكبر: الفرق يُطبَّق', () {
      expect(
          mergeMiniDelta(
              localCount: 10,
              localUpdatedAtMs: 1000,
              remoteCount: 13,
              remoteUpdatedAtMs: 2000),
          3);
    });

    test('حالة بعيدة أقدم: لا فرق', () {
      expect(
          mergeMiniDelta(
              localCount: 10,
              localUpdatedAtMs: 2000,
              remoteCount: 13,
              remoteUpdatedAtMs: 1000),
          0);
    });

    test('نفس الوقت: لا فرق (تجنب التطبيق المزدوج)', () {
      expect(
          mergeMiniDelta(
              localCount: 10,
              localUpdatedAtMs: 1000,
              remoteCount: 13,
              remoteUpdatedAtMs: 1000),
          0);
    });

    test('حالة بعيدة أحدث وعدد أقل (تصفير): فرق سالب', () {
      expect(
          mergeMiniDelta(
              localCount: 10,
              localUpdatedAtMs: 1000,
              remoteCount: 4,
              remoteUpdatedAtMs: 2000),
          -6);
    });

    test('نفس العدد: فرق صفر حتى لو أحدث', () {
      expect(
          mergeMiniDelta(
              localCount: 10,
              localUpdatedAtMs: 1000,
              remoteCount: 10,
              remoteUpdatedAtMs: 2000),
          0);
    });
  });

  group('نص حالة العداد المصغر', () {
    test('مقفول من المفتاح', () {
      expect(
          miniStatusText(
              enabled: false,
              activeMode: MiniMode.none,
              anySupported: true),
          'مغلق');
    });

    test('مفتوح بأنواعه الثلاثة', () {
      expect(
          miniStatusText(
              enabled: true,
              activeMode: MiniMode.documentPip,
              anySupported: true),
          'مفتوح: نافذة عائمة');
      expect(
          miniStatusText(
              enabled: true,
              activeMode: MiniMode.videoPip,
              anySupported: true),
          'مفتوح: نافذة فيديو عائمة');
      expect(
          miniStatusText(
              enabled: true,
              activeMode: MiniMode.notification,
              anySupported: true),
          'مفتوح: إشعار ثابت');
    });

    test('مفتوح التفضيل لكن النافذة مغلقة: إرشاد للزر', () {
      expect(
          miniStatusText(
              enabled: true,
              activeMode: MiniMode.none,
              anySupported: true),
          contains('عداد عائم'));
    });

    test('غير مدعوم إطلاقاً', () {
      expect(
          miniStatusText(
              enabled: true,
              activeMode: MiniMode.none,
              anySupported: false),
          'غير مدعوم في هذا المتصفح');
    });
  });

  group('إغلاق النافذة من الخارج يطفي المفتاح (إصلاح 2026-12-03)', () {
    test('نص الحالة يقرأ الإعدادات المُمرَّرة للخدمة', () {
      final service = MiniCounterService();
      service.updateSettings(const AppSettings(floatEnabled: true));
      service.activeMode = MiniMode.videoPip;
      expect(service.statusText, 'مفتوح: نافذة فيديو عائمة');
      service.activeMode = MiniMode.none;
      // في بيئة الاختبار (stub) لا شيء مدعوم، فالنص «غير مدعوم» —
      // المهم أنه لم يعد «مغلق» بعد تمرير التفضيل.
      expect(service.statusText, 'غير مدعوم في هذا المتصفح');
      service.updateSettings(const AppSettings(floatEnabled: false));
      expect(service.statusText, 'مغلق');
    });

    test('markClosed (زر X) ينادي onExternalClose', () {
      final service = MiniCounterService();
      service.activeMode = MiniMode.videoPip;
      var called = false;
      service.onExternalClose = () => called = true;
      service.markClosed();
      expect(service.activeMode, MiniMode.none);
      expect(called, isTrue);
    });

    test('markClosed بلا وضع نشط لا ينادي شيئاً', () {
      final service = MiniCounterService();
      var called = false;
      service.onExternalClose = () => called = true;
      service.markClosed();
      expect(called, isFalse);
    });

    test('زر «إغلاق» داخل النافذة ينادي onExternalClose', () {
      final service = MiniCounterService();
      service.activeMode = MiniMode.documentPip;
      var called = false;
      service.onExternalClose = () => called = true;
      service.handleExternalAction('close');
      expect(called, isTrue);
    });

    test('بلا onExternalClose: close يغلق الوضع فقط', () async {
      final service = MiniCounterService();
      service.activeMode = MiniMode.videoPip;
      service.handleExternalAction('close');
      // disable() غير متزامن (ينتظر إغلاق المتصفح أولاً).
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(service.activeMode, MiniMode.none);
    });
  });

  group('حجم النافذة العائمة (إصلاح 2026-12-03)', () {
    test('أبعاد canvas الفيديو للثلاثة', () {
      expect(pipCanvasSize(MiniPipSize.small), (width: 640, height: 360));
      expect(pipCanvasSize(MiniPipSize.medium), (width: 640, height: 480));
      expect(pipCanvasSize(MiniPipSize.large), (width: 600, height: 600));
    });

    test('نسب أبعاد canvas داخل حد Chromium [1/2.39, 2.39]', () {
      for (final size in MiniPipSize.values) {
        final d = pipCanvasSize(size);
        final ratio = d.width / d.height;
        expect(ratio, greaterThanOrEqualTo(1 / 2.39));
        expect(ratio, lessThanOrEqualTo(2.39));
      }
    });

    test('أبعاد نافذة document PiP: كبير > متوسط > صغير', () {
      final s = pipWindowSize(MiniPipSize.small);
      final m = pipWindowSize(MiniPipSize.medium);
      final l = pipWindowSize(MiniPipSize.large);
      expect(s, (width: 380, height: 230));
      expect(m, (width: 480, height: 320));
      expect(l, (width: 560, height: 440));
      expect(l.width, greaterThan(m.width));
      expect(m.width, greaterThan(s.width));
      expect(l.height, greaterThan(m.height));
      expect(m.height, greaterThan(s.height));
    });

    test('round-trip لإعداد miniPipSize', () {
      const s = AppSettings(miniPipSize: MiniPipSize.small);
      final restored = AppSettings.fromJson(s.toJsonString());
      expect(restored.miniPipSize, MiniPipSize.small);
      const m = AppSettings(miniPipSize: MiniPipSize.medium);
      expect(AppSettings.fromJson(m.toJsonString()).miniPipSize,
          MiniPipSize.medium);
    });

    test('من الإعدادات الافتراضية: الحجم كبير', () {
      expect(const AppSettings().miniPipSize, MiniPipSize.large);
    });

    test('fromJson بقيمة تالفة يرجع large', () {
      final restored =
          AppSettings.fromJson('{"miniPipSize": "ضخم"}');
      expect(restored.miniPipSize, MiniPipSize.large);
    });

    test('افتراضيات MiniSnapshot: pipSize large وgoal صفر', () {
      const snap = MiniSnapshot(
        count: 5,
        countText: '٥',
        dhikrText: 'سبحان الله',
        dhikrId: 'default_1',
        autoRunning: false,
        autoPaused: false,
        primary: 0xFF0E7C5B,
        container: 0xFFD0E8DD,
        onContainer: 0xFF0B3D2E,
        surface: 0xFFFFFFFF,
        updatedAtMs: 1700000000000,
        useArabicDigits: true,
      );
      expect(snap.pipSize, MiniPipSize.large);
      expect(snap.goal, 0);
    });
  });

  group('لقطة MiniSnapshot', () {
    const snap = MiniSnapshot(
      count: 33,
      countText: '٣٣',
      dhikrText: 'سبحان الله',
      dhikrId: 'default_1',
      autoRunning: false,
      autoPaused: false,
      primary: 0xFF0E7C5B,
      container: 0xFFD0E8DD,
      onContainer: 0xFF0B3D2E,
      surface: 0xFFFFFFFF,
      updatedAtMs: 1700000000000,
      useArabicDigits: true,
    );

    test('خريطة IndexedDB فيها الحقول اللازمة للدمج', () {
      final map = snap.toIdbMap();
      expect(map['count'], 33);
      expect(map['dhikrId'], 'default_1');
      expect(map['updatedAtMs'], 1700000000000);
      expect(map['active'], isTrue);
      expect(map['useArabicDigits'], isTrue);
    });

    test('خريطة رسالة الـ SW فيها النوع والعدد', () {
      final map = snap.toSwMap();
      expect(map['type'], 'tasbih-mini-show');
      expect(map['count'], 33);
      expect(map['countText'], '٣٣');
      expect(map['dhikrText'], 'سبحان الله');
    });
  });
}
