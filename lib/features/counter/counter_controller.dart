// المتحكم الرئيسي — Counter controller (ChangeNotifier).
// يربط المنطق الخالص (CounterLogic / TimerEngine / SessionLogic)
// بالتخزين والخدمات. الحفظ فوري عند كل تغيير، والاسترجاع كامل
// عند الفتح، بما فيه تعويض الوقت الفائت (back-fill) للتلقائي.

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/errors/error_handler.dart';
import '../../core/logic/auto_timer.dart';
import '../../core/logic/counter_logic.dart';
import '../../core/logic/session_logic.dart';
import '../../core/logic/timer_engine.dart';
import '../../core/utils/validators.dart';
import '../../data/models/dhikr.dart';
import '../../data/models/session.dart';
import '../../data/models/settings.dart';
import '../../data/services/backup_service.dart';
import '../../data/services/notification_service.dart';
import '../../data/services/share_service.dart';
import '../../data/services/sound_service.dart';
import '../../data/services/storage_service.dart';
import '../../data/services/vibration_service.dart';
import '../../data/services/wake_lock_service.dart';

enum CountMode { manual, auto }

class CounterController extends ChangeNotifier {
  final StorageService storage;
  final SoundService sound;
  final VibrationService vibration;
  final WakeLockService wakeLock;
  final NotificationService notifications;
  final ShareService share;

  CounterController({
    required this.storage,
    required this.sound,
    required this.vibration,
    required this.wakeLock,
    required this.notifications,
    required this.share,
  });

  // ---------- الحالة ----------
  AppSettings settings = const AppSettings();
  List<Dhikr> dhikrs = Dhikr.defaults();
  String currentDhikrId = 'default_1';
  final CounterLogic counter = CounterLogic();
  CountMode mode = CountMode.manual;
  TimerEngine? _engine;
  Timer? _autoTimer;
  SessionLogic? sessionLogic;
  bool sessionActive = false;
  DateTime? _sessionStartedAt;
  DailyCounts daily = const DailyCounts({});
  List<SessionRecord> sessions = [];
  bool loaded = false;

  /// جلسة غير مكتملة من الفتحة السابقة: نعرض حوار «تكمل من حيث وقفت؟»
  bool pendingResume = false;
  String resumeSummary = '';

  /// عدد التسبيحات التي تم تعويضها أثناء الغياب (لرسالة واضحة).
  int caughtUpCount = 0;

  /// هل نطلب إذن الإشعارات الآن؟ (أول إتمام هدف، بشرح ودود).
  bool askNotificationPermission = false;

  bool storageNearlyFull = false;
  String? lastError;

  Dhikr get currentDhikr =>
      dhikrs.firstWhere((d) => d.id == currentDhikrId,
          orElse: () => dhikrs.first);

  double get autoIntervalSeconds => settings.defaultAutoInterval;
  bool get isAutoRunning => _engine?.isRunning ?? false;
  bool get isAutoPaused => _engine?.state == AutoTimerState.paused;

