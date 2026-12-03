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

import '../../core/logic/mini_counter_logic.dart';

class WebApis {
  static final ValueNotifier<bool> installAvailable =
      ValueNotifier<bool>(false);
  static final ValueNotifier<bool> updateAvailable =
      ValueNotifier<bool>(false);

  /// يُستدعى عند رجوع الصفحة للمقدمة (visibilitychange -> visible)،
  /// فينفّذ التطبيق الـ back-fill فوراً.
  static void Function()? onVisibilityReturn;

  /// أفعال العداد المصغر القادمة من نافذة PiP / الإشعار / Media Session:
  /// 'tap' و'undo' و'autoToggle' و'autoStart' و'autoPause' و'close'.
  static void Function(String action)? onMiniAction;

  /// يُستدعى عند إغلاق نافذة الـ PiP من زر X فيها.
  static void Function()? onPipClosed;

  static Object? _deferredPrompt;
  static Object? _wakeLockSentinel;
  static Object? _audioCtx;
  static bool _initialized = false;

  // --- حالة العداد المصغر (ويب فقط) ---
  static Object? _pipWin;
  static Object? _pipCountEl;
  static Object? _pipDhikrEl;
  static Object? _pipAutoEl;
  static html.CanvasElement? _miniCanvas;
  static html.MediaStream? _miniStream;
  static html.VideoElement? _miniVideo;
  static bool _miniNotifActive = false;
  static html.Worker? _tickerWorker;
  static Timer? _tickerTimer;
  static String _tickerMode = 'none';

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
    // رسائل من الـ Service Worker (مثلاً: ضغطة +1 من الإشعار الثابت
    // بينما التطبيق مفتوح) — تُحوَّل لأفعال عداد مصغر.
    // 'tasbih-mini-closed': سُحب الإشعار من الشريط — أغلق العائم
    // (المفتاح يرجع مقفولاً عبر onPipClosed).
    try {
      html.window.navigator.serviceWorker?.addEventListener('message', (e) {
        try {
          final data = js_util.getProperty(e, 'data');
          if (data == null) return;
          final type = js_util.getProperty(data, 'type');
          if (type == 'tasbih-mini-action') {
            final action = js_util.getProperty(data, 'action');
            if (action is String) onMiniAction?.call(action);
          } else if (type == 'tasbih-mini-closed') {
            onPipClosed?.call();
          }
        } catch (_) {}
      });
    } catch (_) {}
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

  // ---------- دعم العداد المصغر ----------
  /// نافذة PiP تفاعلية (سطح مكتب Chrome 116+).
  static bool get supportsDocumentPip {
    try {
      return js_util.getProperty(html.window, 'documentPictureInPicture') !=
          null;
    } catch (_) {
      return false;
    }
  }

  /// فيديو PiP (أندرويد Chrome).
  static bool get supportsVideoPip {
    try {
      return js_util.getProperty(html.document, 'pictureInPictureEnabled') ==
          true;
    } catch (_) {
      return false;
    }
  }

  static bool get supportsMediaSession {
    try {
      return js_util.getProperty(html.window.navigator, 'mediaSession') !=
          null;
    } catch (_) {
      return false;
    }
  }

  /// الإشعارات (للاحتياطي فقط — لا تُطلب إلا عند تشغيل العداد العائم).
  static bool get supportsNotifications {
    try {
      return js_util.hasProperty(html.window, 'Notification');
    } catch (_) {
      return false;
    }
  }

  static bool get supportsAnyMini =>
      supportsDocumentPip || supportsVideoPip || supportsNotifications;

  /// 'granted' أو 'denied' أو 'default' (أو 'denied' لو غير مدعوم).
  static String get notificationPermission {
    try {
      final n = js_util.getProperty(html.window, 'Notification');
      if (n == null) return 'denied';
      final p = js_util.getProperty(n, 'permission');
      return p is String ? p : 'denied';
    } catch (_) {
      return 'denied';
    }
  }

