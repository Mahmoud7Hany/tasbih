// خدمة العداد المصغر — Mini counter service.
// تدير الوضع العائم (نافذة PiP / إشعار ثابت) عبر WebApis،
// وتعيد توجيه أفعاله للمتحكم. الفشل يعطّل الميزة فقط ولا يكسر التطبيق.
// ملاحظة: لا تذكيرات ولا جدولة هنا — الإشعار الثابت احتياطي اختياري
// فقط لو الـ PiP غير مدعوم، وإذنه يُطلب وقت التشغيل فقط.

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/logic/mini_counter_logic.dart';
import '../models/settings.dart';
import 'web_apis.dart';

class MiniCounterService extends ChangeNotifier {
  AppSettings _settings = const AppSettings();
  MiniMode activeMode = MiniMode.none;
  MiniSnapshot? _lastSnapshot;

  /// يُستدعى لأفعال المستخدم من النافذة العائمة/الإشعار/ Media Session:
  /// 'tap' (+1)، 'undo' (-1)، 'autoToggle'، 'autoStart'، 'autoPause'.
  void Function(String action)? onAction;

  /// يُستدعى عند إغلاق النافذة العائمة من الخارج (زر X في الـ PiP،
  /// زر «إغلاق» داخل نافذة document PiP، سحب الإشعار الثابت):
  /// المتحكم يرجّع مفتاح العائم مقفولاً وتتحدث الحالة.
  /// لو غير مربوط (اختبارات)، نكتفي بإغلاق الوضع.
  void Function()? onExternalClose;

  MiniCounterService() {
    WebApis.onMiniAction = handleExternalAction;
    WebApis.onPipClosed = markClosed;
  }

  void updateSettings(AppSettings s) => _settings = s;

  bool get isOpen => activeMode != MiniMode.none;

  String get statusText => miniStatusText(
        enabled: _settings.floatEnabled,
        activeMode: activeMode,
        anySupported: WebApis.supportsAnyMini,
      );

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
  Future<String?> enable(MiniSnapshot snap) async {
    if (activeMode != MiniMode.none) return null;
    _lastSnapshot = snap;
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
        case MiniMode.none:
          return false;
      }
    } catch (_) {
      return false;
    }
  }

  /// إغلاق العداد العائم (الوضع فقط؛ تغيير التفضيل floatEnabled
  /// مسؤولية المتحكم عبر setFloatEnabled).
  Future<void> disable() async {
    if (activeMode == MiniMode.none) return;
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
    try {
      await WebApis.updateMiniCounter(snap);
    } catch (_) {}
  }

  /// قراءة الحالة البعيدة (IndexedDB) للدمج عند الرجوع للمقدمة.
  Future<MiniRemoteState?> readRemoteState() async {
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
  Future<void> restoreNotification(MiniSnapshot snap) async {
    if (!_settings.floatEnabled || activeMode != MiniMode.none) return;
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
}