  // ---------- التحميل والاسترجاع ----------
  Future<void> load() async {
    try {
      settings = storage.loadSettings();
      dhikrs = storage.loadDhikrs();
      daily = storage.loadDaily();
      sessions = storage.loadSessions();
      storageNearlyFull = storage.isNearlyFull;
      _propagateSettings();

      // استرجاع الحالة الحالية.
      final current = storage.loadCurrent();
      if (current != null) {
        final id = '${current['dhikrId'] ?? ''}';
        if (id.isNotEmpty && dhikrs.any((d) => d.id == id)) {
          currentDhikrId = id;
        }
        final savedCount = current['count'];
        if (savedCount is int) counter.setCount(savedCount);
        mode = current['mode'] == 'auto'
            ? CountMode.auto
            : CountMode.manual;
        sessionActive = current['sessionActive'] == true;
        if (sessionActive && current['sessionItems'] is List) {
          final items = (current['sessionItems'] as List)
              .whereType<Map<String, dynamic>>()
              .map(SessionItem.fromJson)
              .toList();
          final idx = current['sessionIndex'] is int
              ? current['sessionIndex'] as int
              : 0;
          if (items.isNotEmpty) {
            sessionLogic = SessionLogic(items);
            for (var i = 0; i < idx && i < items.length; i++) {
              sessionLogic!.skip(DateTime.now());
            }
            // إعادة بناء عدّ العنصر الحالي من العدد المحفوظ.
            final savedItemCount = current['count'];
            if (savedItemCount is int) {
              for (var i = 0; i < savedItemCount; i++) {
                sessionLogic!.recordTap(DateTime.now());
              }
            }
          } else {
            sessionActive = false;
          }
        }
      }
      counter.setTarget(currentDhikr.target);

      // استئناف التلقائي + تعويض الوقت الفائت (back-fill).
      final autoRun = AutoRunState.fromJsonString(storage.loadAutoRunRaw());
      if (autoRun != null && mode == CountMode.auto) {
        final now = DateTime.now();
        final missed = computeMissedTicks(
          lastTickAt: autoRun.lastTickAt,
          now: now,
          intervalMs: autoRun.intervalMs,
        );
        if (missed > 0) {
          _applyAutoTicks(missed, fromCatchUp: true);
          caughtUpCount = missed;
        }
        // استئناف التلقائي على نفس الوضع والفاصل — إلا لو اكتمل الهدف
        // أو انتهت الجلسة أثناء التعويض، فلا نعيد تشغيل محرك على عدّاد مكتمل.
        final finishedDuringCatchUp = counter.isComplete ||
            (autoRun.sessionMode && !sessionActive);
        if (!finishedDuringCatchUp) {
          _startEngine(
              Duration(milliseconds: autoRun.intervalMs), now,
              persist: true);
        } else {
          await storage.clearAutoRun();
        }
      } else if (counter.count > 0) {
        // جلسة يدوية غير مكتملة: نسأل المستخدم يكمل ولا يبدأ من جديد.
        pendingResume = true;
        resumeSummary =
            '«${currentDhikr.textAr}» — ${counter.count} تسبيحة';
      }

      _sessionStartedAt ??= DateTime.now();
      loaded = true;
      notifyListeners();
      checkReminders(DateTime.now());
    } catch (e, stack) {
      ErrorLog.record(e, stack);
      lastError = 'تعذّر تحميل بياناتك، رجعنا للقيم الافتراضية';
      loaded = true;
      notifyListeners();
    }
  }

  void _propagateSettings() {
    sound.updateSettings(settings);
    vibration.updateSettings(settings);
    wakeLock.updateSettings(settings);
  }

  // ---------- الحفظ الفوري ----------
  Future<void> _saveCurrent() async {
    final map = <String, dynamic>{
      'count': counter.count,
      'dhikrId': currentDhikrId,
      'mode': mode == CountMode.auto ? 'auto' : 'manual',
      'intervalSeconds': autoIntervalSeconds,
      'sessionActive': sessionActive,
      'sessionIndex': sessionLogic?.index ?? 0,
      'sessionItems': sessionActive
          ? (sessionLogic?.items.map((e) => e.toJson()).toList() ?? [])
          : [],
      'savedAt': DateTime.now().toIso8601String(),
    };
    await storage.saveCurrent(map);
  }

  Future<void> _saveAutoRun() async {
    final engine = _engine;
    if (engine == null || !engine.isRunning) {
      await storage.clearAutoRun();
      return;
    }
    final state = AutoRunState(
      startedAt: DateTime.now(),
      lastTickAt: DateTime.now(),
      intervalMs: engine.interval.inMilliseconds,
      countAtStart: counter.count,
      dhikrId: currentDhikrId,
      target: counter.target,
      sessionMode: sessionActive,
      sessionItems: sessionLogic?.items ?? const [],
      sessionIndex: sessionLogic?.index ?? 0,
    );
    await storage.saveAutoRunRaw(state.toJsonString());
  }

