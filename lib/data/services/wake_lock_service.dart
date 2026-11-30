// Wake Lock — إبقاء الشاشة مضاءة أثناء الجلسة المفتوحة فقط.
// اختياري من الإعدادات؛ الفشل (متصفح غير داعم أو رفض) يعطّل الميزة
// بهدوء ويُبلَّغ للواجهة عبر [lastError] بدون كسر التطبيق.

import '../models/settings.dart';
import 'web_apis.dart';

class WakeLockService {
  AppSettings _settings;
  bool _held = false;
  String? lastError;

  WakeLockService(this._settings);

  void updateSettings(AppSettings s) => _settings = s;

  bool get supported => WebApis.supportsWakeLock;
  bool get enabled => _settings.wakeLockEnabled;
  bool get isHeld => _held;

  Future<bool> acquire() async {
    lastError = null;
    if (!enabled) return false;
    if (!supported) {
      lastError = 'متصفحك لا يدعم إبقاء الشاشة مضاءة';
      return false;
    }
    if (_held) return true;
    final ok = await WebApis.acquireWakeLock();
    if (ok) {
      _held = true;
    } else {
      lastError = 'تعذّر إبقاء الشاشة مضاءة في هذا المتصفح';
    }
    return ok;
  }

  Future<void> release() async {
    if (!_held) return;
    await WebApis.releaseWakeLock();
    _held = false;
  }
}
