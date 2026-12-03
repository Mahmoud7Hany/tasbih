// معالج مهمة الخلفية — Background task handler (أندرويد فقط).
// يعمل في عزلة Dart منفصلة داخل الخدمة الأمامية، ويملك العد التلقائي
// لما يكون التطبيق في الخلفية أو مقفولاً، بنفس منطق المتحكم تماماً:
// TimerEngine + تعويض ساعة الحائط + applyAutoTicks + نفس مفاتيح
// SharedPreferences (tasbih_current_v1 وغيرها) — فلا يضيع العدد
// لو قُتلت الخدمة، ويعود التطبيق فيلاقي كل شيء محفوظاً.
//
// كيف يقرر من يملك العد:
// - التطبيق في المقدمة (نبضة حية): الواجهة هي المالك؛ أفعال الإشعار
//   تُحوَّل لها عبر sendDataToMain، والمهمة تكتفي بتحديث نص الإشعار.
// - التطبيق في الخلفية أو مقفول: المهمة تتولى (takeover) من الحالة
//   المحفوظة، وتطبّق التكات والضغطات محلياً وتُحفظ فوراً.
// - رجوع التطبيق للمقدمة: المهمة تسلّم (release) — توقف محركها
//   وترسل حالتها النهائية، والواجهة تعيد التحميل من التخزين.

import 'dart:async';

import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/logic/auto_timer.dart';
import '../../core/logic/auto_tick_applier.dart';
import '../../core/logic/counter_logic.dart';
import '../../core/logic/session_logic.dart';
import '../../core/logic/timer_engine.dart';
import '../../core/utils/arabic_numbers.dart';
import '../models/dhikr.dart';
import '../models/session.dart';
import '../models/settings.dart';
import 'android_counter_service.dart';
import 'storage_service.dart';

/// نقطة دخول المهمة — يجب أن تكون دالة عليا (top-level).
@pragma('vm:entry-point')
void startAndroidCounterTask() {
  FlutterForegroundTask.setTaskHandler(TasbihTaskHandler());
}

class TasbihTaskHandler extends TaskHandler {
  StorageService? _storage;
  AppSettings _settings = const AppSettings();
  List<Dhikr> _dhikrs = Dhikr.defaults();
  String _currentDhikrId = 'default_1';
  final CounterLogic _counter = CounterLogic();
  SessionLogic? _session;
  bool _sessionActive = false;
  DateTime? _sessionStartedAt;
  DailyCounts _daily = const DailyCounts({});
  List<SessionRecord> _sessions = [];
  TimerEngine? _engine;

  /// هل الوضع الحالي تلقائي (حتى لو متوقف مؤقتاً)؟ يُحفظ مع الحالة
  /// حتى يستأنف التطبيق المحرك عند الرجوع.
  bool _modeAuto = false;

  /// التطبيق في المقدمة (رسالة صريحة من الواجهة).
  bool _appInForeground = true;

  /// آخر نبضة من الواجهة (حية = الواجهة موجودة حتى لو في الخلفية).
  int _lastHeartbeatMs = 0;

  bool get _appAlive =>
      DateTime.now().millisecondsSinceEpoch - _lastHeartbeatMs < 5000;

  Dhikr get _currentDhikr =>
      _dhikrs.firstWhere((d) => d.id == _currentDhikrId,
          orElse: () => _dhikrs.first);

  String get _countText => formatCount(_counter.count,
      useArabicDigits: _settings.showArabicDigits);