  Future<void> _saveDaily() async {
    // قصّ الأيام القديمة (أكثر من 400 يوم) حتى لا يتملى التخزين.
    final pruned = Map<String, int>.from(daily.counts);
    if (pruned.length > 400) {
      final keys = pruned.keys.toList()..sort();
      for (final k in keys.take(pruned.length - 400)) {
        pruned.remove(k);
      }
      daily = DailyCounts(pruned);
    }
    await storage.saveDaily(daily);
    storageNearlyFull = storage.isNearlyFull;
  }

  void _addDaily(int n, DateTime now) {
    if (n == 0) return;
    final key = DailyCounts.dayKey(now);
    final updated = Map<String, int>.from(daily.counts);
    // التراجع ينقص اليوم أيضاً (بحد أدنى صفر) حتى تتطابق الإحصائيات مع العداد.
    updated[key] = ((updated[key] ?? 0) + n).clamp(0, 100000000);
    if (updated[key] == 0) updated.remove(key);
    daily = DailyCounts(updated);
    unawaited(_saveDaily());
  }

  void _recordSession(int count, DateTime started, DateTime ended) {
    if (count <= 0) return;
    sessions = [
      ...sessions,
      SessionRecord(
        dhikrId: currentDhikrId,
        dhikrText: currentDhikr.textAr,
        count: count,
        startedAt: started,
        endedAt: ended,
      ),
    ];
    unawaited(storage.saveSessions(sessions));
  }

  // ---------- العد اليدوي ----------
  Future<void> tap() async {
    if (mode == CountMode.auto && isAutoRunning) return;
    final counted = counter.tap(nowMs: DateTime.now().millisecondsSinceEpoch);
    if (!counted) return;
    _checkTimeBasedSession();
    _addDaily(1, DateTime.now());
    unawaited(sound.playClick());
    unawaited(vibration.vibrateTap());
    await _saveCurrent();
    if (counter.isComplete) {
      await _handleComplete();
    }
    notifyListeners();
  }

  Future<void> undo() async {
    if (!counter.undo()) return;
    _addDaily(-1, DateTime.now());
    await _saveCurrent();
    notifyListeners();
  }

  Future<void> undoMany() async {
    final undone = counter.undoMany(10);
    if (undone == 0) return;
    _addDaily(-undone, DateTime.now());
    await _saveCurrent();
    notifyListeners();
  }

  Future<void> reset() async {
    final count = counter.count;
    if (count > 0) {
      _recordSession(count, _sessionStartedAt ?? DateTime.now(),
          DateTime.now());
    }
    await stopAuto();
    counter.reset();
    _sessionStartedAt = DateTime.now();
    await _saveCurrent();
    notifyListeners();
  }

  // ---------- التلقائي ----------
  Future<void> setMode(CountMode newMode) async {
    if (newMode == mode) return;
    if (newMode == CountMode.manual) {
      await pauseAuto();
    }
    mode = newMode;
    await _saveCurrent();
    notifyListeners();
  }

  Future<void> setAutoInterval(double seconds) async {
    final parsed = parseIntervalSeconds(seconds.toString());
    if (!parsed.isOk) {
      lastError = parsed.error;
      notifyListeners();
      return;
    }
    settings = settings.copyWith(defaultAutoInterval: parsed.value);
    await _persistSettings();
    if (isAutoRunning) {
      // إعادة التشغيل بالفاصل الجديد من غير فقدان العدد.
      await stopAutoKeepCount();
      await startAuto();
    }
  }

  void _startEngine(Duration interval, DateTime now, {bool persist = true}) {
    _engine?.stop();
    _engine = TimerEngine(interval: interval);
    _engine!.start(now);
    _autoTimer?.cancel();
    _autoTimer = Timer.periodic(interval, (_) => _onAutoTimerFire());
    if (persist) unawaited(_saveAutoRun());
    if (settings.wakeLockEnabled) unawaited(wakeLock.acquire());
  }

