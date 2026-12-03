// منطق العداد المصغر النقي — Pure logic (بلا واجهات متصفح).
// اختيار الوضع حسب الدعم، ودمج حالة الإشعار من IndexedDB،
// ونص الحالة. كل الدوال هنا خالصة وقابلة للاختبار بدون ويب.

/// أوضاع العداد العائم، بالترتيب المفضّل:
/// نافذة PiP تفاعلية (سطح مكتب) ← فيديو PiP (أندرويد) ← إشعار ثابت.
/// على أندرويد الأصلي (APK): نافذة overlay حقيقية + خدمة أمامية.
enum MiniMode { none, documentPip, videoPip, notification, androidOverlay }

/// حجم النافذة العائمة (اختيار المستخدم في الإعدادات).
enum MiniPipSize { small, medium, large }

/// أبعاد الـ canvas لفيديو PiP حسب الحجم المختار.
/// كلها داخل حد Chromium لنسبة الأبعاد [1/2.39, 2.39]:
/// صغير 16:9 عريضة قصيرة، متوسط 4:3، كبير مربعة 1:1 (الأكبر افتراضياً).
({int width, int height}) pipCanvasSize(MiniPipSize size) {
  switch (size) {
    case MiniPipSize.small:
      return (width: 640, height: 360);
    case MiniPipSize.medium:
      return (width: 640, height: 480);
    case MiniPipSize.large:
      return (width: 600, height: 600);
  }
}

/// أبعاد نافذة document PiP (سطح المكتب) حسب الحجم المختار.
({int width, int height}) pipWindowSize(MiniPipSize size) {
  switch (size) {
    case MiniPipSize.small:
      return (width: 380, height: 230);
    case MiniPipSize.medium:
      return (width: 480, height: 320);
    case MiniPipSize.large:
      return (width: 560, height: 440);
  }
}

/// أبعاد نافذة الـ overlay في الـ APK (بالـ dp المنطقية؛ تُحوَّل
/// لبكسلات عند الفتح حسب كثافة الشاشة لأن المضيف الأصلي يأخذ بكسلات).
/// أطول من السابق (240×170 كانت ضيقة وتفيض بـ 43px على الجهاز):
/// التخطيط الجديد كسري بالكامل فلا يفيض أبداً، لكن هذه الأبعاد
/// تضمن مساحة مريحة للعدد الكبير وزر +1.
/// صغير 250×210، متوسط 310×260، كبير 370×310 (الأكبر افتراضياً).
({int width, int height}) overlaySizeDp(MiniPipSize size) {
  switch (size) {
    case MiniPipSize.small:
      return (width: 250, height: 210);
    case MiniPipSize.medium:
      return (width: 310, height: 260);
    case MiniPipSize.large:
      return (width: 370, height: 310);
  }
}

/// تحويل أبعاد الـ dp لبكسلات حسب كثافة الشاشة.
({int width, int height}) overlaySizePx(MiniPipSize size, double density) {
  final dp = overlaySizeDp(size);
  final d = density <= 0 ? 1.0 : density;
  return (
    width: (dp.width * d).round(),
    height: (dp.height * d).round(),
  );
}

/// اختيار أفضل وضع متاح حسب أعلام الدعم.
MiniMode pickMiniMode({
  required bool documentPip,
  required bool videoPip,
  required bool notification,
}) {
  if (documentPip) return MiniMode.documentPip;
  if (videoPip) return MiniMode.videoPip;
  if (notification) return MiniMode.notification;
  return MiniMode.none;
}

/// فرق العدد الواجب تطبيقه من حالة بعيدة (IndexedDB) على العداد المحلي.
/// الأحدث يكسب: لو الحالة البعيدة أقدم من المحلية أو بنفس وقتها، الفرق صفر.
/// قد يكون الفرق سالباً (مثلاً لو العداد اتصفّر من الإشعار) فيُطبَّق بالنقص.
int mergeMiniDelta({
  required int localCount,
  required int localUpdatedAtMs,
  required int remoteCount,
  required int remoteUpdatedAtMs,
}) {
  if (remoteUpdatedAtMs <= localUpdatedAtMs) return 0;
  return remoteCount - localCount;
}

/// نص الحالة المعروض في الإعدادات.
String miniStatusText({
  required bool enabled,
  required MiniMode activeMode,
  required bool anySupported,
}) {
  if (!enabled) return 'مغلق';
  switch (activeMode) {
    case MiniMode.documentPip:
      return 'مفتوح: نافذة عائمة';
    case MiniMode.videoPip:
      return 'مفتوح: نافذة فيديو عائمة';
    case MiniMode.notification:
      return 'مفتوح: إشعار ثابت';
    case MiniMode.androidOverlay:
      return 'مفتوح: نافذة عائمة فوق التطبيقات';
    case MiniMode.none:
      return anySupported
          ? 'اضغط زر «عداد عائم» في شاشة السبحة لفتحه'
          : 'غير مدعوم في هذا المتصفح';
  }
}

/// لقطة حالة تُمرَّر لطبقة المتصفح (الألوان كـ ARGB ints).
class MiniSnapshot {
  final int count;
  final String countText;
  final String dhikrText;
  final String dhikrId;
  final bool autoRunning;
  final bool autoPaused;
  final int primary;
  final int container;
  final int onContainer;
  final int surface;
  final int updatedAtMs;
  final bool useArabicDigits;

  /// حجم النافذة العائمة المطلوب (لرسم الـ canvas ونافذة document PiP).
  final MiniPipSize pipSize;

  /// هدف الذكر الحالي (0 = مفتوح بلا حد) — لشريط التقدم في الـ canvas.
  final int goal;

  const MiniSnapshot({
    required this.count,
    required this.countText,
    required this.dhikrText,
    required this.dhikrId,
    required this.autoRunning,
    required this.autoPaused,
    required this.primary,
    required this.container,
    required this.onContainer,
    required this.surface,
    required this.updatedAtMs,
    required this.useArabicDigits,
    this.pipSize = MiniPipSize.large,
    this.goal = 0,
  });

  /// ما يُحفظ في IndexedDB (حالة الإشعار الثابت).
  Map<String, dynamic> toIdbMap({bool active = true}) => {
        'count': count,
        'dhikrId': dhikrId,
        'dhikrText': dhikrText,
        'autoRunning': autoRunning,
        'updatedAtMs': updatedAtMs,
        'useArabicDigits': useArabicDigits,
        'active': active,
      };

  /// ما يُرسَل للـ Service Worker لإظهار/تحديث الإشعار الثابت.
  Map<String, dynamic> toSwMap() => {
        'type': 'tasbih-mini-show',
        'count': count,
        'countText': countText,
        'dhikrText': dhikrText,
        'dhikrId': dhikrId,
        'autoRunning': autoRunning,
        'updatedAtMs': updatedAtMs,
        'useArabicDigits': useArabicDigits,
        'active': true,
      };
}

/// حالة بعيدة مقروءة من IndexedDB.
class MiniRemoteState {
  final int count;
  final int updatedAtMs;
  const MiniRemoteState({required this.count, required this.updatedAtMs});
}
