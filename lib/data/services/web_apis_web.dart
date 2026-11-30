// ignore_for_file: avoid_web_libraries_in_flutter
// واجهات المتصفح الحقيقية — Web implementation (dart:html + js_util).
// هذا الملف يُستورد شرطياً للويب فقط؛ كود الويب لا يوجد في أي مكان آخر.
// كل دالة محاطة بـ try/catch: الفشل يعطّل الميزة فقط ولا يكسر التطبيق.

import 'dart:async';
import 'dart:html' as html;
import 'dart:js_util' as js_util;
import 'package:flutter/foundation.dart';

class WebApis {
  static final ValueNotifier<bool> installAvailable =
      ValueNotifier<bool>(false);
  static final ValueNotifier<bool> updateAvailable =
      ValueNotifier<bool>(false);

  /// يُستدعى عند رجوع الصفحة للمقدمة (visibilitychange -> visible)،
  /// فينفّذ التطبيق الـ back-fill فوراً.
  static void Function()? onVisibilityReturn;

  static Object? _deferredPrompt;
  static Object? _wakeLockSentinel;
  static Object? _audioCtx;
  static bool _initialized = false;

  static void ensureInitialized() {
    if (_initialized) return;
    _initialized = true;
    html.window.addEventListener('beforeinstallprompt', (html.Event e) {
      e.preventDefault();
      _deferredPrompt = e;
      installAvailable.value = true;
    });
    html.window.addEventListener('appinstalled', (_) {
      installAvailable.value = false;
      _deferredPrompt = null;
    });
    // تحديث Service Worker: index.html يبث حدث 'tasbih-sw-update'
    // عند تغيّر الـ controller (نسخة جديدة جاهزة).
    html.window.addEventListener('tasbih-sw-update', (_) {
      updateAvailable.value = true;
    });
    // الرجوع من الخلفية: visibilitychange -> visible.
    html.document.addEventListener('visibilitychange', (_) {
      if (html.document.visibilityState == 'visible') {
        onVisibilityReturn?.call();
      }
    });
  }

  /// كشف وضع التثبيت: display-mode: standalone (أندرويد/سطح مكتب)
  /// أو navigator.standalone (iOS).
  static bool get isStandalone {
    try {
      if (js_util.getProperty(html.window.navigator, 'standalone') == true) {
        return true;
      }
      final mq = html.window.matchMedia('(display-mode: standalone)');
      return mq.matches;
    } catch (_) {
      return false;
    }
  }

  static bool get supportsVibration {
    try {
      return js_util.hasProperty(html.window.navigator, 'vibrate');
    } catch (_) {
      return false;
    }
  }

  static bool get supportsNotifications {
    try {
      return html.Notification.supported;
    } catch (_) {
      return false;
    }
  }

  static bool get supportsWakeLock {
    try {
      return js_util.hasProperty(html.window.navigator, 'wakeLock');
    } catch (_) {
      return false;
    }
  }

  static bool get supportsShare {
    try {
      return js_util.hasProperty(html.window.navigator, 'share');
    } catch (_) {
      return false;
    }
  }

  static Future<bool> promptInstall() async {
    try {
      final prompt = _deferredPrompt;
      if (prompt == null) return false;
      final result = js_util.callMethod(prompt, 'prompt', []);
      await js_util.promiseToFuture(result);
      final choice = js_util.getProperty(prompt, 'userChoice');
      final outcome =
          await js_util.promiseToFuture<Map<String, dynamic>>(choice);
      installAvailable.value = false;
      _deferredPrompt = null;
      return outcome['outcome'] == 'accepted';
    } catch (_) {
      return false;
    }
  }

  static Future<bool> vibrate(int milliseconds) async {
    try {
      final result =
          js_util.callMethod(html.window.navigator, 'vibrate', [milliseconds]);
      return result == true || result == 1;
    } catch (_) {
      return false;
    }
  }