  Future<void> startAuto() async {
    mode = CountMode.auto;
    final interval = Duration(
        milliseconds: (autoIntervalSeconds * 1000).round());
    _startEngine(interval, DateTime.now());
    await _saveCurrent();
    notifyListeners();
  }

  Future<void> pauseAuto() async {
    if (_engine == null) return;
    _engine!.pause(DateTime.now());
    _autoTimer?.cancel();
    await storage.clearAutoRun();
    await wakeLock.release();
    await _saveCurrent();
    notifyListeners();
  }

  Future<void> resumeAuto() async {
    final engine = _engine;
    if (engine == null || !isAutoPaused) {
      await startAuto();
      return;
    }
    engine.resume(DateTime.now());
    _autoTimer?.cancel();
    _autoTimer = Timer.periodic(engine.interval, (_) => _onAutoTimerFire());
    await _saveAutoRun();
    if (settings.wakeLockEnabled) unawaited(wakeLock.acquire());
    notifyListeners();
  }

  Future<void> stopAuto() async {
    await stopAutoKeepCount();
    notifyListeners();
  }

  Future<void> stopAutoKeepCount() async {
    _autoTimer?.cancel();
    _autoTimer = null;
    _engine?.stop();
    _engine = null;
    await storage.clearAutoRun();
    await wakeLock.release();
  }

  /// كل تكة دورية: نحسب المستحق من ساعة الحائط (وليس بعدّ التكات).
  void _onAutoTimerFire() {
    final engine = _engine;
    if (engine == null || !engine.isRunning) return;
    final ticks = engine.dueTicks(DateTime.now());
    if (ticks <= 0) return;
    _applyAutoTicks(ticks, fromCatchUp: false);
    unawaited(_saveCurrent());
    unawaited(_saveAutoRun());
    notifyListeners();
  }

  /// عند الرجوع للمقدمة: عوض الوقت الفائت كله دفعة واحدة.
  Future<void> onForeground() async {
    final engine = _engine;
    if (engine != null && engine.isRunning) {
      final ticks = engine.catchUp(DateTime.now());
      if (ticks > 0) {
        caughtUpCount = ticks;
        _applyAutoTicks(ticks, fromCatchUp: true);
        await _saveCurrent();
        await _saveAutoRun();
        notifyListeners();
      }
    }
    checkReminders(DateTime.now());
  }

  /// تطبيق عدد من التكات مع احترام الحد والجلسة المتسلسلة.
  void _applyAutoTicks(int ticks, {required bool fromCatchUp}) {
    var remainingTicks = ticks;
    var guard = 0;
    while (remainingTicks > 0 && guard < 10000) {
      guard++;
      _checkTimeBasedSession();
      if (sessionActive && sessionLogic != null && !sessionLogic!.isFinished) {
        final item = sessionLogic!.currentItem;
        if (item == null) break;
        final itemRemaining = item.count > 0
            ? (item.count - sessionLogic!.currentCount)
            : remainingTicks;
        final apply = itemRemaining <= 0
            ? remainingTicks
            : remainingTicks.clamp(0, itemRemaining);
        for (var i = 0; i < apply; i++) {
          counter.autoTick();
          sessionLogic!.recordTap(DateTime.now());
        }
        _addDaily(apply, DateTime.now());
        remainingTicks -= apply;
        if (item.count > 0 && sessionLogic!.currentCount >= item.count) {
          // recordTap يقدّم تلقائياً عند الاكتمال؛ نسجل الجلسة وننتقل.
          _recordSession(
              item.count, _sessionStartedAt ?? DateTime.now(), DateTime.now());
          _advanceSessionOrFinish();
          if (sessionLogic!.isFinished) {
            remainingTicks = 0;
            break;
          }
        }
        if (counter.isComplete) break;
      } else {
        // ذكر واحد.
        final apply = counter.isOpen
            ? remainingTicks
            : remainingTicks.clamp(0, counter.remaining);
        for (var i = 0; i < apply; i++) {
          counter.autoTick();
        }
        _addDaily(apply, DateTime.now());
        remainingTicks -= apply;
        if (counter.isComplete) {
          unawaited(_handleComplete());
          remainingTicks = 0;
          break;
        }
        if (apply == 0) {
          break;
        }
      }
    }
    if (fromCatchUp && ticks > 0) {
      // رسالة التعويض تُعرض من الواجهة عبر caughtUpCount.
    }
  }

