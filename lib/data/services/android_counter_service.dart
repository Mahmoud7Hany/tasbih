// خدمة العداد الأمامية في أندرويد (APK فقط).
// تدير: الخدمة الأمامية (flutter_foreground_task) + الإشعار الثابت
// + النافذة العائمة (flutter_overlay_window) + الصلاحيات.
// على غير أندرويد (ويب/اختبارات): كل الطرق ترجع بهدوء بلا عمل،
// فلا تكسر بناء الويب ولا اختبارات الوحدة.
//
// قاعدة صارمة: مفيش -1 في أي مكان — أزرار الإشعار +1 وتشغيل/إيقاف
// فقط، والنافذة زر +1 فقط، ولا يرتبط أي زر بإنقاص/تراجع.
// (زر «تراجع» داخل التطبيق نفسه خاصية قائمة ولا يمسها هذا الملف.)

import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart' as overlay;

import '../../core/logic/mini_counter_logic.dart';
import '../models/settings.dart';
import 'android_task_handler.dart';

/// هل نحن على أندرويد أصلي (وليس ويب ولا اختبار على لينكس)؟
bool get isAndroidApp =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

/// معرّف ثابت للخدمة الأمامية (يبقى ثابتاً عبر إعادة التشغيل).
const int androidServiceId = 1001;

/// أزرار الإشعار الثابت: +1 وتشغيل/إيقاف فقط — لا إنقاص أبداً.
/// يُبنى النص الثاني حسب حالة التلقائي (تشغيل/إيقاف مؤقت).
/// Buttons for the persistent notification: +1 and play/pause ONLY.
List<NotificationButton> androidNotificationButtons({
  required bool autoRunning,
  required bool autoPaused,
}) {
  final toggleText =
      autoRunning ? 'إيقاف مؤقت' : (autoPaused ? 'استئناف' : 'تشغيل التلقائي');
  return [
    const NotificationButton(id: 'tap', text: '+1'),
    NotificationButton(id: 'autoToggle', text: toggleText),
  ];
}

/// هل تحتوي الأزرار على أي إنقاص/تراجع؟ (حارس للقاعدة الصارمة).
bool androidButtonsContainDecrement(List<NotificationButton> buttons) {
  const forbiddenIds = {'undo', 'decrement', 'minus', 'down', '-1'};
  for (final b in buttons) {
    if (forbiddenIds.contains(b.id)) return true;
    if (b.text.contains('-') || b.text.contains('−')) return true;
  }
  return false;
}

class AndroidCounterService {
  bool _initialized = false;
  bool _running = false;
  bool _overlayOpen = false;
  Timer? _heartbeatTimer;

  /// أفعال قادمة من النافذة/الإشعار: 'tap' أو 'autoToggle'.
  void Function(String action)? onAction;

  /// أُغلقت النافذة من الخارج (زر X فيها): المفتاح يرجع مقفولاً.
  void Function()? onOverlayClosed;

  /// آخر حالة وصلت من مهمة الخلفية (للدمج عند الرجوع للمقدمة).
  void Function(Map<String, dynamic> state)? onTaskState;

  bool get isRunning => _running;
  bool get overlayOpen => _overlayOpen;

  /// تهيئة الخدمة (مرة واحدة عند بدء التطبيق على أندرويد).
  Future<void> init() async {
    if (!isAndroidApp || _initialized) return;
    try {
      FlutterForegroundTask.init(
        androidNotificationOptions: AndroidNotificationOptions(
          channelId: 'tasbih_counter',
          channelName: 'العداد',
          channelDescription: 'إشعار ثابت بعدّاد السبحة وأزراره',
          channelImportance: NotificationChannelImportance.LOW,
          priority: NotificationPriority.LOW,
          onlyAlertOnce: true,
          showWhen: false,
          enableVibration: false,
          playSound: false,
          visibility: NotificationVisibility.VISIBILITY_PUBLIC,
        ),
        iosNotificationOptions:
            const IOSNotificationOptions(showNotification: false),
        foregroundTaskOptions: ForegroundTaskOptions(
          eventAction: ForegroundTaskEventAction.repeat(500),
          autoRunOnBoot: true,
          autoRunOnMyPackageReplaced: true,
          allowWakeLock: true,
          allowAutoRestart: true,
        ),
      );
      FlutterForegroundTask.initCommunicationPort();
      FlutterForegroundTask.addTaskDataCallback(_onTaskData);
      overlay.FlutterOverlayWindow.overlayListener.listen(_onOverlayMessage);
      _initialized = true;
    } catch (_) {
      _initialized = false;
    }
  }

  /// كثافة الشاشة (لتحويل dp النافذة لبكسلات كما تطلب الإضافة).
  double get _density {
    try {
      final views = ui.PlatformDispatcher.instance.views;
      if (views.isNotEmpty) return views.first.devicePixelRatio;
    } catch (_) {}
    return 2.0;
  }

  // ---------- الصلاحيات ----------

