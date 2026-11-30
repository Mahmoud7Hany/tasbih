// اختبارات التخزين والنسخ الاحتياطي — Storage & backup tests.
// بيانات تالفة تُستعاد للافتراضي، استيراد ملف خاطئ يُرفض،
// وحفظ واسترجاع فعلي عبر SharedPreferences (mock).

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tasbih_app/data/models/dhikr.dart';
import 'package:tasbih_app/data/models/session.dart';
import 'package:tasbih_app/data/models/settings.dart';
import 'package:tasbih_app/data/services/backup_service.dart';
import 'package:tasbih_app/data/services/storage_service.dart';

void main() {
  group('بيانات تالفة تُستعاد للافتراضي', () {
    test('إعدادات JSON تالفة ترجع للافتراضي', () {
      final s = AppSettings.fromJson('{not json');
      expect(s.dailyGoal, 1000);
      expect(s.defaultAutoInterval, 1.0);
      expect(s.showArabicDigits, isTrue);
    });

    test('إعدادات null ترجع للافتراضي', () {
      final s = AppSettings.fromJson(null);
      expect(s.themeMode, ThemeModeChoice.system);
    });

    test('حقل هدف ضخم في الإعدادات يُقيَّد للحد الأقصى', () {
      final s = AppSettings.fromJson('{"dailyGoal": 999999999}');
      expect(s.dailyGoal, 100000);
    });

    test('قائمة أذكار تالفة ترجع قائمة فارغة (والتخزين يبدّلها بالافتراضي)', () {
      expect(Dhikr.listFromJson('garbage'), isEmpty);
      expect(Dhikr.listFromJson('{"not": "a list"}'), isEmpty);
    });

    test('ذكر بحقول ناقصة يُقرأ بقيم افتراضية', () {
      final d = Dhikr.fromJson({'textAr': 'ذكر تجريبي'});
      expect(d.textAr, 'ذكر تجريبي');
      expect(d.target, 33);
    });

    test('إحصائيات أيام تالفة ترجع صفراً', () {
      final daily = DailyCounts.fromJson('not json');
      expect(daily.totalOn(DateTime.now()), 0);
    });

    test('سجل جلسات تالف يرجع فارغاً', () {
      expect(SessionRecord.listFromJson('[]'), isEmpty);
      expect(SessionRecord.listFromJson('broken'), isEmpty);
    });
  });

  group('التحقق من ملف النسخ الاحتياطي قبل التطبيق', () {
    test('ملف فارغ مرفوض', () {
      final r = BackupService.validateBackup('');
      expect(r.error, isNotNull);
    });

    test('ملف ليس JSON مرفوض', () {
      final r = BackupService.validateBackup('hello world');
      expect(r.error, isNotNull);
    });

    test('ملف من تطبيق آخر مرفوض', () {
      final r = BackupService.validateBackup('{"app": "other_app"}');
      expect(r.error, isNotNull);
    });

    test('ملف ناقص (بلا أذكار) مرفوض', () {
      final r = BackupService.validateBackup(
          '{"app": "tasbih_app", "settings": {}, "daily": {}}');
      expect(r.error, isNotNull);
    });

    test('ملف صالح يُقبل ويُطبَّق', () {
      final json = BackupService.buildBackup(
        settings: const AppSettings(),
        dhikrs: Dhikr.defaults(),
        daily: const DailyCounts({}),
        sessions: const [],
        current: {'count': 5, 'dhikrId': 'default_1'},
      );
      final checked = BackupService.validateBackup(json);
      expect(checked.error, isNull);
      final applied = BackupService.applyBackup(checked.data!);
      expect(applied.dhikrs.length, 9);
      expect(applied.current['count'], 5);
    });
  });

  group('حفظ واسترجاع فعلي (SharedPreferences mock)', () {
    test('حفظ الإعدادات واسترجاعها كاملة', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.init();
      await storage.saveSettings(
          const AppSettings().copyWith(dailyGoal: 5000));
      final loaded = storage.loadSettings();
      expect(loaded.dailyGoal, 5000);
    });

    test('مفتاح إعدادات تالف في التخزين يرجع للافتراضي دون كسر باقي البيانات',
        () async {
      SharedPreferences.setMockInitialValues({
        StorageService.keySettings: '{broken json',
        StorageService.keyDaily: '{"2026-11-30": 42}',
      });
      final storage = await StorageService.init();
      expect(storage.loadSettings().dailyGoal, 1000);
      expect(storage.loadDaily().totalOn(DateTime(2026, 11, 30)), 42);
    });

    test('حفظ الأذكار المخصصة واسترجاعها', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.init();
      final list = [
        ...Dhikr.defaults(),
        const Dhikr(
            id: 'custom_1', textAr: 'ذكر تجريبي', target: 7, order: 9),
      ];
      await storage.saveDhikrs(list);
      expect(storage.loadDhikrs().length, 10);
      expect(storage.loadDhikrs().last.textAr, 'ذكر تجريبي');
    });

    test('مسح كل البيانات يفرّغ كل المفاتيح', () async {
      SharedPreferences.setMockInitialValues({
        StorageService.keyDaily: '{"2026-11-30": 10}',
      });
      final storage = await StorageService.init();
      await storage.clearAll();
      expect(storage.loadDaily().counts, isEmpty);
    });
  });
}
