// الإشعارات — Notification service.
// الإذن يُطلب في لحظة منطقية فقط: عند تفعيل التذكيرات أو أول إتمام
// هدف، وبشرح ودود — وليس عند أول فتح. الرفض يعطّل الميزة فقط.
// ملاحظة صادقة: في الويب بلا سيرفر، الإشعار يظهر والتطبيق مفتوح
// (أو في تبويب خلفي) عبر Notification API؛ إشعار push من Service
// Worker أثناء إغلاق المتصفح يحتاج سيرفراً وهو خارج نطاق هذا المشروع.

import 'web_apis.dart';

class NotificationService {
  const NotificationService();

  bool get supported => WebApis.supportsNotifications;

  /// 'granted' | 'denied' | 'default' | 'unsupported'
  String get permission => WebApis.notificationPermission;

  bool get granted => permission == 'granted';

  /// طلب الإذن (بعد شرح ودود في الواجهة). يرجع true لو سُمح.
  Future<bool> requestPermission() async {
    if (!supported) return false;
    final result = await WebApis.requestNotificationPermission();
    return result == 'granted';
  }

  Future<bool> showCompletion(String dhikrText, int count) async {
    if (!granted) return false;
    return WebApis.showNotification(
      'ما شاء الله! اكتمل الهدف',
      'أكملت $count من «$dhikrText» — تقبّل الله منك',
    );
  }

  Future<bool> showReminder(String title, String body) async {
    if (!granted) return false;
    return WebApis.showNotification(title, body);
  }
}
