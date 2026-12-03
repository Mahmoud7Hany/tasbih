// خدمة العداد الأمامية في أندرويد (APK فقط).
// تدير: الخدمة الأمامية (flutter_foreground_task) + الإشعار الثابت
// + النافذة العائمة (المضيف الأصلي TasbihOverlayHost في Kotlin —
// بديل flutter_overlay_window) + الصلاحيات.
// على غير أندرويد (ويب/اختبارات): كل الطرق ترجع بهدوء بلا عمل،
// فلا تكسر بناء الويب ولا اختبارات الوحدة.
//
// لماذا مضيف أصلي؟ flutter_overlay_window 1.0.2 فيها عطل بنيوي
// مثبت بالكود: رسائل النافذة → التطبيق تمر عبر BasicMessageChannel
// مشترك (singleton) يُستبدل عند تسجيل الإضافة في محرك الـ overlay،
// فترجع الرسائل (إغلاق/+1/تبديل) إلى النافذة نفسها ولا تصل
// للتطبيق أبداً — ولهذا كان زر X ميتاً على الجهاز. وعيب ثانٍ:
// showOverlay يأخذ بكسلات بينما resizeOverlay يحوّل بـ dpToPx.
// المضيف الأصلي قناتان صريحتان + مصافحة، وكل المقاسات بالبكسل
// في الاتجاهين.
//
// قاعدة صارمة: مفيش -1 في أي مكان — أزرار الإشعار +1 وتشغيل/إيقاف
// فقط، والنافذة زر +1 فقط، ولا يرتبط أي زر بإنقاص/تراجع.
// (زر «تراجع» داخل التطبيق نفسه خاصية قائمة ولا يمسها هذا الملف.)

import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';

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

/// قناة المضيف الأصلي للنافذة العائمة (TasbihOverlayHost في Kotlin).
/// كل استدعاء محمي بـ try/catch ويرجع قيمة آمنة عند غياب المضيف
/// (اختبارات/ويب/محرك قديم) — لا يرمي أبداً.
/// المقاسات هنا كلها بالبكسل (show و resize معاً — بلا خلط dp).
class TasbihOverlayHostChannel {
  TasbihOverlayHostChannel([BinaryMessenger? messenger])
      : _channel = MethodChannel(
          'tasbih/overlay_host',
          const StandardMethodCodec(),
          messenger,
        );

  final MethodChannel _channel;

  void setMethodCallHandler(
    Future<dynamic> Function(MethodCall)? handler,
  ) =>
      _channel.setMethodCallHandler(handler);

  /// مصافحة: تعريف المضيف بأن هذا المحرك هو الرئيسي.
  Future<void> registerMain() async {
    try {
      await _channel.invokeMethod('registerMain');
    } catch (_) {}
  }

