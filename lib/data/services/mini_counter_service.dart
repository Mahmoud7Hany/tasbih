// خدمة العداد المصغر — Mini counter service.
// تدير الوضع العائم (نافذة PiP / إشعار ثابت) عبر WebApis،
// وتعيد توجيه أفعاله للمتحكم. الفشل يعطّل الميزة فقط ولا يكسر التطبيق.
// ملاحظة: لا تذكيرات ولا جدولة هنا — الإشعار الثابت احتياطي اختياري
// فقط لو الـ PiP غير مدعوم، وإذنه يُطلب وقت التشغيل فقط.

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/logic/mini_counter_logic.dart';
import '../models/settings.dart';
import 'android_counter_service.dart';
import 'web_apis.dart';

class MiniCounterService extends ChangeNotifier {
  AppSettings _settings = const AppSettings();
  MiniMode activeMode = MiniMode.none;
  MiniSnapshot? _lastSnapshot;

  /// خدمة أندرويد الأصلية (خدمة أمامية + overlay) — تُستخدم بدلاً من
  /// WebApis على أندرويد فقط.
  final AndroidCounterService android = AndroidCounterService();

  /// يُستدعى لأفعال المستخدم من النافذة العائمة/الإشعار/ Media Session:
  /// 'tap' (+1)، 'autoToggle'، 'autoStart'، 'autoPause'.
  /// (لا 'undo': مفيش -1 في أي مكان خارج التطبيق.)
  void Function(String action)? onAction;

  /// يُستدعى عند إغلاق النافذة العائمة من الخارج (زر X في الـ PiP،
  /// زر «إغلاق» داخل نافذة document PiP، سحب الإشعار الثابت):
  /// المتحكم يرجّع مفتاح العائم مقفولاً وتتحدث الحالة.
  /// لو غير مربوط (اختبارات)، نكتفي بإغلاق الوضع.
  void Function()? onExternalClose;

  /// غيّر المستخدم الحجم من داخل النافذة العائمة نفسها (ص/م/ك):
  /// المتحكم يحفظه في الإعدادات ليبقى متسقاً مع شاشة الإعدادات.
  void Function(MiniPipSize size)? onOverlaySizeChanged;

  MiniCounterService() {
    WebApis.onMiniAction = handleExternalAction;
    WebApis.onPipClosed = markClosed;
    android.onAction = handleExternalAction;
    android.onOverlayClosed = markClosed;
    android.onOverlaySizeChanged = (size) {
      onOverlaySizeChanged?.call(size);
    };
    android.onTaskState = (state) {
      // حالة جديدة من مهمة الخلفية (عدّت أثناء غياب الواجهة):
      // تُدمج عند الرجوع للمقدمة من التخزين؛ هنا نكتفي بإشعار
      // المستمعين لو كان هناك من يراقب الحالة.
      notifyListeners();
    };
  }

  void updateSettings(AppSettings s) {
    _settings = s;
    android.noteSettings(s);
  }

  bool get isOpen => activeMode != MiniMode.none;

  /// على أندرويد: الخدمة هي المرجع (لا WebApis).
  /// يُفعَّل من main.dart على أندرويد الأصلي فقط (وليس في الاختبارات
  /// حيث تكون المنصة أندرويد أيضاً). يوجّه الخدمة للفرع الأصلي.
  bool androidMode = false;

  bool get _isAndroid => androidMode;

  String get statusText {
    if (_isAndroid) {
      if (!_settings.floatEnabled) {
        // النافذة مغلقة بزر X لكن الخدمة الأمامية ما زالت شغالة:
        // العد التلقائي والإشعار يعملان، والمفتاح مقفول.
        if (android.isRunning) {
          return 'النافذة مغلقة — الإشعار والعد التلقائي يعملان';
        }
        return 'مغلق';
      }
      if (activeMode == MiniMode.androidOverlay) {
        return 'مفتوح: نافذة عائمة فوق التطبيقات';
      }
      return 'اضغط زر «عداد عائم» في شاشة السبحة لفتحه';
    }
    return miniStatusText(
      enabled: _settings.floatEnabled,
      activeMode: activeMode,
      anySupported: WebApis.supportsAnyMini,
    );
  }