  void _advanceSessionOrFinish() {
    final logic = sessionLogic;
    if (logic == null) return;
    if (logic.isFinished) {
      sessionActive = false;
      sessionLogic = null;
      unawaited(stopAutoKeepCount());
      _sessionStartedAt = DateTime.now();
      return;
    }
    // انتقل للذكر التالي.
    final next = logic.currentItem;
    if (next != null) {
      final dhikr = dhikrs.firstWhere((d) => d.id == next.dhikrId,
          orElse: () => currentDhikr);
      currentDhikrId = dhikr.id;
      counter.reset();
      counter.setTarget(next.count > 0 ? next.count : dhikr.target);
      _sessionStartedAt = DateTime.now();
    }
  }

  void _checkTimeBasedSession() {
    final logic = sessionLogic;
    if (sessionActive && logic != null) {
      if (logic.checkTimeExpired(DateTime.now())) {
        _recordSession(logic.currentCount, _sessionStartedAt ?? DateTime.now(),
            DateTime.now());
        _advanceSessionOrFinish();
      }
    }
  }

  Future<void> _handleComplete() async {
    final completedCount = counter.count;
    final text = currentDhikr.textAr;
    _recordSession(
        completedCount, _sessionStartedAt ?? DateTime.now(), DateTime.now());
    await stopAutoKeepCount();
    unawaited(sound.playComplete());
    unawaited(vibration.vibrateComplete());
    if (sessionActive) {
      _advanceSessionOrFinish();
      if (sessionActive) {
        // انتقلنا للذكر التالي في الجلسة؛ نكمل.
        await _saveCurrent();
        notifyListeners();
        return;
      }
    }
    // إتمام ذكر واحد: نطلب إذن الإشعارات في هذه اللحظة المنطقية
    // (أول مرة فقط) حتى نستطيع إشعارك عند الإتمام لاحقاً.
    if (!settings.notificationsAsked && notifications.supported) {
      askNotificationPermission = true;
    } else if (notifications.granted) {
      unawaited(notifications.showCompletion(text, completedCount));
    }
    await _saveCurrent();
    notifyListeners();
  }

  // ---------- الأذكار ----------
  Future<void> selectDhikr(String id) async {
    if (id == currentDhikrId) return;
    if (counter.count > 0) {
      _recordSession(counter.count, _sessionStartedAt ?? DateTime.now(),
          DateTime.now());
    }
    await stopAutoKeepCount();
    sessionActive = false;
    sessionLogic = null;
    currentDhikrId = id;
    counter.reset();
    counter.setTarget(currentDhikr.target);
    _sessionStartedAt = DateTime.now();
    await _saveCurrent();
    notifyListeners();
  }

  Future<void> addDhikr(String textAr, int target) async {
    final id = 'custom_${DateTime.now().microsecondsSinceEpoch}';
    dhikrs = [
      ...dhikrs,
      Dhikr(
          id: id,
          textAr: textAr,
          target: target,
          order: dhikrs.length),
    ];
    await storage.saveDhikrs(dhikrs);
    notifyListeners();
  }

  Future<void> updateDhikr(String id, String textAr, int target) async {
    dhikrs = dhikrs
        .map((d) => d.id == id
            ? d.copyWith(textAr: textAr, target: target)
            : d)
        .toList();
    if (id == currentDhikrId) counter.setTarget(target);
    await storage.saveDhikrs(dhikrs);
    await _saveCurrent();
    notifyListeners();
  }

