// اختبارات منطق أندرويد (المرحلة الأولى من الـ APK).
// أزرار الإشعار الثابت (قاعدة مفيش -1)، مقاسات النافذة العائمة،
// ونص حالة وضع الـ overlay، وتطبيق التكات التلقائية المشترك
// (يستخدمه المتحكم في الواجهة ومعالج مهمة الخلفية في الخدمة).
// منطق Dart خالص — لا يتطلب جهازاً.

import 'package:flutter/services.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasbih_app/core/logic/auto_tick_applier.dart';
import 'package:tasbih_app/core/logic/counter_logic.dart';
import 'package:tasbih_app/core/logic/mini_counter_logic.dart';
import 'package:tasbih_app/core/logic/session_logic.dart';
import 'package:tasbih_app/data/models/dhikr.dart';
import 'package:tasbih_app/data/services/android_counter_service.dart';

void main() {
  group('أزرار الإشعار الثابت — +1 وتشغيل/إيقاف فقط', () {
    test('زرّان فقط: +1 وتشغيل التلقائي', () {
      final buttons = androidNotificationButtons(
        autoRunning: false,
        autoPaused: false,
      );
      expect(buttons.length, 2);
      expect(buttons[0].id, 'tap');
      expect(buttons[0].text, '+1');
      expect(buttons[1].id, 'autoToggle');
      expect(buttons[1].text, 'تشغيل التلقائي');
    });

    test('نص زر التبديل يتغير مع حالة التلقائي', () {
      expect(
        androidNotificationButtons(autoRunning: true, autoPaused: false)[1]
            .text,
        'إيقاف مؤقت',
      );
      expect(
        androidNotificationButtons(autoRunning: false, autoPaused: true)[1]
            .text,
        'استئناف',
      );
    });

    test('الحارس: الأزرار الحقيقية بلا أي إنقاص', () {
      for (final state in [
        (false, false),
        (true, false),
        (false, true),
      ]) {
        final buttons = androidNotificationButtons(
          autoRunning: state.$1,
          autoPaused: state.$2,
        );
        expect(androidButtonsContainDecrement(buttons), isFalse);
      }
    });

    test('الحارس يكشف زر تراجع/إنقاص مزيّف', () {
      expect(
        androidButtonsContainDecrement([
          const NotificationButton(id: 'tap', text: '+1'),
          const NotificationButton(id: 'undo', text: 'تراجع'),
        ]),
        isTrue,
      );
      expect(
        androidButtonsContainDecrement([
          const NotificationButton(id: 'tap', text: '+1'),
          const NotificationButton(id: 'minus', text: '-1'),
        ]),
        isTrue,
      );
      expect(
        androidButtonsContainDecrement([
          const NotificationButton(id: 'tap', text: '+1'),
          const NotificationButton(id: 'autoToggle', text: 'تشغيل −1'),
        ]),
        isTrue,
      );
    });
  });

  group('مقاسات النافذة العائمة من miniPipSize', () {
    test('المقاسات بالـ dp ثابتة ومتدرجة', () {
      expect(overlaySizeDp(MiniPipSize.small), (width: 250, height: 210));
      expect(overlaySizeDp(MiniPipSize.medium), (width: 310, height: 260));
      expect(overlaySizeDp(MiniPipSize.large), (width: 370, height: 310));
      final small = overlaySizeDp(MiniPipSize.small);
      final medium = overlaySizeDp(MiniPipSize.medium);
      final large = overlaySizeDp(MiniPipSize.large);
      expect(large.width * large.height, greaterThan(medium.width * medium.height));
      expect(medium.width * medium.height, greaterThan(small.width * small.height));
      // النافذة الأصغر ما زالت أعرض من 200dp: شريط الأدوات العلوي
      // (زر إغلاق 48 + منطقة سحب + 3 أزرار حجم) يحتاج ~160dp على الأقل.
      expect(small.width, greaterThanOrEqualTo(200));
      expect(small.height, greaterThanOrEqualTo(200));
    });

    test('التحويل لبكسلات حسب كثافة الشاشة', () {
      expect(overlaySizePx(MiniPipSize.large, 2.0), (width: 740, height: 620));
      expect(overlaySizePx(MiniPipSize.small, 2.75), (width: 688, height: 578));
      // كثافة غير صالحة تُعامل كـ 1.
      expect(overlaySizePx(MiniPipSize.medium, 0), (width: 310, height: 260));
    });

    test('نص حالة وضع الـ overlay', () {
      expect(
        miniStatusText(
          enabled: true,
          activeMode: MiniMode.androidOverlay,
          anySupported: true,
        ),
        'مفتوح: نافذة عائمة فوق التطبيقات',
      );
      expect(
        miniStatusText(
          enabled: false,
          activeMode: MiniMode.androidOverlay,
          anySupported: true,
        ),
        'مغلق',
      );
    });
  });

  group('applyAutoTicks — التكات التلقائية المشتركة', () {
    final now = DateTime(2026, 12, 3, 10, 0, 0);

    CounterLogic counterWithTarget(int target) {
      final c = CounterLogic();
      c.setTarget(target);
      return c;
    }

    test('ذكر واحد: تكات أقل من الهدف تُطبق بلا اكتمال', () {
      final counter = counterWithTarget(33);
      final records = <(int, String)>[];
      final outcome = applyAutoTicks(
        counter: counter,
        session: null,
        ticks: 10,
        now: now,
        currentDhikrId: 'd1',
        onRecordSession: (count, id) => records.add((count, id)),
      );
      expect(outcome.applied, 10);
      expect(counter.count, 10);
      expect(outcome.singleCompleted, isFalse);
      expect(records, isEmpty);
    });

    test('ذكر واحد: التكات تتوقف عند الهدف وتسجّل الاكتمال مرة واحدة', () {
      final counter = counterWithTarget(3);
      final records = <(int, String)>[];
      final outcome = applyAutoTicks(
        counter: counter,
        session: null,
        ticks: 5,
        now: now,
        currentDhikrId: 'd1',
        onRecordSession: (count, id) => records.add((count, id)),
      );
      expect(outcome.applied, 3);
      expect(counter.count, 3);
      expect(outcome.singleCompleted, isTrue);
      expect(records, [(3, 'd1')]);
    });

    test('ذكر مفتوح: كل التكات تُطبق بلا اكتمال', () {
      final counter = counterWithTarget(0);
      final outcome = applyAutoTicks(
        counter: counter,
        session: null,
        ticks: 7,
        now: now,
        currentDhikrId: 'd1',
        onRecordSession: (count, id) {},
      );
      expect(outcome.applied, 7);
      expect(counter.count, 7);
      expect(outcome.singleCompleted, isFalse);
    });

    test('جلسة [2,2]: تكتان تنتقلان للذكر التالي وتسجّلان الأول', () {
      final counter = counterWithTarget(2);
      final session = SessionLogic([
        const SessionItem(dhikrId: 'd1', count: 2),
        const SessionItem(dhikrId: 'd2', count: 2),
      ])..start(now);
      final records = <(int, String)>[];
      final outcome = applyAutoTicks(
        counter: counter,
        session: session,
        ticks: 2,
        now: now,
        currentDhikrId: 'd1',
        onRecordSession: (count, id) => records.add((count, id)),
      );
      expect(outcome.applied, 2);
      expect(outcome.sessionAdvanced, isTrue);
      expect(outcome.nextDhikrId, 'd2');
      expect(outcome.nextItemCount, 2);
      expect(outcome.sessionFinished, isFalse);
      expect(records, [(2, 'd1')]);
      // العداد اتصفّر للعنصر الجديد.
      expect(counter.count, 0);
      expect(session.currentItem?.dhikrId, 'd2');
    });

    test('جلسة [2,2]: الفائض يكمل العنصرين وينهي الجلسة', () {
      final counter = counterWithTarget(2);
      final session = SessionLogic([
        const SessionItem(dhikrId: 'd1', count: 2),
        const SessionItem(dhikrId: 'd2', count: 2),
      ])..start(now);
      final records = <(int, String)>[];
      final outcome = applyAutoTicks(
        counter: counter,
        session: session,
        ticks: 5,
        now: now,
        currentDhikrId: 'd1',
        onRecordSession: (count, id) => records.add((count, id)),
      );
      expect(outcome.applied, 4);
      expect(outcome.sessionFinished, isTrue);
      expect(records, [(2, 'd1'), (2, 'd2')]);
      expect(session.isFinished, isTrue);
    });

    test('عنصر محدد بوقت منتهٍ يُتخطى بلا تسجيل', () {
      final counter = counterWithTarget(2);
      final session = SessionLogic([
        const SessionItem(dhikrId: 't1', count: 0, minutes: 1),
        const SessionItem(dhikrId: 'd2', count: 2),
      ])..start(now.subtract(const Duration(minutes: 2)));
      final records = <(int, String)>[];
      final outcome = applyAutoTicks(
        counter: counter,
        session: session,
        ticks: 2,
        now: now,
        currentDhikrId: 't1',
        onRecordSession: (count, id) => records.add((count, id)),
      );
      // العنصر المنتهي لا يُسجَّل، والتكتان تذهبان للعنصر التالي.
      expect(records, [(2, 'd2')]);
      expect(outcome.sessionAdvanced, isTrue);
      expect(outcome.nextDhikrId, 'd2');
      expect(outcome.sessionFinished, isTrue);
      expect(outcome.applied, 2);
    });
  });

  // بروتوكول قناة المضيف الأصلي (tasbih/overlay_host): أسماء الطرق
  // والوسائط التي يتوقعها TasbihOverlayHost.kt — أي تغيير فيها
  // يكسر النافذة على الجهاز. القناة مُحاكاة هنا (بلا Kotlin).
  group('قناة المضيف الأصلي للنافذة العائمة', () {
    const channel = MethodChannel('tasbih/overlay_host');

    testWidgets('show/update/resize/close ترسل أسماء الطرق والبكسلات الصحيحة',
        (tester) async {
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return true;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final host = TasbihOverlayHostChannel();
      expect(
        await host.showOverlay(
          widthPx: 500,
          heightPx: 420,
          state: {'count': 3, 'countText': '٣'},
        ),
        isTrue,
      );
      await host.updateOverlay({'count': 4});
      await host.resizeOverlay(widthPx: 620, heightPx: 520);
      await host.closeOverlay();

      expect(
        calls.map((c) => c.method).toList(),
        ['showOverlay', 'updateOverlay', 'resizeOverlay', 'closeOverlay'],
      );
      final showArgs = calls[0].arguments as Map;
      expect(showArgs['widthPx'], 500);
      expect(showArgs['heightPx'], 420);
      expect((showArgs['state'] as Map)['count'], 3);
      final resizeArgs = calls[2].arguments as Map;
      expect(resizeArgs['widthPx'], 620);
      expect(resizeArgs['heightPx'], 520);
    });

    testWidgets('غياب المضيف يرجع قيماً آمنة ولا يرمي', (tester) async {
      // بلا محاكاة أصلاً، رسالة القناة تذهب لمحرك الاختبار ولا يرد
      // عليها أحد فتعلّق للأبد — لذا نحاكي الغياب برمي
      // MissingPluginException كما يفعل المحرك الحقيقي.
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        throw MissingPluginException(
          'No implementation found for method ${call.method} '
          'on channel tasbih/overlay_host',
        );
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });
      final host = TasbihOverlayHostChannel();
      expect(await host.checkOverlayPermission(), isFalse);
      expect(await host.requestOverlayPermission(), isFalse);
      expect(
        await host.showOverlay(widthPx: 1, heightPx: 1, state: const {}),
        isFalse,
      );
      // update/resize/close بلا مضيف: تكمل بصمت.
      await host.updateOverlay(const {});
      await host.resizeOverlay(widthPx: 1, heightPx: 1);
      await host.closeOverlay();
    });
  });
}
