// نموذج الإعدادات — App settings model (Pure Dart).
// كل حقل له قيمة افتراضية؛ أي بيانات تالفة تُستعاد للافتراضي.

import 'dart:convert';

enum ThemeModeChoice { system, light, dark }

enum ColorTheme { emerald, calmBlue, violet, warmBrown, amoled }

enum SoundType { click, beep, silent }

class AppSettings {
  final ThemeModeChoice themeMode;
  final ColorTheme colorTheme;
  final double fontScale; // 0.85 .. 1.4
  final bool? arabicDigitsExplicit; // true/false = اختيار صريح، null = تلقائي حسب اللغة
  final SoundType soundType;
  final double soundVolume; // 0.0 .. 1.0
  final bool vibrationEnabled;
  final double vibrationIntensity; // 0.0 .. 1.0 (تتحكم في مدة الاهتزاز)
  final double defaultAutoInterval; // ثوانٍ 0.3 .. 10
  final int dailyGoal; // هدف يومي
  final bool remindersEnabled;
  final String reminderMorning; // HH:MM
  final String reminderEvening; // HH:MM
  final bool wakeLockEnabled;
  final bool installBannerDismissed;
  final bool notificationsAsked; // هل طلبنا إذن الإشعارات من قبل؟ (مرة واحدة فقط عند تفعيل التذكيرات)
  // إعدادات إضافية قررناها لمستخدم عادي (بدون سؤال):
  final bool showProgressBar; // إظهار/إخفاء شريط التقدم
  final bool largeButton; // تكبير زر السبحة
  final bool reduceAnimations; // إيقاف الأنيميشن لتوفير البطارية
  final bool onboardingSeen; // هل شاهد شاشة التعريف أول مرة؟
  final String? lastBackupAt; // تاريخ آخر نسخة احتياطية (ISO)

  const AppSettings({
    this.themeMode = ThemeModeChoice.system,
    this.colorTheme = ColorTheme.emerald,
    this.fontScale = 1.0,
    this.arabicDigitsExplicit,
    this.soundType = SoundType.click,
    this.soundVolume = 0.7,
    this.vibrationEnabled = true,
    this.vibrationIntensity = 0.7,
    this.defaultAutoInterval = 1.0,
    this.dailyGoal = 1000,
    this.remindersEnabled = false,
    this.reminderMorning = '06:00',
    this.reminderEvening = '18:00',
    this.wakeLockEnabled = false,
    this.installBannerDismissed = false,
    this.notificationsAsked = false,
    this.showProgressBar = true,
    this.largeButton = false,
    this.reduceAnimations = false,
    this.onboardingSeen = false,
    this.lastBackupAt,
  });

  /// هل نعرض الأرقام العربية؟ الافتراضي عربي دائماً (التطبيق عربي فقط).
  bool get showArabicDigits => arabicDigitsExplicit ?? true;