  Future<bool> checkOverlayPermission() async {
    try {
      return await _channel.invokeMethod<bool>('checkOverlayPermission') ??
          false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> requestOverlayPermission() async {
    try {
      return await _channel.invokeMethod<bool>('requestOverlayPermission') ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// فتح النافذة بالبكسل + الحالة الأولية. يرجع true لو فُتحت.
  Future<bool> showOverlay({
    required int widthPx,
    required int heightPx,
    required Map<String, dynamic> state,
  }) async {
    try {
      return await _channel.invokeMethod<bool>('showOverlay', {
            'widthPx': widthPx,
            'heightPx': heightPx,
            'state': state,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// دفع حالة جديدة للنافذة المفتوحة (بلا عمل لو مغلقة).
  Future<void> updateOverlay(Map<String, dynamic> state) async {
    try {
      await _channel.invokeMethod('updateOverlay', {'state': state});
    } catch (_) {}
  }

  /// تغيير حجم النافذة المفتوحة بالبكسل — يسري فوراً.
  Future<void> resizeOverlay({
    required int widthPx,
    required int heightPx,
  }) async {
    try {
      await _channel.invokeMethod('resizeOverlay', {
        'widthPx': widthPx,
        'heightPx': heightPx,
      });
    } catch (_) {}
  }

  /// إغلاق النافذة فقط (الخدمة الأمامية لا تُمس).
  Future<void> closeOverlay() async {
    try {
      await _channel.invokeMethod('closeOverlay');
    } catch (_) {}
  }
}

class AndroidCounterService {
  AndroidCounterService({TasbihOverlayHostChannel? hostChannel})
      : _host = hostChannel ?? TasbihOverlayHostChannel();

  final TasbihOverlayHostChannel _host;

  bool _initialized = false;
  bool _running = false;
  bool _overlayOpen = false;
  MiniPipSize? _lastPipSize;
  Timer? _heartbeatTimer;

  /// أفعال قادمة من النافذة/الإشعار: 'tap' أو 'autoToggle'.
  void Function(String action)? onAction;

  /// أُغلقت النافذة من الخارج (زر X فيها): المفتاح يرجع مقفولاً.
  void Function()? onOverlayClosed;

  /// غيّر المستخدم الحجم من داخل النافذة نفسها: يُحفظ في الإعدادات.
  void Function(MiniPipSize size)? onOverlaySizeChanged;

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
      // قناة المضيف: مصافحة المحرك الرئيسي + استقبال أحداث النافذة.
      _host.setMethodCallHandler(_onHostMethod);
      await _host.registerMain();
      _initialized = true;
    } catch (_) {
      _initialized = false;
    }
  }

  /// كثافة الشاشة (لتحويل dp النافذة لبكسلات كما يطلب المضيف).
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
    return _host.checkOverlayPermission();
  }

  /// يفتح صفحة إعدادات «العرض فوق التطبيقات» ويرجع true لو مُنح.
  Future<bool> requestOverlayPermission() async {
    if (!isAndroidApp) return false;
    final ok = await _host.requestOverlayPermission();
    return ok || await checkOverlayPermission();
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
  /// لو الخدمة شغالة أصلاً (مثلاً بعد إغلاق X للنافذة): تُزامَن الحالة
  /// وتُعاد النافذة للفتح بدل الخروج المبكر — إغلاق X لا يوقف الخدمة.
  Future<String?> start(MiniSnapshot snap) async {
    if (!isAndroidApp) return 'غير متاح إلا على أندرويد';
    await init();
    if (_running) {
      await sync(snap);
      if (!_overlayOpen) {
        await _showOverlay(snap);
      }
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
    await closeOverlayOnly();
    if (_running) {
      try {
        await FlutterForegroundTask.stopService();
      } catch (_) {}
      _running = false;
    }
  }

  /// إغلاق النافذة فقط (زر X فيها): الخدمة الأمامية والإشعار
  /// يستمران لو شغالان. إيقاف الخدمة كاملةً يكون عبر stop().
  Future<void> closeOverlayOnly() async {
    if (!isAndroidApp) return;
    await _host.closeOverlay();
    _overlayOpen = false;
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
    await _host.updateOverlay(_snapshotToMap(snap));
    // تغيير الحجم من الإعدادات يسري فوراً على النافذة المفتوحة.
    if (_overlayOpen && snap.pipSize != _lastPipSize) {
      _lastPipSize = snap.pipSize;
      await resizeOverlay(snap.pipSize);
    }
  }

  /// تغيير حجم النافذة حسب الإعداد (يسري فوراً لو مفتوحة).
  Future<void> resizeOverlay(MiniPipSize size) async {
    if (!isAndroidApp || !_overlayOpen) return;
    final px = overlaySizePx(size, _density);
    await _host.resizeOverlay(widthPx: px.width, heightPx: px.height);
    _lastPipSize = size;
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

  /// فتح النافذة عبر المضيف الأصلي (بكسلات + الحالة الأولية).
  /// يرجع true لو فُتحت فعلاً.
  Future<bool> _showOverlay(MiniSnapshot snap) async {
    final px = overlaySizePx(snap.pipSize, _density);
    final ok = await _host.showOverlay(
      widthPx: px.width,
      heightPx: px.height,
      state: _snapshotToMap(snap),
    );
    _overlayOpen = ok;
    if (ok) _lastPipSize = snap.pipSize;
    return ok;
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

  /// أحداث قادمة من المضيف الأصلي للنافذة العائمة:
  /// 'closed' (زر X — النافذة أقفلت نفسها فعلاً)،
  /// 'action' (tap/autoToggle من النافذة)،
  /// 'sizeChanged' (تغيير الحجم من داخل النافذة).
  Future<dynamic> _onHostMethod(MethodCall call) async {
    if (call.method != 'onOverlayEvent' || call.arguments is! Map) {
      return null;
    }
    final args = Map<String, dynamic>.from(call.arguments as Map);
    final event = '${args['event'] ?? ''}';
    switch (event) {
      case 'closed':
        _overlayOpen = false;
        onOverlayClosed?.call();
        break;
      case 'action':
        final action = '${args['action'] ?? ''}';
        if (action == 'tap' || action == 'autoToggle') {
          onAction?.call(action);
        }
        break;
      case 'sizeChanged':
        final sizeName = '${args['size'] ?? ''}';
        for (final s in MiniPipSize.values) {
          if (s.name == sizeName) {
            _lastPipSize = s;
            onOverlaySizeChanged?.call(s);
            break;
          }
        }
        break;
    }
    return null;
  }
}
