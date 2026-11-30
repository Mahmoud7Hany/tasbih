// الثيمات — App themes (Material 3).
// 5 ثيمات لونية × نهاري/ليلي/حسب النظام. أسود AMOLED بخلفية سوداء تماماً.

import 'package:flutter/material.dart';
import '../../data/models/settings.dart';

class AppTheme {
  static Color seedFor(ColorTheme theme, Brightness brightness) {
    switch (theme) {
      case ColorTheme.emerald:
        return const Color(0xFF0E7C5B);
      case ColorTheme.calmBlue:
        return const Color(0xFF2F6F9F);
      case ColorTheme.violet:
        return const Color(0xFF6C4AB6);
      case ColorTheme.warmBrown:
        return const Color(0xFF8A5A2B);
      case ColorTheme.amoled:
        return const Color(0xFF0E7C5B);
    }
  }

  static ThemeData build(AppSettings settings, Brightness platformBrightness) {
    final wantDark = settings.themeMode == ThemeModeChoice.dark ||
        (settings.themeMode == ThemeModeChoice.system &&
            platformBrightness == Brightness.dark);
    final brightness = wantDark ? Brightness.dark : Brightness.light;
    final seed = seedFor(settings.colorTheme, brightness);
    final isAmoled =
        settings.colorTheme == ColorTheme.amoled && wantDark;

    final scheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: brightness,
    );

    final finalScheme = isAmoled
        ? scheme.copyWith(
            surface: Colors.black,
            surfaceContainerLowest: Colors.black,
            surfaceContainerLow: const Color(0xFF0A0A0A),
            surfaceContainer: const Color(0xFF121212),
            surfaceContainerHigh: const Color(0xFF1A1A1A),
            onSurface: Colors.white,
          )
        : scheme;

    final base = ThemeData(
      colorScheme: finalScheme,
      brightness: brightness,
      useMaterial3: true,
      // خط عربي مضمّن محلياً (أوفلاين بالكامل، بلا تحميل من الإنترنت).
      fontFamily: 'NotoNaskhArabic',
      // بدائل للحروف غير الموجودة في خط النسخ (= ( ) + - / والأرقام اللاتينية).
      fontFamilyFallback: const ['NotoSansArabic', 'DejaVuSans', 'Roboto'],
      scaffoldBackgroundColor:
          isAmoled ? Colors.black : finalScheme.surface,
    );

    return base.copyWith(
      textTheme: base.textTheme.apply(
        fontSizeFactor: settings.fontScale,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: finalScheme.surface,
        foregroundColor: finalScheme.onSurface,
        centerTitle: true,
      ),
      cardTheme: CardTheme(
        color: finalScheme.surfaceContainer,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? finalScheme.onPrimary
                : null),
      ),
    );
  }

  static String colorThemeName(ColorTheme theme, bool isAr) {
    switch (theme) {
      case ColorTheme.emerald:
        return isAr ? 'أخضر زمردي' : 'Emerald green';
      case ColorTheme.calmBlue:
        return isAr ? 'أزرق هادئ' : 'Calm blue';
      case ColorTheme.violet:
        return isAr ? 'بنفسجي' : 'Violet';
      case ColorTheme.warmBrown:
        return isAr ? 'بني دافئ' : 'Warm brown';
      case ColorTheme.amoled:
        return isAr ? 'أسود AMOLED' : 'AMOLED black';
    }
  }
}
