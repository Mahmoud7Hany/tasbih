// محرك المؤقت التلقائي — TimerEngine (Pure Dart, منفصل عن الواجهة).
//
// كيف يعمل العد التلقائي في نسخة الويب (PWA) بصدق:
// - المتصفح يجمّد مؤقتات JavaScript لما التبويب يروح للخلفية أو يتقفل،
//   فلا يوجد عدّ لحظي والمتصفح مقفول.
// - بدلاً من ذلك نحفظ لحظة البداية {startedAt + interval + countAtStart}
//   وعند كل تكة نحسب من ساعة الحائط الحقيقية (DateTime.now) كم ضغطة
//   كان المفروض تحصل منذ آخر تكة: (now - lastTickAt) / interval.
//   ولو التبويب اتجمّد ورجع، نفس الحساب يكمّل الفرق (back-fill).
// - المحرك خالص ولا يعرف شيئاً عن الواجهة؛ الواجهة تستدعي tick(now)
//   دورياً وعند الرجوع للمقدمة.
//
// TimerEngine: pure wall-clock based auto-count engine.
// Each tick is computed from DateTime.now() minus last tick time,
// never by counting Timer firings, so a frozen tab cannot drift it.

import 'dart:convert';
import 'auto_timer.dart';
import '../../data/models/dhikr.dart';

/// حالة تشغيل تلقائي محفوظة: تُكتب فوراً عند التشغيل، وتُقرأ عند الفتح
/// لاستئناف العد وحساب الوقت الفائت.
class AutoRunState {
  final DateTime startedAt;
  final DateTime lastTickAt;
  final int intervalMs;
  final int countAtStart;
  final String dhikrId;
  final int target;
  final bool sessionMode;
  final List<SessionItem> sessionItems;
  final int sessionIndex;

  const AutoRunState({
    required this.startedAt,
    required this.lastTickAt,
    required this.intervalMs,
    required this.countAtStart,
    required this.dhikrId,
    required this.target,
    this.sessionMode = false,
    this.sessionItems = const [],
    this.sessionIndex = 0,
  });

  Map<String, dynamic> toJson() => {
        'startedAt': startedAt.toIso8601String(),
        'lastTickAt': lastTickAt.toIso8601String(),
        'intervalMs': intervalMs,
        'countAtStart': countAtStart,
        'dhikrId': dhikrId,
        'target': target,
        'sessionMode': sessionMode,
        'sessionItems': sessionItems.map((e) => e.toJson()).toList(),
        'sessionIndex': sessionIndex,
      };

  /// قراءة متسامحة: أي حقل تالف يرجع null (يعني: لا توجد حالة صالحة).
  static AutoRunState? fromJsonString(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final json = jsonDecode(raw);
      if (json is! Map<String, dynamic>) return null;
      final started = DateTime.tryParse('${json['startedAt'] ?? ''}');
      final last = DateTime.tryParse('${json['lastTickAt'] ?? ''}');
      final interval = json['intervalMs'];
      if (started == null || last == null) return null;
      if (interval is! int || interval < 300 || interval > 10000) {
        return null;
      }
      final items = <SessionItem>[];
      if (json['sessionItems'] is List) {
        for (final e in (json['sessionItems'] as List)) {
          if (e is Map<String, dynamic>) items.add(SessionItem.fromJson(e));
        }
      }
      return AutoRunState(
        startedAt: started,
        lastTickAt: last,
        intervalMs: interval,
        countAtStart: json['countAtStart'] is int
            ? json['countAtStart'] as int
            : 0,
        dhikrId: '${json['dhikrId'] ?? ''}',
        target: json['target'] is int ? json['target'] as int : 0,
        sessionMode: json['sessionMode'] == true,
        sessionItems: items,
        sessionIndex: json['sessionIndex'] is int
            ? json['sessionIndex'] as int
            : 0,
      );
    } catch (_) {
      return null;
    }
  }

  String toJsonString() => jsonEncode(toJson());
}

/// عدد الضغطات الفائتة من ساعة الحائط: (now - lastTickAt) / interval.
/// يُستخدم في كل تكة دورية وعند الرجوع من الخلفية (back-fill).
/// Missed ticks from wall clock, capped so a very long absence
/// cannot explode the counter.
int computeMissedTicks({
  required DateTime lastTickAt,
  required DateTime now,
  required int intervalMs,
  int maxTicks = 10000,
}) {
  final elapsedMs = now.difference(lastTickAt).inMilliseconds;
  if (elapsedMs < intervalMs || intervalMs <= 0) return 0;
  final ticks = elapsedMs ~/ intervalMs;
  return ticks.clamp(0, maxTicks);
}

/// محرك العد التلقائي: يغلّف AutoTimer ويحسب كل تكة من ساعة الحائط.
class TimerEngine {
  final AutoTimer _timer;
  DateTime _lastTickAt;

  TimerEngine({required Duration interval})
      : _timer = AutoTimer(interval: interval),
        _lastTickAt = DateTime.now();

  AutoTimerState get state => _timer.state;
  bool get isRunning => _timer.isRunning;
  Duration get interval => _timer.interval;

  bool start(DateTime now) {
    final ok = _timer.start(now);
    if (ok) _lastTickAt = now;
    return ok;
  }

  bool pause(DateTime now) => _timer.pause(now);
  bool resume(DateTime now) {
    final ok = _timer.resume(now);
    if (ok) _lastTickAt = now;
    return ok;
  }

  void stop() => _timer.stop();

  /// كم ضغطة مستحقة الآن (من ساعة الحائط)؟ ويحدّث آخر تكة.
  /// Due ticks right now from wall clock; advances last-tick time.
  int dueTicks(DateTime now) {
    if (!_timer.isRunning) return 0;
    final ticks = computeMissedTicks(
      lastTickAt: _lastTickAt,
      now: now,
      intervalMs: _timer.interval.inMilliseconds,
    );
    if (ticks > 0) {
      _lastTickAt =
          _lastTickAt.add(Duration(milliseconds: ticks * _timer.interval.inMilliseconds));
    }
    return ticks;
  }

  /// تعويض الغياب: نفس حساب dueTicks لكن يُستدعى صراحة عند الرجوع.
  int catchUp(DateTime now) => dueTicks(now);
}