  /// أفعال قادمة من المتصفح (نافذة PiP / إشعار / Media Session / SW).
  void handleExternalAction(String action) {
    if (action == 'close') {
      // زر «إغلاق» داخل نافذة document PiP: المفتاح يرجع مقفولاً.
      if (onExternalClose != null) {
        onExternalClose!();
      } else {
        unawaited(disable());
      }
      return;
    }
    onAction?.call(action);
  }

  /// أُغلقت نافذة الـ PiP من زر X فيها: الوضع مغلق،
  /// والمفتاح يرجع مقفولاً وتتحدث الحالة (عبر onExternalClose).
  void markClosed() {
    if (activeMode == MiniMode.none) return;
    activeMode = MiniMode.none;
    WebApis.stopMiniTicker();
    notifyListeners();
    onExternalClose?.call();
  }

  /// فتح العداد العائم (من ضغطة مستخدم: مفتاح الإعدادات أو زر شاشة العد).
  /// يرجع رسالة خطأ عربية أو null عند النجاح.
  /// على أندرويد: خدمة أمامية + نافذة overlay (لا PiP ولا WebApis).
  Future<String?> enable(MiniSnapshot snap) async {
    if (activeMode != MiniMode.none) return null;
    _lastSnapshot = snap;
    if (_isAndroid) {
      final err = await android.start(snap);
      if (err != null) return err;
      activeMode = MiniMode.androidOverlay;
      notifyListeners();
      return null;
    }
    final candidates = <MiniMode>[];
    if (WebApis.supportsDocumentPip) candidates.add(MiniMode.documentPip);
    if (WebApis.supportsVideoPip) candidates.add(MiniMode.videoPip);
    if (WebApis.supportsNotifications) {
      candidates.add(MiniMode.notification);
    }
    if (candidates.isEmpty) return 'متصفحك لا يدعم العداد العائم';
    String? lastError;
    for (final mode in candidates) {
      if (mode == MiniMode.notification) {
        // إذن الإشعارات يُطلب هنا فقط، عند تشغيل المفتاح، وليس قبل ذلك.
        final perm = WebApis.notificationPermission;
        if (perm == 'denied') {
          lastError =
              'إذن الإشعارات مرفوض من المتصفح — فعّله من إعدادات الموقع ثم أعد المحاولة';
          continue;
        }
        if (perm != 'granted') {
          final after = await WebApis.requestNotificationPermission();
          if (after != 'granted') {
            lastError = 'لم يُمنح إذن الإشعارات — العداد العائم متوقف';
            continue;
          }
        }
      }
      final ok = await _openMode(mode, snap);
      if (ok) {
        activeMode = mode;
        WebApis.setupMediaSession(snap);
        if (mode == MiniMode.videoPip) {
          // إعادة الرسم الدورية (Worker أولاً، وsetInterval احتياطياً).
          WebApis.startMiniTicker(() {
            final s = _lastSnapshot;
            if (s != null) unawaited(WebApis.updateMiniCounter(s));
          });
        }
        notifyListeners();
        return null;
      }
      lastError = 'تعذّر فتح العداد العائم في هذا المتصفح';
    }
    return lastError ?? 'تعذّر فتح العداد العائم في هذا المتصفح';
  }

  Future<bool> _openMode(MiniMode mode, MiniSnapshot snap) async {
    try {
      switch (mode) {
        case MiniMode.documentPip:
          return await WebApis.openDocumentPip(snap);
        case MiniMode.videoPip:
          return await WebApis.openVideoPip(snap);
        case MiniMode.notification:
          return await WebApis.openNotificationMini(snap);
        case MiniMode.androidOverlay:
          // النافذة الأصلية لا تُفتح عبر WebApis أبداً؛ يفتحها
          // AndroidCounterService (خدمة أمامية + overlay).
          return false;
        case MiniMode.none:
          return false;
      }
    } catch (_) {
      return false;
    }
  }

