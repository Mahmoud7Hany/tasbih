// بديل خارج الويب — Non-web stub: كل الميزات "غير مدعومة" بهدوء.
// The app keeps working; features are simply disabled with an explanation.

import 'package:flutter/foundation.dart';

import '../../core/logic/mini_counter_logic.dart';

class WebApis {
  static final ValueNotifier<bool> installAvailable =
      ValueNotifier<bool>(false);
  static final ValueNotifier<bool> updateAvailable =
      ValueNotifier<bool>(false);

  /// يُستدعى عند رجوع الصفحة للمقدمة (visibilitychange -> visible).
  static void Function()? onVisibilityReturn;

  /// أفعال العداد المصغر (خارج الويب: لا تُستدعى أبداً).
  static void Function(String action)? onMiniAction;
  static void Function()? onPipClosed;

  static void ensureInitialized() {}

  /// هل التطبيق يعمل مثبّتاً (standalone)؟ خارج الويب: لا.
  static bool get isStandalone => false;

  static bool get supportsVibration => false;
  static bool get supportsWakeLock => false;
  static bool get supportsShare => false;

  // العداد المصغر — خارج الويب: كل شيء غير مدعوم بهدوء.
  static bool get supportsDocumentPip => false;
  static bool get supportsVideoPip => false;
  static bool get supportsMediaSession => false;
  static bool get supportsNotifications => false;
  static bool get supportsAnyMini => false;
  static String get notificationPermission => 'denied';
  static Future<String> requestNotificationPermission() async => 'denied';
  static Future<bool> openDocumentPip(MiniSnapshot snap) async => false;
  static Future<bool> openVideoPip(MiniSnapshot snap) async => false;
  static Future<bool> openNotificationMini(MiniSnapshot snap) async => false;
  static Future<void> updateMiniCounter(MiniSnapshot snap) async {}
  static Future<void> closeMiniCounter() async {}
  static void setupMediaSession(MiniSnapshot snap) {}
  static Future<void> writeMiniStateToIdb(Map<String, dynamic> state) async {}
  static Future<Map<String, dynamic>?> readMiniStateFromIdb() async => null;
  static Future<bool> sendMiniToSw(Map<String, dynamic> message) async =>
      false;
  static String get tickerMode => 'none';
  static void startMiniTicker(void Function() onTick) {}
  static void stopMiniTicker() {}

  static Future<bool> promptInstall() async => false;
  static Future<bool> vibrate(int milliseconds) async => false;

  static Future<bool> playTone({
    required double frequencyHz,
    required double durationSeconds,
    required double volume,
  }) async =>
      false;

  static Future<bool> acquireWakeLock() async => false;
  static Future<void> releaseWakeLock() async {}

  static Future<bool> shareText(String text) async => false;
  static Future<bool> copyToClipboard(String text) async => false;
  static Future<void> downloadFile(
      String fileName, List<int> bytes, String mimeType) async {}
  static Future<String?> pickTextFile() async => null;

  /// رسم كارت الإنجاز كـ PNG عبر canvas (خارج الويب: غير مدعوم).
  static Future<List<int>?> renderShareCardPng({
    required String dhikrText,
    required String countText,
    required String dateText,
    required int primary,
    required int container,
    required int onContainer,
  }) async =>
      null;

  static void reloadApp() {}
}
