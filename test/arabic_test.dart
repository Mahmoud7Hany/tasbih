// اختبارات العربية وRTL — Arabic-only & RTL tests.
// التطبيق عربي فقط: كل النصوص عربية، والأرقام الافتراضية عربية،
// والتواريخ بصيغة عربية. لا توجد إنجليزية في الواجهة.

import 'package:flutter_test/flutter_test.dart';
import 'package:tasbih_app/core/utils/arabic_numbers.dart';
import 'package:tasbih_app/core/utils/validators.dart';
import 'package:tasbih_app/data/models/settings.dart';
import 'package:tasbih_app/l10n/strings.dart';

bool hasLatin(String s) => RegExp(r'[A-Za-z]').hasMatch(s);

void main() {
  group('الأرقام العربية', () {
    test('تحويل الأرقام الغربية إلى عربية', () {
      expect(toArabicDigits('33'), '٣٣');
      expect(toArabicDigits('100'), '١٠٠');
      expect(toArabicDigits('2026'), '٢٠٢٦');
    });

    test('تحويل الأرقام العربية إلى غربية (للإدخال)', () {
      expect(fromArabicDigits('٣٣'), '33');
      expect(fromArabicDigits('١٠٠'), '100');
    });

    test('العداد الافتراضي يعرض أرقاماً عربية', () {
      expect(formatCount(33, useArabicDigits: true), '٣٣');
    });

    test('تنسيق التاريخ عربي', () {
      expect(formatDateAr(DateTime(2026, 11, 30)), '٣٠/١١/٢٠٢٦');
    });

    test('تنسيق الوقت عربي', () {
      expect(formatTimeAr(DateTime(2026, 11, 30, 6, 5)), '٠٦:٠٥');
    });

    test('التحقق يقبل الأرقام العربية في الإدخال', () {
      final r = parsePositiveInt('٣٣', min: 1, max: 1000);
      expect(r.isOk, isTrue);
      expect(r.value, 33);
    });
  });

  group('ثبات العربية وRTL', () {
    test('كل نصوص الواجهة عربية بلا أي حرف لاتيني', () {
      const s = AppStrings();
      final texts = [
        s.appName,
        s.home,
        s.stats,
        s.settings,
        s.manual,
        s.auto,
        s.start,
        s.pause,
        s.resume,
        s.reset,
        s.undo,
        s.target,
        s.completed,
        s.today,
        s.week,
        s.month,
        s.dailyGoal,
        s.streak,
        s.installApp,
        s.shareAchievement,
        s.exportBackup,
        s.importBackup,
        s.clearData,
        s.about,
        s.backgroundLimitsBody,
        s.privacyNote,
        s.offlineNote,
      ];
      for (final text in texts) {
        expect(hasLatin(text), isFalse, reason: 'نص فيه لاتيني: $text');
      }
    });

    test('الإعدادات الافتراضية تعرض أرقاماً عربية', () {
      const settings = AppSettings();
      expect(settings.showArabicDigits, isTrue);
    });

    test('الإعدادات المحفوظة لا تحتوي أي حقل لغة', () {
      const settings = AppSettings();
      expect(settings.toJson().containsKey('language'), isFalse);
    });
  });

  group('الأعداد العشرية (الفواصل)', () {
    test('0.5 تظهر ٠.٥ بالعربية و0.5 بالإنجليزية', () {
      expect(formatDecimal(0.5, useArabicDigits: true), '٠.٥');
      expect(formatDecimal(0.5, useArabicDigits: false), '0.5');
    });

    test('عدد صحيح لا يظهر كسوراً: 2.0 -> ٢', () {
      expect(formatDecimal(2.0, useArabicDigits: true), '٢');
      expect(formatDecimal(1.0, useArabicDigits: false), '1');
    });
  });
}