  Future<bool> checkOverlayPermission() async {
    if (!isAndroidApp) return false;
    try {
      return await overlay.FlutterOverlayWindow.isPermissionGranted();
    } catch (_) {
      return false;
    }
  }

  /// يفتح صفحة إعدادات «العرض فوق التطبيقات» ويرجع true لو مُنح.
  Future<bool> requestOverlayPermission() async {
    if (!isAndroidApp) return false;
    try {
      final ok = await overlay.FlutterOverlayWindow.requestPermission();
      return ok ?? await checkOverlayPermission();
    } catch (_) {
      return false;
    }
  }

  Future<bool> checkNotificationPermission() async {
    if (!isAndroidApp) return false;
    try {
      return await FlutterForegroundTask.checkNotificationPermission() ==
          NotificationPermission.granted;
    } catch (_) {
      return false;
    }
  }

  /// يطلب إذن الإشعارات (أندرويد 13+)؛ الفشل لا يمنع تشغيل الخدمة.
  Future<bool> requestNotificationPermission() async {
    if (!isAndroidApp) return false;
    try {
      return await FlutterForegroundTask.requestNotificationPermission() ==
          NotificationPermission.granted;
    } catch (_) {
      return false;
    }
  }

  Future<bool> checkBatteryOptimizationIgnored() async {
    if (!isAndroidApp) return false;
    try {
      return await FlutterForegroundTask.isIgnoringBatteryOptimizations;
    } catch (_) {
      return false;
    }
  }

  /// يفتح صفحة إعدادات تجاهل تحسين البطارية للتطبيق.
  Future<bool> openBatteryOptimizationSettings() async {
    if (!isAndroidApp) return false;
    try {
      return await FlutterForegroundTask
          .openIgnoreBatteryOptimizationSettings();
    } catch (_) {
      return false;
    }
  }

  // ---------- التشغيل/الإيقاف ----------

  /// بدء الخدمة الأمامية + النافذة العائمة.
  /// يرجع رسالة خطأ عربية أو null عند النجاح.
  Future<String?> start(MiniSnapshot snap) async {
    if (!isAndroidApp) return 'غير متاح إلا على أندرويد';
    await init();
    if (_running) {
      await sync(snap);
      return null;
    }
    // إذن العرض فوق التطبيقات إلزامي للنافذة — يُطلب هنا بوضوح.
    if (!await checkOverlayPermission()) {
      final granted = await requestOverlayPermission();
      if (!granted) {
        return 'إذن «العرض فوق التطبيقات» مرفوض — فعّله من إعدادات '
            'التطبيق ثم أعد المحاولة';
      }
    }
    // إذن الإشعارات يُطلب بوضوح، لكن رفضه لا يمنع الخدمة.
    if (!await checkNotificationPermission()) {
      await requestNotificationPermission();
    }
    try {
      final result = await FlutterForegroundTask.startService(
        serviceId: androidServiceId,
        serviceTypes: const [ForegroundServiceTypes.specialUse],
        notificationTitle: snap.dhikrText,
        notificationText: 'العدد: ${snap.countText}',
        notificationButtons: androidNotificationButtons(
          autoRunning: snap.autoRunning,
          autoPaused: snap.autoPaused,
        ),
        callback: startAndroidCounterTask,
      );
      if (result is ServiceRequestFailure) {
        return 'تعذّر بدء الخدمة الأمامية: ${result.error}';
      }
      _running = true;
      // أرسل الحالة الحالية للمهمة فوراً (عدد/ذكر/هدف/فاصل).
      await _sendStateToTask(snap);
      await _showOverlay(snap);
      _startHeartbeat();
      return null;
    } catch (e) {
      return 'تعذّر بدء الخدمة الأمامية: $e';
    }
  }

  /// إيقاف الخدمة والنافذة.
  Future<void> stop() async {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    if (_overlayOpen) {
      try {
        await overlay.FlutterOverlayWindow.closeOverlay();
      } catch (_) {}
      _overlayOpen = false;
    }
    if (_running) {
      try {
        await FlutterForegroundTask.stopService();
      } catch (_) {}
      _running = false;
    }
  }

  /// مزامنة الحالة مع الإشعار والنافذة والمهمة بعد كل تغيير.
  Future<void> sync(MiniSnapshot snap) async {
    if (!isAndroidApp || !_running) return;
    try {
      await FlutterForegroundTask.updateService(
        notificationTitle: snap.dhikrText,
        notificationText: 'العدد: ${snap.countText}',
        notificationButtons: androidNotificationButtons(
          autoRunning: snap.autoRunning,
          autoPaused: snap.autoPaused,
        ),
      );
    } catch (_) {}
    await _sendStateToTask(snap);
    try {
      await overlay.FlutterOverlayWindow.shareData(_snapshotToMap(snap));
    } catch (_) {}
  }

  /// تغيير حجم النافذة حسب الإعداد (يسري فوراً لو مفتوحة).
  Future<void> resizeOverlay(MiniPipSize size) async {
    if (!isAndroidApp || !_overlayOpen) return;
    final px = overlaySizePx(size, _density);
    try {
      await overlay.FlutterOverlayWindow.resizeOverlay(px.width, px.height, true);
    } catch (_) {}
  }