  /// نغمة عبر Web Audio API (Oscillator + Gain) باستدعاءات JS ديناميكية.
  /// تُستخدم للنقر وللإتمام.
  static Future<bool> playTone({
    required double frequencyHz,
    required double durationSeconds,
    required double volume,
  }) async {
    try {
      Object? ctx = _audioCtx;
      if (ctx == null) {
        final ctor = js_util.getProperty(html.window, 'AudioContext') ??
            js_util.getProperty(html.window, 'webkitAudioContext');
        if (ctor == null) return false;
        ctx = js_util.callConstructor(ctor, []);
        _audioCtx = ctx;
      }
      final Object audio = ctx!;
      if (js_util.getProperty(audio, 'state') == 'suspended') {
        await js_util
            .promiseToFuture(js_util.callMethod(audio, 'resume', []));
      }
      final osc = js_util.callMethod(audio, 'createOscillator', []);
      js_util.setProperty(osc!, 'type', 'sine');
      js_util.setProperty(
          js_util.getProperty(osc!, 'frequency')!, 'value', frequencyHz);
      final gain = js_util.callMethod(audio, 'createGain', []);
      js_util.setProperty(js_util.getProperty(gain!, 'gain')!, 'value',
          volume.clamp(0.0, 1.0));
      js_util.callMethod(osc!, 'connect', [gain!]);
      js_util.callMethod(
          gain!, 'connect', [js_util.getProperty(audio, 'destination')!]);
      js_util.callMethod(osc!, 'start', []);
      final stopAt =
          (js_util.getProperty(audio, 'currentTime') as num) + durationSeconds;
      js_util.callMethod(osc!, 'stop', [stopAt]);
      return true;
    } catch (_) {
      return false;
    }
  }

  static String get notificationPermission {
    try {
      return html.Notification.permission ?? 'default';
    } catch (_) {
      return 'unsupported';
    }
  }

  static Future<String> requestNotificationPermission() async {
    try {
      final result = await html.Notification.requestPermission();
      return result;
    } catch (_) {
      return 'unsupported';
    }
  }

  static Future<bool> showNotification(String title, String body) async {
    try {
      if (notificationPermission != 'granted') return false;
      html.Notification(title, body: body);
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> acquireWakeLock() async {
    try {
      if (!supportsWakeLock) return false;
      final wakeLock = js_util.getProperty(html.window.navigator, 'wakeLock');
      final promise = js_util.callMethod(wakeLock, 'request', ['screen']);
      _wakeLockSentinel = await js_util.promiseToFuture(promise);
      return _wakeLockSentinel != null;
    } catch (_) {
      return false;
    }
  }

  static Future<void> releaseWakeLock() async {
    try {
      final sentinel = _wakeLockSentinel;
      if (sentinel != null) {
        js_util.callMethod(sentinel, 'release', []);
      }
    } catch (_) {
      // تجاهل: القفل يتحرر تلقائياً عند إغلاق الصفحة.
    }
    _wakeLockSentinel = null;
  }

  static Future<bool> shareText(String text) async {
    try {
      if (!supportsShare) return false;
      final data = js_util.jsify({'title': 'سبحة إلكترونية ذكية', 'text': text});
      final result = js_util.callMethod(html.window.navigator, 'share', [data]);
      await js_util.promiseToFuture(result);
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> copyToClipboard(String text) async {
    try {
      final clipboard = js_util.getProperty(html.window.navigator, 'clipboard');
      final result = js_util.callMethod(clipboard, 'writeText', [text]);
      await js_util.promiseToFuture(result);
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> downloadFile(
      String fileName, List<int> bytes, String mimeType) async {
    try {
      final blob = html.Blob([Uint8List.fromList(bytes)], mimeType);
      final url = html.Url.createObjectUrlFromBlob(blob);
      final anchor = html.AnchorElement(href: url)
        ..download = fileName
        ..click();
      html.Url.revokeObjectUrl(url);
      anchor.remove();
    } catch (_) {
      // فشل التحميل لا يكسر التطبيق؛ الواجهة تعرض رسالة.
    }
  }

  /// اختيار ملف نصي (للاستيراد) عبر <input type=file> مخفي.
  static Future<String?> pickTextFile() async {
    try {
      final completer = Completer<String?>();
      final input = html.FileUploadInputElement()
        ..accept = '.json,application/json';
      input.onChange.listen((_) {
        final files = input.files;
        if (files == null || files.isEmpty) {
          completer.complete(null);
          return;
        }
        final reader = html.FileReader();
        reader.onLoad.listen((_) {
          completer.complete(reader.result as String?);
        });
        reader.onError.listen((_) => completer.complete(null));
        reader.readAsText(files.first);
      });
      input.click();
      return completer.future.timeout(
        const Duration(minutes: 5),
        onTimeout: () => null,
      );
    } catch (_) {
      return null;
    }
  }

  static void reloadApp() {
    try {
      html.window.location.reload();
    } catch (_) {}
  }
}
