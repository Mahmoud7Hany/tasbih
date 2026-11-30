// الصوت — Sound service.
// الويب: نغمات عبر Web Audio API. غير ذلك: صامت (لا يكسر التطبيق).
// الصوت المختلف عند الإتمام: نغمتان متتاليتان أعلى.

import '../models/settings.dart';
import 'web_apis.dart';

class SoundService {
  AppSettings _settings;
  SoundService(this._settings);

  void updateSettings(AppSettings s) => _settings = s;

  bool get enabled => _settings.soundType != SoundType.silent;

  Future<void> playClick() async {
    if (!enabled) return;
    final volume = _settings.soundVolume;
    if (_settings.soundType == SoundType.beep) {
      await WebApis.playTone(
          frequencyHz: 880, durationSeconds: 0.12, volume: volume);
    } else {
      await WebApis.playTone(
          frequencyHz: 1250, durationSeconds: 0.05, volume: volume * 0.8);
    }
  }

  /// صوت الإتمام: نغمتان (mi ثم sol) — مختلف بوضوح عن النقر.
  Future<void> playComplete() async {
    if (!enabled) return;
    final volume = _settings.soundVolume;
    await WebApis.playTone(
        frequencyHz: 660, durationSeconds: 0.15, volume: volume);
    await Future.delayed(const Duration(milliseconds: 160));
    await WebApis.playTone(
        frequencyHz: 990, durationSeconds: 0.25, volume: volume);
  }
}
