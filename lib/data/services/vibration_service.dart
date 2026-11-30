// الاهتزاز — Vibration service.
// مدة الاهتزاز تتناسب مع الشدة في الإعدادات. غير المدعوم = لا شيء.

import '../models/settings.dart';
import 'web_apis.dart';

class VibrationService {
  AppSettings _settings;
  VibrationService(this._settings);

  void updateSettings(AppSettings s) => _settings = s;

  bool get supported => WebApis.supportsVibration;
  bool get enabled => _settings.vibrationEnabled && supported;

  int get _tapMs => (15 + _settings.vibrationIntensity * 45).round();

  Future<void> vibrateTap() async {
    if (!enabled) return;
    await WebApis.vibrate(_tapMs);
  }

  Future<void> vibrateComplete() async {
    if (!enabled) return;
    await WebApis.vibrate(200);
  }
}
