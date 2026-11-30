// النسخ الاحتياطي — Backup service (Pure Dart validation + build).
// التصدير: JSON كامل لكل البيانات. الاستيراد: تحقق كامل من الصيغة
// قبل تطبيق أي شيء؛ ملف خاطئ يُرفض برسالة واضحة ولا يمس البيانات.

import 'dart:convert';

import '../models/dhikr.dart';
import '../models/session.dart';
import '../models/settings.dart';

class BackupService {
  static const int currentVersion = 1;

  /// بناء JSON النسخة الاحتياطية من كل البيانات.
  static String buildBackup({
    required AppSettings settings,
    required List<Dhikr> dhikrs,
    required DailyCounts daily,
    required List<SessionRecord> sessions,
    required Map<String, dynamic> current,
  }) {
    final data = {
      'app': 'tasbih_app',
      'version': currentVersion,
      'exportedAt': DateTime.now().toIso8601String(),
      'settings': settings.toJson(),
      'dhikrs': dhikrs.map((d) => d.toJson()).toList(),
      'daily': jsonDecode(daily.toJson()),
      'sessions': sessions.map((s) => s.toJson()).toList(),
      'current': current,
    };
    return jsonEncode(data);
  }

  /// التحقق من ملف نسخة احتياطية قبل تطبيقه.
  /// يرجع البيانات المفككة لو صالحة، أو رسالة خطأ عربية لو لا.
  static ({Map<String, dynamic>? data, String? error}) validateBackup(
      String raw) {
    if (raw.trim().isEmpty) {
      return (data: null, error: 'الملف فارغ');
    }
    dynamic decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      return (data: null, error: 'الملف ليس JSON صالحاً');
    }
    if (decoded is! Map<String, dynamic>) {
      return (data: null, error: 'صيغة الملف غير صحيحة (لازم يكون كائناً)');
    }
    if (decoded['app'] != 'tasbih_app') {
      return (data: null, error: 'هذا الملف ليس نسخة احتياطية من تطبيق السبحة');
    }
    if (decoded['settings'] is! Map ||
        decoded['dhikrs'] is! List ||
        decoded['daily'] is! Map) {
      return (
        data: null,
        error: 'الملف ناقص (الإعدادات أو الأذكار أو الإحصائيات غير موجودة)'
      );
    }
    // تحقق إضافي: كل ذكر لازم يكون نصاً صالحاً.
    for (final item in (decoded['dhikrs'] as List)) {
      if (item is! Map || '${item['textAr'] ?? ''}'.trim().isEmpty) {
        return (data: null, error: 'الملف فيه ذكر تالف (نص فارغ)');
      }
    }
    return (data: decoded, error: null);
  }

  /// تطبيق بيانات صالحة بعد التحقق: يرجع النماذج الجاهزة.
  static ({
    AppSettings settings,
    List<Dhikr> dhikrs,
    DailyCounts daily,
    List<SessionRecord> sessions,
    Map<String, dynamic> current,
  }) applyBackup(Map<String, dynamic> data) {
    final settings = AppSettings.fromJson(
        jsonEncode(data['settings'] as Map<String, dynamic>));
    final dhikrs = (data['dhikrs'] as List)
        .whereType<Map<String, dynamic>>()
        .map(Dhikr.fromJson)
        .toList();
    final daily = DailyCounts.fromJson(jsonEncode(data['daily']));
    final sessions = data['sessions'] is List
        ? (data['sessions'] as List)
            .whereType<Map<String, dynamic>>()
            .map(SessionRecord.fromJson)
            .toList()
        : <SessionRecord>[];
    final current = data['current'] is Map<String, dynamic>
        ? data['current'] as Map<String, dynamic>
        : <String, dynamic>{};
    return (
      settings: settings,
      dhikrs: dhikrs.isEmpty ? Dhikr.defaults() : dhikrs,
      daily: daily,
      sessions: sessions,
      current: current,
    );
  }
}
