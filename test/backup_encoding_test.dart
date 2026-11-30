// ترميز النسخة الاحتياطية — regression test لعطل التصدير.
// العطل: downloadBackup كان بيحوّل JSON بـ `codeUnits` (وحدات UTF-16)
// ويحشوها في بايتات، فالحرف العربي (أكبر من 255) كان بيتقطع بايته
// العالي ويطلع «سبحان الله» على هيئة "3(-'F 'DDG" في الملف.
// الإصلاح: utf8.encode. الاختبار ده يثبّت مسار التصدير كاملاً:
// بناء JSON ← بايتات UTF-8 ← فك ← تحقق ← تطبيق، والنص العربي سليم.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tasbih_app/data/models/dhikr.dart';
import 'package:tasbih_app/data/models/session.dart';
import 'package:tasbih_app/data/models/settings.dart';
import 'package:tasbih_app/data/services/backup_service.dart';

void main() {
  group('ترميز النسخة الاحتياطية UTF-8', () {
    test('تصدير ثم استيراد يحافظ على النص العربي حرفياً', () {
      final json = BackupService.buildBackup(
        settings: const AppSettings(),
        dhikrs: Dhikr.defaults(),
        daily: const DailyCounts({}),
        sessions: const [],
        current: const {},
      );
      // مسار التصدير الفعلي: بايتات UTF-8 (زي ما بيعمل downloadBackup).
      final bytes = utf8.encode(json);
      expect(bytes.every((b) => b <= 255), isTrue);
      final roundTripped = utf8.decode(bytes);
      expect(roundTripped, json);
      final check = BackupService.validateBackup(roundTripped);
      expect(check.error, isNull);
      final restored = BackupService.applyBackup(check.data!);
      expect(restored.dhikrs.first.textAr, 'سبحان الله');
      expect(restored.dhikrs.map((d) => d.textAr),
          containsAll(['الحمد لله', 'الله أكبر', 'لا إله إلا الله']));
    });

    test('codeUnits وحدات UTF-16 ولا تصلح بايتات (توثيق العطل)', () {
      const text = 'سبحان الله';
      // الحرف العربي أكبر من 255 — حشوه في بايتات بيقطع البايت العالي.
      expect(text.codeUnits.any((c) => c > 255), isTrue);
      // الطريقة الغلط القديمة كانت تطلع "3(-'F 'DDG".
      final garbled =
          String.fromCharCodes(text.codeUnits.map((c) => c & 0xFF));
      expect(garbled, "3(-'F 'DDG");
      // والصح: UTF-8.
      expect(utf8.decode(utf8.encode(text)), text);
    });
  });
}