  AppSettings copyWith({
    ThemeModeChoice? themeMode,
    ColorTheme? colorTheme,
    double? fontScale,
    bool? arabicDigitsExplicit,
    SoundType? soundType,
    double? soundVolume,
    bool? vibrationEnabled,
    double? vibrationIntensity,
    double? defaultAutoInterval,
    int? dailyGoal,
    bool? remindersEnabled,
    String? reminderMorning,
    String? reminderEvening,
    bool? wakeLockEnabled,
    bool? installBannerDismissed,
    bool? notificationsAsked,
    bool? showProgressBar,
    bool? largeButton,
    bool? reduceAnimations,
    bool? onboardingSeen,
    String? lastBackupAt,
  }) {
    return AppSettings(
      themeMode: themeMode ?? this.themeMode,
      colorTheme: colorTheme ?? this.colorTheme,
      fontScale: fontScale ?? this.fontScale,
      arabicDigitsExplicit:
          arabicDigitsExplicit ?? this.arabicDigitsExplicit,
      soundType: soundType ?? this.soundType,
      soundVolume: soundVolume ?? this.soundVolume,
      vibrationEnabled: vibrationEnabled ?? this.vibrationEnabled,
      vibrationIntensity: vibrationIntensity ?? this.vibrationIntensity,
      defaultAutoInterval: defaultAutoInterval ?? this.defaultAutoInterval,
      dailyGoal: dailyGoal ?? this.dailyGoal,
      remindersEnabled: remindersEnabled ?? this.remindersEnabled,
      reminderMorning: reminderMorning ?? this.reminderMorning,
      reminderEvening: reminderEvening ?? this.reminderEvening,
      wakeLockEnabled: wakeLockEnabled ?? this.wakeLockEnabled,
      installBannerDismissed:
          installBannerDismissed ?? this.installBannerDismissed,
      notificationsAsked: notificationsAsked ?? this.notificationsAsked,
      showProgressBar: showProgressBar ?? this.showProgressBar,
      largeButton: largeButton ?? this.largeButton,
      reduceAnimations: reduceAnimations ?? this.reduceAnimations,
      onboardingSeen: onboardingSeen ?? this.onboardingSeen,
      lastBackupAt: lastBackupAt ?? this.lastBackupAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'themeMode': themeMode.name,
        'colorTheme': colorTheme.name,
        'fontScale': fontScale,
        'arabicDigitsExplicit': arabicDigitsExplicit,
        'soundType': soundType.name,
        'soundVolume': soundVolume,
        'vibrationEnabled': vibrationEnabled,
        'vibrationIntensity': vibrationIntensity,
        'defaultAutoInterval': defaultAutoInterval,
        'dailyGoal': dailyGoal,
        'remindersEnabled': remindersEnabled,
        'reminderMorning': reminderMorning,
        'reminderEvening': reminderEvening,
        'wakeLockEnabled': wakeLockEnabled,
        'installBannerDismissed': installBannerDismissed,
        'notificationsAsked': notificationsAsked,
        'showProgressBar': showProgressBar,
        'largeButton': largeButton,
        'reduceAnimations': reduceAnimations,
        'onboardingSeen': onboardingSeen,
        'lastBackupAt': lastBackupAt,
      };

  static T _enum<T extends Enum>(List<T> values, Object? raw, T fallback) {
    for (final v in values) {
      if (v.name == raw) return v;
    }
    return fallback;
  }

  /// قراءة متسامحة: أي حقل تالف يرجع لقيمته الافتراضية.
  factory AppSettings.fromJson(String? raw) {
    if (raw == null || raw.isEmpty) return const AppSettings();
    try {
      final json = jsonDecode(raw);
      if (json is! Map<String, dynamic>) return const AppSettings();
      double numD(Object? v, double fallback) {
        if (v is num) return v.toDouble().clamp(0.0, 10.0);
        return fallback;
      }

      return AppSettings(
        themeMode: _enum(ThemeModeChoice.values, json['themeMode'],
            ThemeModeChoice.system),
        colorTheme: _enum(
            ColorTheme.values, json['colorTheme'], ColorTheme.emerald),
        fontScale: (numD(json['fontScale'], 1.0)).clamp(0.85, 1.4),
        arabicDigitsExplicit: json['arabicDigitsExplicit'] is bool
            ? json['arabicDigitsExplicit'] as bool
            : null,
        soundType:
            _enum(SoundType.values, json['soundType'], SoundType.click),
        soundVolume: numD(json['soundVolume'], 0.7).clamp(0.0, 1.0),
        vibrationEnabled: json['vibrationEnabled'] != false,
        vibrationIntensity:
            numD(json['vibrationIntensity'], 0.7).clamp(0.0, 1.0),
        defaultAutoInterval:
            numD(json['defaultAutoInterval'], 1.0).clamp(0.3, 10.0),
        dailyGoal: json['dailyGoal'] is int
            ? (json['dailyGoal'] as int).clamp(10, 100000)
            : 1000,
        remindersEnabled: json['remindersEnabled'] == true,
        reminderMorning: '${json['reminderMorning'] ?? '06:00'}',
        reminderEvening: '${json['reminderEvening'] ?? '18:00'}',
        wakeLockEnabled: json['wakeLockEnabled'] == true,
        installBannerDismissed: json['installBannerDismissed'] == true,
        notificationsAsked: json['notificationsAsked'] == true,
        showProgressBar: json['showProgressBar'] != false,
        largeButton: json['largeButton'] == true,
        reduceAnimations: json['reduceAnimations'] == true,
        onboardingSeen: json['onboardingSeen'] == true,
        lastBackupAt: json['lastBackupAt'] is String
            ? json['lastBackupAt'] as String
            : null,
      );
    } catch (_) {
      return const AppSettings();
    }
  }

  String toJsonString() => jsonEncode(toJson());
}