  // ---------- تسليم التلقائي للخدمة والعكس ----------

  /// التطبيق راح للخلفية: الخدمة تتولى العد التلقائي من الحالة المحفوظة.
  Future<void> takeOverAuto() async {
    if (!isAndroidApp || !_running) return;
    _sendToTask({'type': 'background'});
  }

  /// التطبيق رجع للمقدمة: الخدمة توقف محركها وترسل حالتها النهائية.
  /// ينتظر الحالة النهائية حتى ثانية واحدة ثم يكمل.
  Future<void> releaseAuto() async {
    if (!isAndroidApp || !_running) return;
    final completer = Completer<void>();
    void once(Map<String, dynamic> state) {
      if (state['type'] == 'state' && !completer.isCompleted) {
        completer.complete();
      }
    }

    _releaseWaiter = once;
    _sendToTask({'type': 'foreground'});
    try {
      await completer.future.timeout(const Duration(seconds: 1));
    } catch (_) {}
    _releaseWaiter = null;
  }

  void Function(Map<String, dynamic>)? _releaseWaiter;

  void _startHeartbeat() {
    _heartbeatTimer?.cancel();
    // نبضة كل ثانيتين والخدمة شغالة: لو توقفت (التطبيق اتقفل)،
    // المهمة تعرف بعد 5 ثوانٍ وتتولى العد بنفسها.
    _heartbeatTimer =
        Timer.periodic(const Duration(seconds: 2), (_) => _sendToTask({
              'type': 'heartbeat',
              'at': DateTime.now().millisecondsSinceEpoch,
            }));
  }

  // ---------- داخلي ----------

  Future<void> _showOverlay(MiniSnapshot snap) async {
    final px = overlaySizePx(snap.pipSize, _density);
    try {
      await overlay.FlutterOverlayWindow.showOverlay(
        height: px.height,
        width: px.width,
        alignment: overlay.OverlayAlignment.center,
        enableDrag: true,
        overlayTitle: 'السبحة',
        overlayContent: snap.dhikrText,
        positionGravity: overlay.PositionGravity.none,
      );
      _overlayOpen = true;
      // أرسل الحالة للنافذة فور فتحها.
      await overlay.FlutterOverlayWindow.shareData(_snapshotToMap(snap));
    } catch (_) {
      _overlayOpen = false;
    }
  }

  Map<String, dynamic> _snapshotToMap(MiniSnapshot snap) => {
        'type': 'state',
        'count': snap.count,
        'countText': snap.countText,
        'dhikrText': snap.dhikrText,
        'dhikrId': snap.dhikrId,
        'autoRunning': snap.autoRunning,
        'autoPaused': snap.autoPaused,
        'goal': snap.goal,
        'useArabicDigits': snap.useArabicDigits,
        'pipSize': snap.pipSize.name,
        'primary': snap.primary,
        'container': snap.container,
        'onContainer': snap.onContainer,
        'surface': snap.surface,
        'updatedAtMs': snap.updatedAtMs,
      };

  Future<void> _sendStateToTask(MiniSnapshot snap) async {
    final settings = _lastSettings;
    _sendToTask({
      'type': 'state',
      'count': snap.count,
      'dhikrId': snap.dhikrId,
      'dhikrText': snap.dhikrText,
      'target': snap.goal,
      'autoRunning': snap.autoRunning,
      'autoPaused': snap.autoPaused,
      'intervalMs': settings == null
          ? 1000
          : (settings.defaultAutoInterval * 1000).round(),
      'useArabicDigits': snap.useArabicDigits,
      'updatedAtMs': snap.updatedAtMs,
    });
  }

  AppSettings? _lastSettings;
  void noteSettings(AppSettings s) => _lastSettings = s;

  void _sendToTask(Map<String, dynamic> data) {
    if (!isAndroidApp || !_running) return;
    try {
      FlutterForegroundTask.sendDataToTask(data);
    } catch (_) {}
  }

  /// رسائل قادمة من مهمة الخلفية: أفعال (tap/autoToggle) أو حالة.
  void _onTaskData(Object data) {
    if (data is! Map) return;
    final map = Map<String, dynamic>.from(data);
    final type = '${map['type'] ?? ''}';
    if (type == 'state') {
      _releaseWaiter?.call(map);
      onTaskState?.call(map);
      return;
    }
    final action = '${map['action'] ?? ''}';
    if (action == 'tap' || action == 'autoToggle') {
      onAction?.call(action);
    }
  }

  /// رسائل قادمة من النافذة العائمة: أفعال المستخدم فيها.
  void _onOverlayMessage(dynamic message) {
    if (message is! Map) return;
    final map = Map<String, dynamic>.from(message);
    final action = '${map['action'] ?? ''}';
    if (action == 'tap' || action == 'autoToggle') {
      onAction?.call(action);
    } else if (action == 'close') {
      _overlayOpen = false;
      onOverlayClosed?.call();
    }
  }
}
