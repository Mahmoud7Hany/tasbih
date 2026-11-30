// ignore_for_file: avoid_web_libraries_in_flutter
// واجهات المتصفح الحقيقية — Web implementation (dart:html + js_util).
// هذا الملف يُستورد شرطياً للويب فقط؛ كود الويب لا يوجد في أي مكان آخر.
// كل دالة محاطة بـ try/catch: الفشل يعطّل الميزة فقط ولا يكسر التطبيق.

import 'dart:async';
import 'dart:convert';
import 'dart:html' as html;
import 'dart:js_util' as js_util;
import 'dart:math' as math;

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

  /// رسم كارت الإنجاز كـ PNG عبر canvas ثنائي الأبعاد (بديل RepaintBoundary).
  /// رندر HTML لا يدعم `toImage()` أصلاً (يعلّق أو يرمي)، فهذا البديل
  /// يرسم نفس الكارت يدوياً: خلفية مستديرة + قوس حبات + النصوص العربية
  /// (المتصفح يشكّل العربية في fillText، والخط العربي محمّل في الصفحة).
  /// الألوان كـ int بصيغة 0xAARRGGBB. يرجع بايتات PNG أو null.
  static Future<List<int>?> renderShareCardPng({
    required String dhikrText,
    required String countText,
    required String dateText,
    required int primary,
    required int container,
    required int onContainer,
  }) async {
    try {
      const scale = 2;
      const cardW = 340 * scale; // 680
      const pad = 24 * scale; // 48
      const maxTextW = cardW - pad * 2; // 584
      const arcH = 44 * scale; // 88
      const gap1 = 8 * scale; // 16
      const gap2 = 12 * scale; // 24
      const gap3 = 12 * scale; // 24
      const gap4 = 4 * scale; // 8
      const dhikrPx = 26 * scale; // 52
      const countPx = 52 * scale; // 104
      const labelPx = 18 * scale; // 36
      const datePx = 15 * scale; // 30
      const footerPx = 13 * scale; // 26
      const fontFamily = '"Noto Sans Arabic", sans-serif';

      // تحميل الخط العربي قبل الرسم (مهلة قصيرة؛ الفشل لا يمنع الرسم).
      // ‏load ليست في واجهة FontFaceSet في dart:html هنا، فنناديها عبر js.
      try {
        final fonts = html.document.fonts;
        if (fonts != null) {
          await js_util
              .promiseToFuture(js_util.callMethod(fonts, 'load',
                  ['bold ${dhikrPx}px $fontFamily', dhikrText]))
              .timeout(const Duration(seconds: 2));
        }
      } catch (_) {}

      // قياس وتقسيم نص الذكر على أسطر.
      final measure = html.CanvasElement(width: 10, height: 10);
      final mctx = measure.context2D;
      mctx.font = 'bold ${dhikrPx}px $fontFamily';
      final lines = _wrapText(mctx, dhikrText, maxTextW.toDouble());
      final lineH = (dhikrPx * 1.4).round();
      final countH = (countPx * 1.2).round();
      final labelH = (labelPx * 1.4).round();
      final dateH = (datePx * 1.4).round();
      final footerH = (footerPx * 1.4).round();
      final contentH = arcH +
          gap1 +
          lines.length * lineH +
          gap2 +
          countH +
          labelH +
          gap3 +
          dateH +
          gap4 +
          footerH;
      final cardH = pad + contentH + pad;

      final canvas = html.CanvasElement(width: cardW, height: cardH);
      final ctx = canvas.context2D;
      ctx.direction = 'rtl';
      ctx.textAlign = 'center';
      ctx.textBaseline = 'middle';

      // الخلفية المستديرة.
      ctx.fillStyle = _css(container);
      ctx.beginPath();
      _roundRectPath(ctx, 0, 0, cardW.toDouble(), cardH.toDouble(),
          (24 * scale).toDouble());
      ctx.fill();

      // قوس الحبات (9 حبات، مثل _BeadsArcPainter في ShareCard).
      const centerX = cardW / 2;
      const centerY = pad + arcH + 10 * scale;
      const radius = cardW / 2 - 6 * scale;
      for (var i = 0; i < 9; i++) {
        final angle = math.pi + (i / 8) * math.pi;
        final x = centerX + radius * math.cos(angle);
        final y = centerY + radius * math.sin(angle) * 0.45;
        ctx.beginPath();
        ctx.fillStyle = _cssWithAlpha(primary, 0.55 + i * 0.05);
        ctx.arc(x, y, 6 * scale, 0, math.pi * 2);
        ctx.fill();
      }

      var y = (pad + arcH + gap1 + lineH / 2).toDouble();
      ctx.fillStyle = _css(onContainer);
      ctx.font = 'bold ${dhikrPx}px $fontFamily';
      for (final line in lines) {
        ctx.fillText(line, centerX, y);
        y += lineH;
      }
      y += gap2 + countH / 2;
      ctx.fillStyle = _css(primary);
      ctx.font = 'bold ${countPx}px $fontFamily';
      ctx.fillText(countText, centerX, y);
      y += countH / 2 + labelH / 2;
      ctx.fillStyle = _css(onContainer);
      ctx.font = '${labelPx}px $fontFamily';
      ctx.fillText('تسبيحة', centerX, y);
      y += labelH / 2 + gap3 + dateH / 2;
      ctx.font = '${datePx}px $fontFamily';
      ctx.fillText(dateText, centerX, y);
      y += dateH / 2 + gap4 + footerH / 2;
      ctx.font = '${footerPx}px $fontFamily';
      ctx.fillStyle = _cssWithAlpha(onContainer, 0.7);
      ctx.fillText('سبحة إلكترونية ذكية', centerX, y);

      final dataUrl = canvas.toDataUrl('image/png');
      return base64Decode(dataUrl.split(',').last);
    } catch (_) {
      return null;
    }
  }

  static String _css(int argb) =>
      '#${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

  static String _cssWithAlpha(int argb, double alpha) {
    final r = (argb >> 16) & 0xFF;
    final g = (argb >> 8) & 0xFF;
    final b = argb & 0xFF;
    return 'rgba($r, $g, $b, $alpha)';
  }

  static void _roundRectPath(html.CanvasRenderingContext2D ctx, double x,
      double y, double w, double h, double r) {
    ctx.moveTo(x + r, y);
    ctx.lineTo(x + w - r, y);
    ctx.arcTo(x + w, y, x + w, y + r, r);
    ctx.lineTo(x + w, y + h - r);
    ctx.arcTo(x + w, y + h, x + w - r, y + h, r);
    ctx.lineTo(x + r, y + h);
    ctx.arcTo(x, y + h, x, y + h - r, r);
    ctx.lineTo(x, y + r);
    ctx.arcTo(x, y, x + r, y, r);
    ctx.closePath();
  }

  static double _textWidth(
          html.CanvasRenderingContext2D ctx, String text) =>
      (ctx.measureText(text).width ?? 0).toDouble();

  static List<String> _wrapText(
      html.CanvasRenderingContext2D ctx, String text, double maxWidth) {
    final words = text.split(' ');
    final lines = <String>[];
    var current = '';
    for (final word in words) {
      final trial = current.isEmpty ? word : '$current $word';
      if (_textWidth(ctx, trial) <= maxWidth || current.isEmpty) {
        current = trial;
      } else {
        lines.add(current);
        current = word;
      }
    }
    if (current.isNotEmpty) lines.add(current);
    // كلمة واحدة أطول من السطر: قسّمها بالحروف.
    final out = <String>[];
    for (final line in lines) {
      if (_textWidth(ctx, line) <= maxWidth) {
        out.add(line);
      } else {
        var chunk = '';
        for (final ch in line.split('')) {
          final trial = chunk + ch;
          if (_textWidth(ctx, trial) > maxWidth && chunk.isNotEmpty) {
            out.add(chunk);
            chunk = ch;
          } else {
            chunk = trial;
          }
        }
        if (chunk.isNotEmpty) out.add(chunk);
      }
    }
    return out.isEmpty ? <String>[text] : out;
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