  Future<void> deleteDhikr(String id) async {
    if (dhikrs.length <= 1) return;
    dhikrs = dhikrs.where((d) => d.id != id).toList();
    if (id == currentDhikrId) {
      currentDhikrId = dhikrs.first.id;
      counter.reset();
      counter.setTarget(currentDhikr.target);
    }
    await storage.saveDhikrs(dhikrs);
    await _saveCurrent();
    notifyListeners();
  }

  Future<void> reorderDhikrs(int oldIndex, int newIndex) async {
    if (newIndex > oldIndex) newIndex -= 1;
    final list = List<Dhikr>.from(dhikrs);
    final item = list.removeAt(oldIndex);
    list.insert(newIndex, item);
    dhikrs = [
      for (var i = 0; i < list.length; i++) list[i].copyWith(order: i),
    ];
    await storage.saveDhikrs(dhikrs);
    notifyListeners();
  }

  // ---------- الجلسة المتسلسلة ----------
  Future<void> startSession(List<SessionItem> items) async {
    if (items.isEmpty) return;
    await stopAutoKeepCount();
    sessionLogic = SessionLogic(items);
    sessionLogic!.start(DateTime.now());
    sessionActive = true;
    mode = CountMode.manual;
    final first = items.first;
    final dhikr = dhikrs.firstWhere((d) => d.id == first.dhikrId,
        orElse: () => dhikrs.first);
    currentDhikrId = dhikr.id;
    counter.reset();
    counter.setTarget(first.count > 0 ? first.count : dhikr.target);
    _sessionStartedAt = DateTime.now();
    await _saveCurrent();
    notifyListeners();
  }

  Future<void> endSession() async {
    if (counter.count > 0) {
      _recordSession(counter.count, _sessionStartedAt ?? DateTime.now(),
          DateTime.now());
    }
    await stopAutoKeepCount();
    sessionActive = false;
    sessionLogic = null;
    counter.reset();
    counter.setTarget(currentDhikr.target);
    _sessionStartedAt = DateTime.now();
    await _saveCurrent();
    notifyListeners();
  }

  /// جلستا الصباح والمساء الجاهزتان.
  List<SessionItem> morningSession() => [
        const SessionItem(dhikrId: 'default_1', count: 33),
        const SessionItem(dhikrId: 'default_2', count: 33),
        const SessionItem(dhikrId: 'default_3', count: 33),
        const SessionItem(dhikrId: 'default_4', count: 100),
        const SessionItem(dhikrId: 'default_5', count: 100),
        const SessionItem(dhikrId: 'default_7', count: 10),
      ];

  List<SessionItem> eveningSession() => [
        const SessionItem(dhikrId: 'default_1', count: 33),
        const SessionItem(dhikrId: 'default_2', count: 33),
        const SessionItem(dhikrId: 'default_3', count: 33),
        const SessionItem(dhikrId: 'default_5', count: 100),
        const SessionItem(dhikrId: 'default_8', count: 100),
      ];

  // ---------- استئناف الجلسة ----------
  Future<void> confirmResume() async {
    pendingResume = false;
    await _saveCurrent();
    notifyListeners();
  }

  Future<void> discardResume() async {
    pendingResume = false;
    counter.reset();
    _sessionStartedAt = DateTime.now();
    await _saveCurrent();
    notifyListeners();
  }

  // ---------- الإعدادات ----------
  Future<void> updateSettings(AppSettings next) async {
    settings = next;
    _propagateSettings();
    await _persistSettings();
    notifyListeners();
  }

  Future<void> _persistSettings() async {
    await storage.saveSettings(settings);
    storageNearlyFull = storage.isNearlyFull;
  }

  Future<bool> requestNotificationPermissionNow() async {
    askNotificationPermission = false;
    settings = settings.copyWith(notificationsAsked: true);
    await _persistSettings();
    final granted = await notifications.requestPermission();
    notifyListeners();
    return granted;
  }

  Future<void> dismissNotificationAsk() async {
    askNotificationPermission = false;
    settings = settings.copyWith(notificationsAsked: true);
    await _persistSettings();
    notifyListeners();
  }