  /// إغلاق النافذة العائمة فقط (زر X فيها): المفتاح يرجع مقفولاً
  /// (مسؤولية المتحكم)، لكن الخدمة الأمامية والإشعار يستمران لو
  /// شغالان. على الويب لا توجد خدمة منفصلة، فيُغلق الوضع كاملاً.
  Future<void> closeOverlayOnly() async {
    if (activeMode == MiniMode.none) return;
    if (activeMode == MiniMode.androidOverlay) {
      await android.closeOverlayOnly();
      activeMode = MiniMode.none;
      notifyListeners();
      return;
    }
    await disable();
  }

  /// إغلاق العداد العائم (الوضع فقط؛ تغيير التفضيل floatEnabled
  /// مسؤولية المتحكم عبر setFloatEnabled).
  Future<void> disable() async {
    if (activeMode == MiniMode.none) return;
    if (activeMode == MiniMode.androidOverlay) {
      await android.stop();
      activeMode = MiniMode.none;
      notifyListeners();
      return;
    }
    final wasNotification = activeMode == MiniMode.notification;
    try {
      await WebApis.closeMiniCounter();
    } catch (_) {}
    if (wasNotification) {
      try {
        await WebApis.writeMiniStateToIdb({
          'active': false,
          'updatedAtMs': DateTime.now().millisecondsSinceEpoch,
        });
      } catch (_) {}
    }
    activeMode = MiniMode.none;
    WebApis.stopMiniTicker();
    notifyListeners();
  }

  /// مزامنة الحالة الحالية مع النافذة العائمة/الإشعار (بعد كل تغيير).
  Future<void> sync(MiniSnapshot snap) async {
    _lastSnapshot = snap;
    if (activeMode == MiniMode.none) return;
    if (activeMode == MiniMode.androidOverlay) {
      // تغيير حجم النافذة يطبَّق فوراً لو تغيّر الإعداد.
      try {
        await android.sync(snap);
      } catch (_) {}
      return;
    }
    try {
      await WebApis.updateMiniCounter(snap);
    } catch (_) {}
  }

  /// قراءة الحالة البعيدة (IndexedDB) للدمج عند الرجوع للمقدمة.
  /// على أندرويد: لا IndexedDB — الدمج من SharedPreferences مباشرة
  /// (يفعله المتحكم في onForeground)، فترجع null هنا.
  Future<MiniRemoteState?> readRemoteState() async {
    if (_isAndroid) return null;
    try {
      final raw = await WebApis.readMiniStateFromIdb();
      if (raw == null || raw['active'] != true) return null;
      final count = raw['count'];
      final updatedAt = raw['updatedAtMs'];
      if (count is! int || updatedAt is! int) return null;
      return MiniRemoteState(count: count, updatedAtMs: updatedAt);
    } catch (_) {
      return null;
    }
  }

  /// عند الفتح التالي: لو كان وضع الإشعار نشطاً والإذن ممنوحاً،
  /// أعد إظهار الإشعار بصمت (بلا ضغطة). الـ PiP لا يُفتح تلقائياً أبداً.
  /// على أندرويد: لو كان المفتاح شغالاً والخدمة متوقفة (مثلاً بعد
  /// إعادة تشغيل الجهاز)، أعد بدء الخدمة والنافذة بصمت.
  Future<void> restoreNotification(MiniSnapshot snap) async {
    if (!_settings.floatEnabled || activeMode != MiniMode.none) return;
    if (_isAndroid) {
      final running = await _androidServiceRunning();
      if (running) return; // الخدمة شغالة أصلاً (عادت من الإقلاع).
      final err = await android.start(snap);
      if (err == null) {
        activeMode = MiniMode.androidOverlay;
        notifyListeners();
      }
      return;
    }
    if (WebApis.notificationPermission != 'granted') return;
    final raw = await WebApis.readMiniStateFromIdb();
    if (raw == null || raw['active'] != true) return;
    final ok = await WebApis.openNotificationMini(snap);
    if (ok) {
      activeMode = MiniMode.notification;
      WebApis.setupMediaSession(snap);
      notifyListeners();
    }
  }

  /// هل الخدمة الأمامية شغالة حالياً؟ (أندرويد فقط).
  Future<bool> _androidServiceRunning() async {
    if (!_isAndroid) return false;
    try {
      return android.isRunning;
    } catch (_) {
      return false;
    }
  }
}
