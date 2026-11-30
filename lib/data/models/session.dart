// نماذج الجلسات والإحصائيات — Session & stats models (Pure Dart).

import 'dart:convert';

/// سجل جلسة واحدة مكتملة (أو جزء منها عند التبديل).
class SessionRecord {
  final String dhikrId;
  final String dhikrText;
  final int count;
  final DateTime startedAt;
  final DateTime endedAt;

  const SessionRecord({
    required this.dhikrId,
    required this.dhikrText,
    required this.count,
    required this.startedAt,
    required this.endedAt,
  });

  Map<String, dynamic> toJson() => {
        'dhikrId': dhikrId,
        'dhikrText': dhikrText,
        'count': count,
        'startedAt': startedAt.toIso8601String(),
        'endedAt': endedAt.toIso8601String(),
      };

  factory SessionRecord.fromJson(Map<String, dynamic> json) {
    DateTime parse(Object? v) =>
        DateTime.tryParse('$v') ?? DateTime.now();
    return SessionRecord(
      dhikrId: '${json['dhikrId'] ?? ''}',
      dhikrText: '${json['dhikrText'] ?? ''}',
      count: json['count'] is int ? json['count'] as int : 0,
      startedAt: parse(json['startedAt']),
      endedAt: parse(json['endedAt']),
    );
  }

  static List<SessionRecord> listFromJson(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(SessionRecord.fromJson)
          .toList();
    } catch (_) {
      return [];
    }
  }

  static String listToJson(List<SessionRecord> list) =>
      jsonEncode(list.map((s) => s.toJson()).toList());
}

/// خريطة الأيام: تاريخ YYYY-MM-DD -> عدد التسبيحات في ذلك اليوم.
class DailyCounts {
  final Map<String, int> counts;
  const DailyCounts(this.counts);

  static String dayKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static DailyCounts fromJson(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const DailyCounts({});
      final map = <String, int>{};
      decoded.forEach((k, v) {
        if (v is int && v > 0) map['$k'] = v;
      });
      return DailyCounts(map);
    } catch (_) {
      return const DailyCounts({});
    }
  }

  String toJson() => jsonEncode(counts);

  int totalOn(DateTime day) => counts[dayKey(day)] ?? 0;

  int totalLastDays(int days, {DateTime? now}) {
    final ref = now ?? DateTime.now();
    var sum = 0;
    for (var i = 0; i < days; i++) {
      sum += totalOn(ref.subtract(Duration(days: i)));
    }
    return sum;
  }

  int totalThisMonth({DateTime? now}) {
    final ref = now ?? DateTime.now();
    var sum = 0;
    counts.forEach((key, value) {
      if (key.startsWith('${ref.year}-${ref.month.toString().padLeft(2, '0')}')) {
        sum += value;
      }
    });
    return sum;
  }

  /// أيام متتالية فيها تسبيح، تنتهي اليوم أو أمس.
  int currentStreak({DateTime? now}) {
    final ref = now ?? DateTime.now();
    var day = DateTime(ref.year, ref.month, ref.day);
    // لو اليوم لسه صفر، نبدأ من أمس.
    if (totalOn(day) == 0) day = day.subtract(const Duration(days: 1));
    var streak = 0;
    while (totalOn(day) > 0) {
      streak++;
      day = day.subtract(const Duration(days: 1));
    }
    return streak;
  }

  /// آخر N يوم كقائمة (الأقدم أولاً) للرسم البياني والـ heatmap.
  List<MapEntry<DateTime, int>> lastDays(int days, {DateTime? now}) {
    final ref = now ?? DateTime.now();
    final today = DateTime(ref.year, ref.month, ref.day);
    return [
      for (var i = days - 1; i >= 0; i--)
        MapEntry(today.subtract(Duration(days: i)),
            totalOn(today.subtract(Duration(days: i)))),
    ];
  }
}
