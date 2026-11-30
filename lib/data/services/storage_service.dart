// التخزين المحلي — Local storage (SharedPreferences).
// الحفظ فوري عند كل تغيير، والقراءة متسامحة: كل مفتاح تالف
// يُستعاد لقيمته الافتراضية بدون فقدان باقي البيانات.

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import '../../core/errors/error_handler.dart';
import '../models/dhikr.dart';
import '../models/session.dart';
import '../models/settings.dart';

class StorageService {
  static const String keySettings = 'tasbih_settings_v1';
  static const String keyDhikrs = 'tasbih_dhikrs_v1';
  static const String keyDaily = 'tasbih_daily_v1';
  static const String keySessions = 'tasbih_sessions_v1';
  static const String keyCurrent = 'tasbih_current_v1';
  static const String keyAutoRun = 'tasbih_autorun_v1';
  static const String keyErrors = 'tasbih_errors_v1';
  static const String keyNotified = 'tasbih_notified_v1';

  static const List<String> allKeys = [
    keySettings,
    keyDhikrs,
    keyDaily,
    keySessions,
    keyCurrent,
    keyAutoRun,
    keyErrors,
    keyNotified,
  ];

  final SharedPreferences _prefs;

  StorageService(this._prefs);

  static Future<StorageService> init() async {
    final prefs = await SharedPreferences.getInstance();
    return StorageService(prefs);
  }

  // ---- قراءة/كتابة خام آمنة ----
  String? readRaw(String key) {
    try {
      return _prefs.getString(key);
    } catch (e) {
      ErrorLog.record('read $key failed: $e');
      return null;
    }
  }

  Future<bool> writeRaw(String key, String value) async {
    try {
      return await _prefs.setString(key, value);
    } catch (e) {
      ErrorLog.record('write $key failed: $e');
      return false;
    }
  }

  Future<bool> removeKey(String key) async {
    try {
      return await _prefs.remove(key);
    } catch (_) {
      return false;
    }
  }

  /// تقدير حجم البيانات المحفوظة بالبايت (لتحذير الامتلاء).
  /// localStorage في الويب حده ~5MB؛ نحذّر عند تجاوز 70%.
  int estimateSizeBytes() {
    var total = 0;
    for (final key in allKeys) {
      final v = readRaw(key);
      if (v != null) total += key.length + v.length;
    }
    return total;
  }

  static const int storageWarnBytes = 3500000; // ~3.5MB من ~5MB

  bool get isNearlyFull => estimateSizeBytes() > storageWarnBytes;

  // ---- الإعدادات ----
  AppSettings loadSettings() => AppSettings.fromJson(readRaw(keySettings));

  Future<bool> saveSettings(AppSettings s) =>
      writeRaw(keySettings, s.toJsonString());

  // ---- الأذكار ----
  List<Dhikr> loadDhikrs() {
    final raw = readRaw(keyDhikrs);
    if (raw == null) return Dhikr.defaults();
    final list = Dhikr.listFromJson(raw);
    return list.isEmpty ? Dhikr.defaults() : list;
  }

  Future<bool> saveDhikrs(List<Dhikr> list) =>
      writeRaw(keyDhikrs, Dhikr.listToJson(list));

  // ---- إحصائيات الأيام ----
  DailyCounts loadDaily() => DailyCounts.fromJson(readRaw(keyDaily) ?? '');

  Future<bool> saveDaily(DailyCounts daily) =>
      writeRaw(keyDaily, daily.toJson());

  // ---- سجل الجلسات (نحتفظ بآخر 200 فقط حتى لا يتملى التخزين) ----
  List<SessionRecord> loadSessions() {
    final raw = readRaw(keySessions);
    if (raw == null) return [];
    return SessionRecord.listFromJson(raw);
  }

  Future<bool> saveSessions(List<SessionRecord> list) {
    final trimmed =
        list.length > 200 ? list.sublist(list.length - 200) : list;
    return writeRaw(keySessions, SessionRecord.listToJson(trimmed));
  }

  // ---- الحالة الحالية (تُحفظ فوراً عند كل تغيير) ----
  Map<String, dynamic>? loadCurrent() {
    final raw = readRaw(keyCurrent);
    if (raw == null) return null;
    try {
      final decoded = _decode(raw);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  Future<bool> saveCurrent(Map<String, dynamic> map) =>
      writeRaw(keyCurrent, _encode(map));

  // ---- حالة التشغيل التلقائي المحفوظة ----
  String? loadAutoRunRaw() => readRaw(keyAutoRun);

  Future<bool> saveAutoRunRaw(String raw) => writeRaw(keyAutoRun, raw);

  Future<bool> clearAutoRun() => removeKey(keyAutoRun);

  // ---- سجل الأخطاء ----
  List<String> loadErrors() {
    final raw = readRaw(keyErrors);
    if (raw == null) return [];
    try {
      final decoded = _decode(raw);
      if (decoded is List) return decoded.map((e) => '$e').toList();
    } catch (_) {}
    return [];
  }

  Future<bool> saveErrors(List<String> entries) =>
      writeRaw(keyErrors, _encode(entries));

  // ---- التذكيرات (آخر يوم تم التذكير فيه) ----
  String? loadNotifiedDay() => readRaw(keyNotified);
  Future<bool> saveNotifiedDay(String day) => writeRaw(keyNotified, day);

  // ---- مسح كل شيء ----
  Future<void> clearAll() async {
    for (final key in allKeys) {
      await removeKey(key);
    }
  }

  static dynamic _decode(String raw) => jsonDecode(raw);

  static String _encode(Object value) => jsonEncode(value);
}
