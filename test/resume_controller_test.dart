// اختبار المتحكم للاستئناف بعد الإيقاف المؤقت — Controller resume test.
// يثبت أن resumeAuto يعيد العد فعلاً (مؤقت حقيقي بفاصل 0.3 ثانية).
// كُتب بعد أن أظهر الفحص الحي أن زر «استئناف» لا يزيد العدد.

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tasbih_app/data/models/settings.dart';
import 'package:tasbih_app/data/services/notification_service.dart';
import 'package:tasbih_app/data/services/share_service.dart';
import 'package:tasbih_app/data/services/sound_service.dart';
import 'package:tasbih_app/data/services/storage_service.dart';
import 'package:tasbih_app/data/services/vibration_service.dart';
import 'package:tasbih_app/data/services/wake_lock_service.dart';
import 'package:tasbih_app/features/counter/counter_controller.dart';

Future<CounterController> makeController() async {
  SharedPreferences.setMockInitialValues({});
  final storage = await StorageService.init();
  const settings = AppSettings();
  final controller = CounterController(
    storage: storage,
    sound: SoundService(settings),
    vibration: VibrationService(settings),
    wakeLock: WakeLockService(settings),
    notifications: const NotificationService(),
    share: const ShareService(),
  );
  await controller.load();
  return controller;
}

void main() {
  test('الاستئناف بعد الإيقاف المؤقت يعيد العد', () async {
    final c = await makeController();
    await c.setAutoInterval(0.3);
    await c.startAuto();
    await Future.delayed(const Duration(milliseconds: 800));
    final afterStart = c.counter.count;
    expect(afterStart, greaterThanOrEqualTo(2),
        reason: 'التشغيل نفسه يعد');

    await c.pauseAuto();
    expect(c.isAutoPaused, isTrue);
    final atPause = c.counter.count;
    await Future.delayed(const Duration(milliseconds: 700));
    expect(c.counter.count, atPause, reason: 'الإيقاف يجمد العد');

    await c.resumeAuto();
    expect(c.isAutoPaused, isFalse);
    expect(c.isAutoRunning, isTrue);
    await Future.delayed(const Duration(milliseconds: 800));
    expect(c.counter.count, greaterThan(atPause),
        reason: 'بعد الاستئناف يجب أن يزيد العدد');
    await c.stopAuto();
  }, timeout: const Timeout(Duration(seconds: 30)));

  test('بدء التلقائي مرتين لا ينشئ مؤقتين', () async {
    final c = await makeController();
    await c.setAutoInterval(0.3);
    await c.startAuto();
    await c.startAuto();
    await Future.delayed(const Duration(milliseconds: 700));
    // لو كان هناك مؤقتان لكان العدد ضعف المتوقع تقريباً.
    expect(c.counter.count, lessThanOrEqualTo(4));
    await c.stopAuto();
  }, timeout: const Timeout(Duration(seconds: 30)));
}
