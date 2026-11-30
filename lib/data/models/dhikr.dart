// نموذج الذكر — Dhikr model.
// Pure Dart: JSON round-trip with safe defaults for corrupted data.

import 'dart:convert';

/// ذكر واحد في القائمة. الهدف 0 يعني عداد مفتوح بلا حد.
class Dhikr {
  final String id;
  final String textAr;
  final int target; // 0 = مفتوح (لا نهائي)
  final bool isDefault;
  final int order;

  const Dhikr({
    required this.id,
    required this.textAr,
    this.target = 33,
    this.isDefault = false,
    this.order = 0,
  });

  Dhikr copyWith({
    String? id,
    String? textAr,
    int? target,
    bool? isDefault,
    int? order,
  }) {
    return Dhikr(
      id: id ?? this.id,
      textAr: textAr ?? this.textAr,
      target: target ?? this.target,
      isDefault: isDefault ?? this.isDefault,
      order: order ?? this.order,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'textAr': textAr,
        'target': target,
        'isDefault': isDefault,
        'order': order,
      };

  /// قراءة متسامحة: أي حقل تالف يُستبدل بقيمة افتراضية بدل كسر القائمة.
  factory Dhikr.fromJson(Map<String, dynamic> json) {
    final rawTarget = json['target'];
    final target = rawTarget is int
        ? rawTarget.clamp(0, 1000000)
        : int.tryParse('${rawTarget ?? 33}') ?? 33;
    return Dhikr(
      id: '${json['id'] ?? DateTime.now().microsecondsSinceEpoch}',
      textAr: '${json['textAr'] ?? 'سبحان الله'}',
      target: target,
      isDefault: json['isDefault'] == true,
      order: json['order'] is int ? json['order'] as int : 0,
    );
  }

  static List<Dhikr> listFromJson(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(Dhikr.fromJson)
          .toList()
        ..sort((a, b) => a.order.compareTo(b.order));
    } catch (_) {
      return [];
    }
  }

  static String listToJson(List<Dhikr> list) =>
      jsonEncode(list.map((d) => d.toJson()).toList());

  /// الأذكار الافتراضية التسعة.
  static List<Dhikr> defaults() {
    const items = [
      ('سبحان الله', 33),
      ('الحمد لله', 33),
      ('الله أكبر', 33),
      ('لا إله إلا الله', 100),
      ('أستغفر الله', 100),
      ('لا حول ولا قوة إلا بالله', 100),
      ('اللهم صل على محمد', 100),
      ('سبحان الله وبحمده', 100),
      ('سبحان الله العظيم', 100),
    ];
    return [
      for (var i = 0; i < items.length; i++)
        Dhikr(
          id: 'default_${i + 1}',
          textAr: items[i].$1,
          target: items[i].$2,
          isDefault: true,
          order: i,
        ),
    ];
  }
}

/// عنصر في جلسة متسلسلة: ذكر + عدد أو مدة بالدقائق.
class SessionItem {
  final String dhikrId;
  final int count; // عدد الضغطات المطلوبة (0 = يعتمد على الوقت)
  final int minutes; // مدة بالدقائق (0 = يعتمد على العدد)

  const SessionItem({required this.dhikrId, this.count = 33, this.minutes = 0});

  Map<String, dynamic> toJson() =>
      {'dhikrId': dhikrId, 'count': count, 'minutes': minutes};

  factory SessionItem.fromJson(Map<String, dynamic> json) => SessionItem(
        dhikrId: '${json['dhikrId'] ?? ''}',
        count: json['count'] is int ? json['count'] as int : 33,
        minutes: json['minutes'] is int ? json['minutes'] as int : 0,
      );
}
