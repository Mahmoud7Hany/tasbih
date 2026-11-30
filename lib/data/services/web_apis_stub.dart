// بديل خارج الويب — Non-web stub: كل الميزات "غير مدعومة" بهدوء.
// The app keeps working; features are simply disabled with an explanation.

import 'package:flutter/foundation.dart';

class WebApis {
  static final ValueNotifier<bool> installAvailable =
      ValueNotifier<bool>(false);
  static final ValueNotifier<bool> updateAvailable =
      ValueNotifier<bool>(false);

  /// يُستدعى عند رجوع الصفحة للمقدمة (visibilitychange -> visible).
  static void Function()? onVisibilityReturn;

  static void ensureInitialized() {}

  /// هل التطبيق يعمل مثبّتاً (standalone)؟ خارج الويب: لا.
  static bool get isStandalone => false;

  static bool get supportsVibration => false;
  static bool get supportsNotifications => false;
  static bool get supportsWakeLock => false;
  static bool get supportsShare => false;

  static Future<bool> promptInstall() async => false;
  static Future<bool> vibrate(int milliseconds) async => false;

  static Future<bool> playTone({
    required double frequencyHz,
    required double durationSeconds,
    required double volume,
  }) async =>
      false;

  static Future<String> requestNotificationPermission() async =>
      'unsupported';
  static String get notificationPermission => 'unsupported';
  static Future<bool> showNotification(String title, String body) async =>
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