  // ---------- التذكيرات ----------
  void checkReminders(DateTime now) {
    if (!settings.remindersEnabled || !notifications.granted) return;
    final today = DailyCounts.dayKey(now);
    final lastNotified = storage.loadNotifiedDay() ?? '';
    for (final entry in {
      'morning': settings.reminderMorning,
      'evening': settings.reminderEvening,
    }.entries) {
      final marker = '$today-${entry.key}';
      if (lastNotified == marker) continue;
      final parts = entry.value.split(':');
      if (parts.length != 2) continue;
      final h = int.tryParse(parts[0]) ?? -1;
      final m = int.tryParse(parts[1]) ?? -1;
      if (h < 0 || m < 0) continue;
      final at = DateTime(now.year, now.month, now.day, h, m);
      final diff = now.difference(at);
      if (diff.inMinutes >= 0 && diff.inMinutes < 30) {
        unawaited(notifications.showReminder(
            'وقت الذكر', 'تعالى سبّح شوية، دقيقة واحدة تفرق'));
        unawaited(storage.saveNotifiedDay(marker));
      }
    }
  }

  // ---------- البيانات: تصدير/استيراد/مسح ----------
  Future<String> exportBackup() async {
    final json = BackupService.buildBackup(
      settings: settings,
      dhikrs: dhikrs,
      daily: daily,
      sessions: sessions,
      current: {
        'count': counter.count,
        'dhikrId': currentDhikrId,
        'mode': mode == CountMode.auto ? 'auto' : 'manual',
      },
    );
    await share.downloadBackup(json);
    settings = settings.copyWith(
        lastBackupAt: DateTime.now().toIso8601String());
    await _persistSettings();
    notifyListeners();
    return json;
  }

  /// يرجع رسالة خطأ عربية لو الملف غير صالح، أو null لو نجح.
  Future<String?> importBackupFromText(String raw) async {
    final checked = BackupService.validateBackup(raw);
    if (checked.error != null) return checked.error;
    final applied = BackupService.applyBackup(checked.data!);
    await stopAutoKeepCount();
    settings = applied.settings;
    dhikrs = applied.dhikrs;
    daily = applied.daily;
    sessions = applied.sessions;
    _propagateSettings();
    final current = applied.current;
    final id = '${current['dhikrId'] ?? ''}';
    if (id.isNotEmpty && dhikrs.any((d) => d.id == id)) {
      currentDhikrId = id;
    }
    final savedCount = current['count'];
    counter.setCount(savedCount is int ? savedCount : 0);
    counter.setTarget(currentDhikr.target);
    sessionActive = false;
    sessionLogic = null;
    await storage.saveSettings(settings);
    await storage.saveDhikrs(dhikrs);
    await storage.saveDaily(daily);
    await storage.saveSessions(sessions);
    await _saveCurrent();
    notifyListeners();
    return null;
  }

  /// مسح كل البيانات: أولاً نسخة احتياطية تلقائية للتحميل، ثم المسح.
  Future<void> clearAllData() async {
    // نسخة احتياطية تلقائية قبل المسح (أمان).
    final json = BackupService.buildBackup(
      settings: settings,
      dhikrs: dhikrs,
      daily: daily,
      sessions: sessions,
      current: {'count': counter.count, 'dhikrId': currentDhikrId},
    );
    await share.downloadBackup(json);
    await stopAutoKeepCount();
    await storage.clearAll();
    settings = const AppSettings();
    dhikrs = Dhikr.defaults();
    currentDhikrId = 'default_1';
    counter.reset();
    counter.setTarget(33);
    mode = CountMode.manual;
    sessionActive = false;
    sessionLogic = null;
    daily = const DailyCounts({});
    sessions = [];
    caughtUpCount = 0;
    pendingResume = false;
    _propagateSettings();
    notifyListeners();
  }

  @override
  void dispose() {
    _autoTimer?.cancel();
    _engine?.stop();
    super.dispose();
  }
}