  /// يُستدعى فقط عندما يشغّل المستخدم العداد العائم بنفسه.
  static Future<String> requestNotificationPermission() async {
    try {
      final n = js_util.getProperty(html.window, 'Notification');
      if (n == null) return 'denied';
      final result = js_util.callMethod(n, 'requestPermission', []);
      if (result == null) return notificationPermission;
      final value = await js_util.promiseToFuture(result);
      return value is String ? value : notificationPermission;
    } catch (_) {
      return 'denied';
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

  // ================= العداد المصغر (Mini counter) =================
  // سلسلة الاحتياط: نافذة PiP تفاعلية ← فيديو PiP ← إشعار ثابت.
  // كل دالة محاطة بـ try/catch؛ الفشل يعطّل الميزة فقط.

  /// فتح نافذة PiP تفاعلية (سطح مكتب Chrome 116+).
  /// لازم تُستدعى من ضغطة مستخدم. يرجع true لو اتفتحت.
  static Future<bool> openDocumentPip(MiniSnapshot snap) async {
    try {
      if (!supportsDocumentPip) return false;
      final dpp = js_util.getProperty(html.window, 'documentPictureInPicture');
      if (dpp == null) return false;
      final winSize = pipWindowSize(snap.pipSize);
      final win = await js_util.promiseToFuture(js_util.callMethod(
          dpp, 'requestWindow', [js_util.jsify({'width': winSize.width, 'height': winSize.height})]));
      final doc = js_util.getProperty(win, 'document');
      final body = js_util.getProperty(doc, 'body');
      js_util.setProperty(
          js_util.getProperty(body, 'style'),
          'cssText',
          'margin:0;padding:16px;font-family:"Noto Sans Arabic",sans-serif;'
          'direction:rtl;text-align:center;background:${_css(snap.surface)};'
          'color:${_css(snap.onContainer)};');
      final dhikrEl = _pipEl(doc, 'div', snap.dhikrText,
          'font-size:22px;font-weight:bold;margin-bottom:6px;');
      js_util.callMethod(body, 'appendChild', [dhikrEl]);
      final countEl = _pipEl(doc, 'div', snap.countText,
          'font-size:64px;font-weight:bold;line-height:1.1;color:${_css(snap.primary)};');
      js_util.callMethod(body, 'appendChild', [countEl]);
      final row = _pipEl(doc, 'div', '',
          'display:flex;gap:10px;justify-content:center;margin-top:12px;');
      js_util.callMethod(body, 'appendChild', [row]);
      final plusBtn = _pipEl(doc, 'button', '+١',
          'font-size:22px;font-weight:bold;padding:10px 26px;border-radius:14px;'
          'border:none;background:${_css(snap.primary)};color:#fff;cursor:pointer;');
      js_util.callMethod(plusBtn, 'addEventListener', [
        'click',
        js_util.allowInterop((_) => onMiniAction?.call('tap')),
      ]);
      js_util.callMethod(row, 'appendChild', [plusBtn]);
      final autoBtn = _pipEl(doc, 'button', _miniAutoLabel(snap),
          'font-size:16px;padding:10px 18px;border-radius:14px;'
          'border:2px solid ${_css(snap.primary)};'
          'background:transparent;color:${_css(snap.primary)};cursor:pointer;');
      js_util.callMethod(autoBtn, 'addEventListener', [
        'click',
        js_util.allowInterop((_) => onMiniAction?.call('autoToggle')),
      ]);
      js_util.callMethod(row, 'appendChild', [autoBtn]);
      final closeBtn = _pipEl(doc, 'button', 'إغلاق',
          'font-size:16px;padding:10px 18px;border-radius:14px;'
          'border:none;background:transparent;'
          'color:${_css(snap.onContainer)};cursor:pointer;');
      js_util.callMethod(closeBtn, 'addEventListener', [
        'click',
        js_util.allowInterop((_) => onMiniAction?.call('close')),
      ]);
      js_util.callMethod(row, 'appendChild', [closeBtn]);
      _pipWin = win;
      _pipCountEl = countEl;
      _pipDhikrEl = dhikrEl;
      _pipAutoEl = autoBtn;
      js_util.callMethod(win, 'addEventListener', [
        'pagehide',
        js_util.allowInterop((_) {
          _pipWin = null;
          _pipCountEl = null;
          _pipDhikrEl = null;
          _pipAutoEl = null;
          onPipClosed?.call();
        }),
      ]);
      return true;
    } catch (_) {
      _pipWin = null;
      return false;
    }
  }

  static String _miniAutoLabel(MiniSnapshot snap) =>
      snap.autoRunning ? 'إيقاف التلقائي' : 'تشغيل التلقائي';

  static Object _pipEl(Object doc, String tag, String text, String css) {
    final el = js_util.callMethod(doc, 'createElement', [tag]);
    js_util.setProperty(el, 'textContent', text);
    js_util.setProperty(js_util.getProperty(el, 'style'), 'cssText', css);
    return el;
  }

  /// فتح فيديو PiP (أندرويد أولاً): canvas يرسم العداد، وcaptureStream
  /// يغذّي فيديو مخفياً يُعرض في نافذة PiP. لازم من ضغطة مستخدم.
  static Future<bool> openVideoPip(MiniSnapshot snap) async {
    try {
      if (!supportsVideoPip) return false;
      final canvasSize = pipCanvasSize(snap.pipSize);
      // تحميل الخط العربي قبل أول رسم (مهلة قصيرة؛ الفشل لا يمنع الرسم).
      // العدد الآن بأرقام غربية بخط نظام، فالتحميل لنص الذكر فقط.
      try {
        final fonts = html.document.fonts;
        if (fonts != null) {
          await js_util
              .promiseToFuture(js_util.callMethod(fonts, 'load', [
                'bold ${(canvasSize.height * 0.07).round()}px "Noto Sans Arabic", sans-serif',
                snap.dhikrText
              ]))
              .timeout(const Duration(seconds: 2));
        }
      } catch (_) {}
      _miniCanvas =
          html.CanvasElement(width: canvasSize.width, height: canvasSize.height);
      _drawMiniCanvas(snap);
      final stream = _miniCanvas!.captureStream(1);
      _miniStream = stream;
      final video = html.VideoElement()
        ..muted = true
        ..autoplay = true;
      video.setAttribute('playsinline', '');
      video.style.position = 'fixed';
      video.style.left = '-10000px';
      video.style.top = '0';
      video.style.width = '2px';
      video.style.height = '2px';
      video.style.opacity = '0';
      video.style.pointerEvents = 'none';
      html.document.body?.append(video);
      video.srcObject = stream;
      _miniVideo = video;
      await video.play();
      await js_util.promiseToFuture(
          js_util.callMethod(video, 'requestPictureInPicture', []));
      video.addEventListener('leavepictureinpicture', (_) {
        _cleanupVideoPip();
        onPipClosed?.call();
      });
      return true;
    } catch (_) {
      _cleanupVideoPip();
      return false;
    }
  }

  static void _cleanupVideoPip() {
    try {
      final video = _miniVideo;
      _miniVideo = null;
      if (video != null) {
        // الخروج البرمجي فقط لو ما زال فيديو في الـ PiP؛ بعد حدث
        // leavepictureinpicture يكون غادر أصلاً، واستدعاؤه بلا
        // عنصر يرفض الـ promise بلا معالج (خطأ كونسول عند كل خروج).
        try {
          final pipEl =
              js_util.getProperty(html.document, 'pictureInPictureElement');
          if (pipEl != null) {
            unawaited(js_util
                .promiseToFuture(js_util.callMethod(
                    html.document, 'exitPictureInPicture', []))
                .catchError((_) {}));
          }
        } catch (_) {}
        video.pause();
        video.remove();
      }
      final stream = _miniStream;
      _miniStream = null;
      if (stream != null) {
        for (final track in stream.getVideoTracks()) {
          try {
            track.stop();
          } catch (_) {}
        }
      }
      _miniCanvas = null;
    } catch (_) {}
  }

  /// رسم العداد على الـ canvas بألوان الثيم الحالية.
  /// التخطيط نسبي لأبعاد الـ canvas الفعلية (لا أرقام ثابتة):
  /// نص الذكر أعلى، والعدد ضخم بأرقام غربية في المنتصف يملأ العرض،
  /// وشريط تقدّم + «عدد / هدف» عند وجود هدف، وسطر تلميح سفلي.
  /// الأرقام الغربية بخط نظام عريض (system-ui) لأن الخط العربي كان
  /// يرسم «٠» كشكل معين مائل في بعض أجهزة أندرويد.
  static void _drawMiniCanvas(MiniSnapshot snap) {
    try {
      final canvas = _miniCanvas;
      if (canvas == null) return;
      final ctx = canvas.context2D;
      final w = canvas.width!.toDouble();
      final h = canvas.height!.toDouble();
      const arabicFont = '"Noto Sans Arabic", sans-serif';
      const latinFont = 'system-ui, Roboto, "Segoe UI", sans-serif';
      ctx.direction = 'rtl';
      ctx.textAlign = 'center';
      ctx.textBaseline = 'middle';
      // الخلفية.
      ctx.fillStyle = _css(snap.container);
      ctx.fillRect(0, 0, w, h);
      final hasGoal = snap.goal > 0;
      // نص الذكر أعلى (~7% من الارتفاع)، ملفوف لسطرين كحد أقصى.
      final dhikrPx = (h * 0.07).round();
      ctx.fillStyle = _css(snap.onContainer);
      ctx.font = 'bold ${dhikrPx}px $arabicFont';
      final lines = _wrapText(ctx, snap.dhikrText, w * 0.88);
      final lineH = dhikrPx * 1.35;
      var y = h * 0.04 + dhikrPx * 0.5;
      for (final line in lines.take(2)) {
        ctx.fillText(line, w / 2, y);
        y += lineH;
      }
      // العدد بأرقام غربية ضخمة: يبدأ من ~45% من الارتفاع ويقلّص
      // حتى يدخل في 92% من العرض.
      final countStr = snap.count.toString();
      var countPx = (h * 0.45).round();
      ctx.fillStyle = _css(snap.primary);
      ctx.font = '800 ${countPx}px $latinFont';
      while (countPx > 20 && _textWidth(ctx, countStr) > w * 0.92) {
        countPx = (countPx * 0.9).floor();
        ctx.font = '800 ${countPx}px $latinFont';
      }
      final countY = hasGoal ? h * 0.46 : h * 0.52;
      ctx.fillText(countStr, w / 2, countY);
      if (hasGoal) {
        // شريط التقدم (عرض 70%) + نص «عدد / هدف» تحته.
        final barW = w * 0.70;
        final barH = (h * 0.03).clamp(4.0, 16.0);
        final barX = (w - barW) / 2;
        final barY = h * 0.78 - barH / 2;
        final progress =
            (snap.count / snap.goal).clamp(0.0, 1.0).toDouble();
        ctx.fillStyle = _cssWithAlpha(snap.onContainer, 0.25);
        _roundRect(ctx, barX, barY, barW, barH, barH / 2);
        ctx.fill();
        ctx.fillStyle = _css(snap.primary);
        if (progress > 0) {
          // RTL: الملء يبدأ من اليمين لا من اليسار.
          final fillW = barW * progress;
          _roundRect(ctx, barX + barW - fillW, barY, fillW, barH, barH / 2);
          ctx.fill();
        }
        ctx.fillStyle = _cssWithAlpha(snap.onContainer, 0.85);
        final goalPx = (h * 0.045).round();
        ctx.font = 'bold ${goalPx}px $latinFont';
        ctx.fillText('$countStr / ${snap.goal}', w / 2, h * 0.86);
      }
      // سطر تلميح سفلي: التالي +1، السابق -1.
      ctx.fillStyle = _cssWithAlpha(snap.onContainer, 0.65);
      final hintPx = (h * 0.04).round();
      ctx.font = 'bold ${hintPx}px $arabicFont';
      ctx.fillText('التالي +1  •  السابق -1', w / 2, hasGoal ? h * 0.94 : h * 0.90);
      // إطار جديد للفيديو فوراً (وإلا قد يبقى الإطار القديم في الـ PiP).
      try {
        final tracks = _miniStream?.getVideoTracks();
        if (tracks != null && tracks.isNotEmpty) {
          js_util.callMethod(tracks.first, 'requestFrame', []);
        }
      } catch (_) {}
    } catch (_) {}
  }

  /// مستطيل مستدير على الـ canvas (المسار فقط، بلا ملء).
  static void _roundRect(html.CanvasRenderingContext2D ctx, double x,
      double y, double w, double h, double r) {
    ctx.beginPath();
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

  /// تحديث الرقم في الوضع النشط (نافذة PiP / فيديو PiP / إشعار ثابت).
  static Future<void> updateMiniCounter(MiniSnapshot snap) async {
    try {
      _updateMediaSessionMetadata(snap);
      if (_pipWin != null) {
        final countEl = _pipCountEl;
        if (countEl != null) {
          js_util.setProperty(countEl, 'textContent', snap.countText);
        }
        final dhikrEl = _pipDhikrEl;
        if (dhikrEl != null) {
          js_util.setProperty(dhikrEl, 'textContent', snap.dhikrText);
        }
        final autoEl = _pipAutoEl;
        if (autoEl != null) {
          js_util.setProperty(autoEl, 'textContent', _miniAutoLabel(snap));
        }
        return;
      }
      if (_miniVideo != null) {
        _drawMiniCanvas(snap);
        return;
      }
      if (_miniNotifActive) {
        await writeMiniStateToIdb(snap.toIdbMap());
        await sendMiniToSw(snap.toSwMap());
      }
    } catch (_) {}
  }

  /// إغلاق أي وضع عائم نشط.
  static Future<void> closeMiniCounter() async {
    try {
      final win = _pipWin;
      _pipWin = null;
      _pipCountEl = null;
      _pipDhikrEl = null;
      _pipAutoEl = null;
      if (win != null) {
        try {
          js_util.callMethod(win, 'close', []);
        } catch (_) {}
      }
      if (_miniVideo != null) _cleanupVideoPip();
      if (_miniNotifActive) {
        _miniNotifActive = false;
        await sendMiniToSw({'type': 'tasbih-mini-hide'});
      }
    } catch (_) {}
  }

  /// فتح الإشعار الثابت (الاحتياطي): حفظ الحالة في IndexedDB + رسالة للـ SW.
  static Future<bool> openNotificationMini(MiniSnapshot snap) async {
    try {
      await writeMiniStateToIdb(snap.toIdbMap());
      final ok = await sendMiniToSw(snap.toSwMap());
      if (!ok) return false;
      _miniNotifActive = true;
      return true;
    } catch (_) {
      return false;
    }
  }

  // ---------- Media Session ----------
  /// metadata + أزرار: السابق ← تراجع (-1)، التالي ← +1،
  /// تشغيل ← استئناف/بدء التلقائي، إيقاف ← إيقاف التلقائي.
  static void setupMediaSession(MiniSnapshot snap) {
    try {
      if (!supportsMediaSession) return;
      _updateMediaSessionMetadata(snap);
      final ms = js_util.getProperty(html.window.navigator, 'mediaSession');
      js_util.callMethod(ms, 'setActionHandler', [
        'previoustrack',
        js_util.allowInterop((_) => onMiniAction?.call('undo')),
      ]);
      js_util.callMethod(ms, 'setActionHandler', [
        'nexttrack',
        js_util.allowInterop((_) => onMiniAction?.call('tap')),
      ]);
      js_util.callMethod(ms, 'setActionHandler', [
        'play',
        js_util.allowInterop((_) => onMiniAction?.call('autoStart')),
      ]);
      js_util.callMethod(ms, 'setActionHandler', [
        'pause',
        js_util.allowInterop((_) => onMiniAction?.call('autoPause')),
      ]);
    } catch (_) {}
  }

  static void _updateMediaSessionMetadata(MiniSnapshot snap) {
    try {
      final ms = js_util.getProperty(html.window.navigator, 'mediaSession');
      if (ms == null) return;
      final ctor = js_util.getProperty(html.window, 'MediaMetadata');
      if (ctor == null) return;
      final meta = js_util.callConstructor(ctor, [
        js_util.jsify({
          'title': snap.dhikrText,
          'artist': 'سبحة إلكترونية ذكية',
          'album': 'سبحة إلكترونية ذكية',
        }),
      ]);
      js_util.setProperty(ms, 'metadata', meta);
      // حالة التشغيل تعكس أيقونة تشغيل/إيقاف في نافذة الـ PiP:
      // 'playing' أثناء التلقائي (الأيقونة = إيقاف)، و'paused' عند
      // التوقف (الأيقونة = تشغيل).
      try {
        js_util.setProperty(
            ms, 'playbackState', snap.autoRunning ? 'playing' : 'paused');
      } catch (_) {}
    } catch (_) {}
  }

  // ---------- IndexedDB: حالة الإشعار الثابت ----------
  // القاعدة 'tasbih-mini'، المخزن 'state'، السجل 'current' (نص JSON
  // لتفادي أي مشاكل تحويل بين Dart وJS). الوصول كله عبر js_util
  // (لا `dart:indexed_db` — غير متاح كـ import في هذا الإصدار).

  static Future<Object?> _idbRequest(Object request) {
    final completer = Completer<Object?>();
    js_util.setProperty(
        request,
        'onsuccess',
        js_util.allowInterop((Object? e) {
          Object? result;
          try {
            if (e != null) {
              final target = js_util.getProperty(e, 'target');
              if (target != null) {
                result = js_util.getProperty(target, 'result');
              }
            }
          } catch (_) {}
          if (!completer.isCompleted) completer.complete(result);
        }));
    js_util.setProperty(request, 'onerror',
        js_util.allowInterop((Object? _) {
      if (!completer.isCompleted) {
        completer.completeError(StateError('IndexedDB request failed'));
      }
    }));
    return completer.future;
  }

  static Future<Object> _openMiniDb() async {
    final factory = js_util.getProperty(html.window, 'indexedDB');
    if (factory == null) throw StateError('IndexedDB غير متاح');
    final request = js_util.callMethod(factory, 'open', ['tasbih-mini', 1]);
    js_util.setProperty(
        request,
        'onupgradeneeded',
        js_util.allowInterop((Object? e) {
          try {
            if (e == null) return;
            final target = js_util.getProperty(e, 'target');
            if (target == null) return;
            final db = js_util.getProperty(target, 'result');
            final stores = js_util.getProperty(db, 'objectStoreNames');
            final has = js_util.callMethod(stores, 'contains', ['state']);
            if (has != true) {
              js_util.callMethod(db, 'createObjectStore', ['state']);
            }
          } catch (_) {}
        }));
    final db = await _idbRequest(request);
    if (db == null) throw StateError('IndexedDB open failed');
    return db;
  }

  static Future<void> writeMiniStateToIdb(Map<String, dynamic> state) async {
    try {
      final db = await _openMiniDb();
      final tx =
          js_util.callMethod(db, 'transaction', ['state', 'readwrite']);
      final store = js_util.callMethod(tx, 'objectStore', ['state']);
      final req = js_util.callMethod(
          store, 'put', [jsonEncode(state), 'current']);
      await _idbRequest(req);
      final done = Completer<void>();
      js_util.setProperty(
          tx, 'oncomplete', js_util.allowInterop((Object? _) {
        if (!done.isCompleted) done.complete();
      }));
      js_util.setProperty(tx, 'onerror', js_util.allowInterop((Object? _) {
        if (!done.isCompleted) done.complete();
      }));
      await done.future
          .timeout(const Duration(seconds: 2), onTimeout: () {});
      js_util.callMethod(db, 'close', []);
    } catch (_) {}
  }

  static Future<Map<String, dynamic>?> readMiniStateFromIdb() async {
    try {
      final db = await _openMiniDb();
      final tx = js_util.callMethod(db, 'transaction', ['state', 'readonly']);
      final store = js_util.callMethod(tx, 'objectStore', ['state']);
      final req = js_util.callMethod(store, 'get', ['current']);
      final value = await _idbRequest(req);
      js_util.callMethod(db, 'close', []);
      if (value is String && value.isNotEmpty) {
        final decoded = jsonDecode(value);
        if (decoded is Map<String, dynamic>) return decoded;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// إرسال رسالة للـ Service Worker (controller أو active). يرجع false
  /// لو مفيش SW متاح.
  static Future<bool> sendMiniToSw(Map<String, dynamic> message) async {
    try {
      final container = html.window.navigator.serviceWorker;
      if (container == null) return false;
      html.ServiceWorker? target = container.controller;
      target ??= (await container.ready).active;
      if (target == null) return false;
      target.postMessage(js_util.jsify(message));
      return true;
    } catch (_) {
      return false;
    }
  }

  // ---------- Ticker: Worker أولاً، وsetInterval احتياطياً ----------
  // لا نعتمد على requestAnimationFrame (يتوقف في الخلفية).
  // التحديثات الأساسية فورية عند كل تغيير حالة؛ الـ ticker أمان إضافي
  // لإعادة رسم الـ canvas في الخلفية.
  static String get tickerMode => _tickerMode;

  static void startMiniTicker(void Function() onTick) {
    stopMiniTicker();
    try {
      const js = "setInterval(function(){postMessage('tick');},500);";
      final blob = html.Blob([js], 'text/javascript');
      final url = html.Url.createObjectUrlFromBlob(blob);
      final worker = html.Worker(url);
      worker.onMessage.listen((_) => onTick());
      worker.onError.listen((_) {
        // فشل الـ Worker بعد إنشائه: التحويل لـ Timer.
        if (_tickerWorker == worker) {
          _tickerWorker = null;
          _tickerTimer =
              Timer.periodic(const Duration(milliseconds: 500), (_) {
            onTick();
          });
          _tickerMode = 'timer';
        }
      });
      _tickerWorker = worker;
      _tickerMode = 'worker';
    } catch (_) {
      _tickerTimer =
          Timer.periodic(const Duration(milliseconds: 500), (_) => onTick());
      _tickerMode = 'timer';
    }
  }

  static void stopMiniTicker() {
    _tickerWorker?.terminate();
    _tickerWorker = null;
    _tickerTimer?.cancel();
    _tickerTimer = null;
    _tickerMode = 'none';
  }

  static void reloadApp() {
    try {
      html.window.location.reload();
    } catch (_) {}
  }
}