  // ---------- دورة الحياة ----------

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    _lastHeartbeatMs = DateTime.now().millisecondsSinceEpoch;
    try {
      await _loadState();
    } catch (_) {}
    // بدء من النظام (إقلاع الجهاز): التطبيق غير مفتوح أصلاً،
    // فلو كان التلقائي شغالاً قبل القفل، كمّله فوراً.
    if (starter == TaskStarter.system) {
      _appInForeground = false;
      await _takeOver();
    }
    _sendStateToMain();
  }

  @override
  void onRepeatEvent(DateTime timestamp) {
    final now = DateTime.now();
    // التطبيق كان في المقدمة وانقطعت نبضته (اتقفل فجأة):
    // تولَّ العد بنفسك بدل ما يضيع.
    if (_appInForeground &&
        now.millisecondsSinceEpoch - _lastHeartbeatMs > 5000) {
      _appInForeground = false;
      unawaited(_takeOver());
    }
    final engine = _engine;
    if (engine != null && engine.isRunning) {
      final ticks = engine.dueTicks(now);
      if (ticks > 0) unawaited(_applyTicks(ticks, now));
    }
  }

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {
    // الحفظ عند التدمير: لو المحرك شغال، احتفظ بحالته (لا تمسحها)
    // حتى يستأنف التطبيق العد عند فتحه من حيث توقف.
    try {
      await _saveCurrent();
      await _saveDaily();
      if (_engine != null && _engine!.isRunning) {
        await _saveAutoRun();
      }
    } catch (_) {}
  }

  // ---------- رسائل من الواجهة ----------

  @override
  void onReceiveData(Object data) {
    if (data is! Map) return;
    final map = Map<String, dynamic>.from(data);
    switch ('${map['type'] ?? ''}') {
      case 'state':
        _applyStateMessage(map);
        break;
      case 'foreground':
        _appInForeground = true;
        _lastHeartbeatMs = DateTime.now().millisecondsSinceEpoch;
        unawaited(_release());
        break;
      case 'background':
        _appInForeground = false;
        unawaited(_takeOver());
        break;
      case 'heartbeat':
        _lastHeartbeatMs = DateTime.now().millisecondsSinceEpoch;
        break;
    }
  }

  /// حالة جديدة من الواجهة (هي المالك وهي في المقدمة): اعتمدها.
  void _applyStateMessage(Map<String, dynamic> map) {
    try {
      final count = map['count'];
      if (count is int) _counter.setCount(count);
      final dhikrId = '${map['dhikrId'] ?? ''}';
      if (dhikrId.isNotEmpty) _currentDhikrId = dhikrId;
      final target = map['target'];
      if (target is int) _counter.setTarget(target);
      if (map['autoRunning'] == true || map['autoPaused'] == true) {
        _modeAuto = true;
      } else if (map['autoRunning'] == false &&
          map['autoPaused'] == false) {
        _modeAuto = false;
      }
      final intervalMs = map['intervalMs'];
      if (intervalMs is int && intervalMs >= 300 && intervalMs <= 10000) {
        _settings = _settings.copyWith(
            defaultAutoInterval: intervalMs / 1000);
      }
    } catch (_) {}
  }

  // ---------- أفعال الإشعار ----------

  @override
  void onNotificationButtonPressed(String id) {
    // الواجهة حية: حوّل الفعل لها (هي المالك). مقفولة: طبّقه هنا.
    if (_appAlive) {
      FlutterForegroundTask.sendDataToMain({'action': id});
      return;
    }
    if (id == 'tap') {
      unawaited(_applyLocalTap());
    } else if (id == 'autoToggle') {
      unawaited(_applyLocalAutoToggle());
    }
  }

  @override
  void onNotificationPressed() {
    // الضغط على جسم الإشعار يفتح التطبيق (سلوك النظام الافتراضي).
  }

  // ---------- تولّي/تسليم التلقائي ----------

  /// التطبيق راح للخلفية (أو اتقفل): تولَّ العد من الحالة المحفوظة.
  Future<void> _takeOver() async {
    if (_engine != null && _engine!.isRunning) return;
    try {
      await _loadState();
    } catch (_) {
      return;
    }
    final storage = _storage;
    if (storage == null) return;
    final autoRun =
        AutoRunState.fromJsonString(storage.loadAutoRunRaw());
    final current = storage.loadCurrent();
    final modeAuto = current?['mode'] == 'auto';
    if (autoRun == null || !modeAuto) return;
    final now = DateTime.now();
    final missed = computeMissedTicks(
      lastTickAt: autoRun.lastTickAt,
      now: now,
      intervalMs: autoRun.intervalMs,
    );
    if (missed > 0) {
      final outcome = await _applyTicks(missed, now);
      if (outcome.singleCompleted || outcome.sessionFinished) return;
    }
    _engine = TimerEngine(
        interval: Duration(milliseconds: autoRun.intervalMs));
    _engine!.start(now);
    await _saveAutoRun();
  }

  /// التطبيق رجع للمقدمة: طبّق المستحق حتى اللحظة، احفظ حالة
  /// التشغيل (والمحرك ما زال شغالاً حتى لا تُمسح)، ثم أوقف المحرك
  /// وأرسل الحالة النهائية للواجهة — فتستأنف هي المحرك من autoRun.
  Future<void> _release() async {
    final engine = _engine;
    if (engine != null) {
      final ticks = engine.dueTicks(DateTime.now());
      if (ticks > 0) await _applyTicks(ticks, DateTime.now());
      await _saveAutoRun(); // قبل الإيقاف: تُحفظ الحالة للاستئناف.
      engine.stop();
      _engine = null;
    }
    await _saveCurrent();
    _sendStateToMain();
  }

  // ---------- تطبيق العد ----------

  Future<AutoTickOutcome> _applyTicks(int ticks, DateTime now) async {
    final outcome = applyAutoTicks(
      counter: _counter,
      session: _sessionActive ? _session : null,
      ticks: ticks,
      now: now,
      currentDhikrId: _currentDhikrId,
      onRecordSession: (count, dhikrId) {
        _recordSession(count, dhikrId, _sessionStartedAt ?? now, now);
      },
    );
    _addDaily(outcome.applied, now);
    if (outcome.sessionAdvanced && outcome.nextDhikrId != null) {
      _currentDhikrId = outcome.nextDhikrId!;
      _counter.setTarget(outcome.nextItemCount > 0
          ? outcome.nextItemCount
          : _currentDhikr.target);
      _sessionStartedAt = now;
    }
    if (outcome.sessionFinished) {
      _sessionActive = false;
      _session = null;
      _modeAuto = false;
      _engine?.stop();
      _engine = null;
    }
    if (outcome.singleCompleted) {
      _modeAuto = false;
      _engine?.stop();
      _engine = null;
    }
    if (outcome.singleCompleted || outcome.sessionFinished) {
      await _saveAutoRun(); // تمسح الحالة: العد توقف بالاكتمال.
    }
    await _saveCurrent();
    await _saveDaily();
    await _updateNotification();
    _sendStateToMain();
    if (outcome.singleCompleted || outcome.sessionFinished) {
      FlutterForegroundTask.sendDataToMain(
          {'type': 'completed', 'dhikrId': _currentDhikrId});
    }
    return outcome;
  }

  /// ضغطة +1 محلية (التطبيق مقفول): طبّقها واحفظها فوراً.
  Future<void> _applyLocalTap() async {
    try {
      await _loadStateLight();
    } catch (_) {}
    final counted =
        _counter.tap(nowMs: DateTime.now().millisecondsSinceEpoch);
    if (!counted) return;
    _addDaily(1, DateTime.now());
    await _saveCurrent();
    await _saveDaily();
    await _updateNotification();
    _sendStateToMain();
  }

  /// تشغيل/إيقاف التلقائي محلياً (التطبيق مقفول).
  Future<void> _applyLocalAutoToggle() async {
    final engine = _engine;
    if (engine != null && engine.isRunning) {
      engine.pause(DateTime.now());
      await _saveAutoRun(); // بعد الإيقاف المؤقت تُمسح (كالمتحكم).
      await _updateNotification();
      _sendStateToMain();
      return;
    }
    if (engine != null && engine.state == AutoTimerState.paused) {
      engine.resume(DateTime.now());
      await _saveAutoRun();
      await _updateNotification();
      _sendStateToMain();
      return;
    }
    // لم يكن شغالاً: ابدأ من جديد بالفاصل المحفوظ.
    await _loadState();
    _modeAuto = true;
    final intervalMs = (_settings.defaultAutoInterval * 1000).round();
    _engine = TimerEngine(interval: Duration(milliseconds: intervalMs));
    _engine!.start(DateTime.now());
    await _saveAutoRun();
    await _saveCurrent();
    await _updateNotification();
    _sendStateToMain();
  }

  // ---------- تحميل/حفظ (نفس مفاتيح التطبيق) ----------

  Future<void> _loadState() async {
    final prefs = await SharedPreferences.getInstance();
    final storage = StorageService(prefs);
    _storage = storage;
    _settings = storage.loadSettings();
    _dhikrs = storage.loadDhikrs();
    _daily = storage.loadDaily();
    _sessions = storage.loadSessions();
    final current = storage.loadCurrent();
    if (current != null) {
      _modeAuto = current['mode'] == 'auto';
      final id = '${current['dhikrId'] ?? ''}';
      if (id.isNotEmpty && _dhikrs.any((d) => d.id == id)) {
        _currentDhikrId = id;
      }
      final savedCount = current['count'];
      if (savedCount is int) _counter.setCount(savedCount);
      _sessionActive = current['sessionActive'] == true;
      if (_sessionActive && current['sessionItems'] is List) {
        final items = (current['sessionItems'] as List)
            .whereType<Map<String, dynamic>>()
            .map(SessionItem.fromJson)
            .toList();
        final idx =
            current['sessionIndex'] is int ? current['sessionIndex'] as int : 0;
        if (items.isNotEmpty) {
          _session = SessionLogic(items);
          for (var i = 0; i < idx && i < items.length; i++) {
            _session!.skip(DateTime.now());
          }
          if (savedCount is int) {
            for (var i = 0; i < savedCount; i++) {
              _session!.recordTap(DateTime.now());
            }
          }
        } else {
          _sessionActive = false;
        }
      }
    }
    _counter.setTarget(_currentDhikr.target);
    _sessionStartedAt ??= DateTime.now();
  }

  /// قراءة خفيفة قبل ضغطة محلية: العدد والذكر فقط (لا تمس المحرك).
  Future<void> _loadStateLight() async {
    final storage = _storage;
    if (storage == null) {
      await _loadState();
      return;
    }
    final current = storage.loadCurrent();
    if (current == null) return;
    final id = '${current['dhikrId'] ?? ''}';
    if (id.isNotEmpty && _dhikrs.any((d) => d.id == id)) {
      _currentDhikrId = id;
    }
    final savedCount = current['count'];
    if (savedCount is int) _counter.setCount(savedCount);
    _counter.setTarget(_currentDhikr.target);
  }

  Future<void> _saveCurrent() async {
    final storage = _storage;
    if (storage == null) return;
    await storage.saveCurrent({
      'count': _counter.count,
      'dhikrId': _currentDhikrId,
      'mode': _modeAuto ? 'auto' : 'manual',
      'intervalSeconds': _settings.defaultAutoInterval,
      'sessionActive': _sessionActive,
      'sessionIndex': _session?.index ?? 0,
      'sessionItems': _sessionActive
          ? (_session?.items.map((e) => e.toJson()).toList() ?? [])
          : [],
      'savedAt': DateTime.now().toIso8601String(),
    });
  }

  Future<void> _saveAutoRun() async {
    final storage = _storage;
    if (storage == null) return;
    final engine = _engine;
    if (engine == null || !engine.isRunning) {
      await storage.clearAutoRun();
      return;
    }
    final state = AutoRunState(
      startedAt: DateTime.now(),
      lastTickAt: DateTime.now(),
      intervalMs: engine.interval.inMilliseconds,
      countAtStart: _counter.count,
      dhikrId: _currentDhikrId,
      target: _counter.target,
      sessionMode: _sessionActive,
      sessionItems: _session?.items ?? const [],
      sessionIndex: _session?.index ?? 0,
    );
    await storage.saveAutoRunRaw(state.toJsonString());
  }

  Future<void> _saveDaily() async {
    final storage = _storage;
    if (storage == null) return;
    await storage.saveDaily(_daily);
  }

  void _addDaily(int n, DateTime now) {
    if (n == 0) return;
    final key = DailyCounts.dayKey(now);
    final updated = Map<String, int>.from(_daily.counts);
    updated[key] = ((updated[key] ?? 0) + n).clamp(0, 100000000);
    if (updated[key] == 0) updated.remove(key);
    _daily = DailyCounts(updated);
  }

  void _recordSession(
      int count, String dhikrId, DateTime started, DateTime ended) {
    if (count <= 0) return;
    final text = _dhikrs
        .firstWhere((d) => d.id == dhikrId, orElse: () => _currentDhikr)
        .textAr;
    _sessions = [
      ..._sessions,
      SessionRecord(
        dhikrId: dhikrId,
        dhikrText: text,
        count: count,
        startedAt: started,
        endedAt: ended,
      ),
    ];
    unawaited(_storage?.saveSessions(_sessions));
  }

  Future<void> _updateNotification() async {
    try {
      await FlutterForegroundTask.updateService(
        notificationTitle: _currentDhikr.textAr,
        notificationText: 'العدد: $_countText',
        notificationButtons: androidNotificationButtons(
          autoRunning: _engine?.isRunning ?? false,
          autoPaused: _engine?.state == AutoTimerState.paused,
        ),
      );
    } catch (_) {}
  }

  void _sendStateToMain() {
    FlutterForegroundTask.sendDataToMain({
      'type': 'state',
      'count': _counter.count,
      'dhikrId': _currentDhikrId,
      'dhikrText': _currentDhikr.textAr,
      'target': _counter.target,
      'autoRunning': _engine?.isRunning ?? false,
      'autoPaused': _engine?.state == AutoTimerState.paused,
      'updatedAtMs': DateTime.now().millisecondsSinceEpoch,
    });
  }
}
