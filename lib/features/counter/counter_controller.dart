// المتحكم الرئيسي — Counter controller (ChangeNotifier).
// يربط المنطق الخالص (CounterLogic / TimerEngine / SessionLogic)
// بالتخزين والخدمات. الحفظ فوري عند كل تغيير، والاسترجاع كامل
// عند الفتح، بما فيه تعويض الوقت الفائت (back-fill) للتلقائي.

import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/errors/error_handler.dart';
import '../../core/logic/auto_tick_applier.dart';
import '../../core/logic/auto_timer.dart';
import '../../core/logic/counter_logic.dart';
import '../../core/logic/mini_counter_logic.dart';
import '../../core/logic/session_logic.dart';
import '../../core/logic/timer_engine.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/arabic_numbers.dart';
import '../../core/utils/validators.dart';
import '../../data/models/dhikr.dart';
import '../../data/models/session.dart';
import '../../data/models/settings.dart';
import '../../data/services/android_counter_service.dart';
import '../../data/services/backup_service.dart';
import '../../data/services/mini_counter_service.dart';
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
  final ShareService share;
  final MiniCounterService mini;

  CounterController({
    required this.storage,
    required this.sound,
    required this.vibration,
    required this.wakeLock,
    required this.share,
    required this.mini,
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

  bool storageNearlyFull = false;
  String? lastError;

  /// وقت آخر مزامنة محلية للعداد المصغر (لمقارنة حداثة حالة IndexedDB).
  int _miniLocalUpdatedAtMs = 0;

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
        _rebuildSessionFromCurrent(current);
      }
      counter.setTarget(currentDhikr.target);

      // دمج أي ضغطات +1 تمت من الإشعار الثابت أثناء إغلاق التطبيق.
      await _mergeMiniRemoteState();

      // استئناف التلقائي + تعويض الوقت الفائت (back-fill).
      final autoRunExisted =
          AutoRunState.fromJsonString(storage.loadAutoRunRaw()) != null &&
              mode == CountMode.auto;
      await _restoreAutoRun();
      if (!autoRunExisted && counter.count > 0) {
        // جلسة يدوية غير مكتملة: نسأل المستخدم يكمل ولا يبدأ من جديد.
        pendingResume = true;
        resumeSummary =
            '«${currentDhikr.textAr}» — ${counter.count} تسبيحة';
      }

      _sessionStartedAt ??= DateTime.now();
      loaded = true;
      // لو كان الإشعار الثابت نشطاً قبل القفل، أعد إظهاره بصمت.
      await mini.restoreNotification(_miniSnapshot());
      _syncMini();
      notifyListeners();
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
    mini.updateSettings(settings);
  }

  /// إعادة بناء الجلسة المتسلسلة من الحالة المحفوظة (load وعند الدمج).
  void _rebuildSessionFromCurrent(Map<String, dynamic> current) {
    if (!sessionActive) {
      sessionLogic = null;
      return;
    }
    if (current['sessionItems'] is! List) return;
    final items = (current['sessionItems'] as List)
        .whereType<Map<String, dynamic>>()
        .map(SessionItem.fromJson)
        .toList();
    final idx = current['sessionIndex'] is int
        ? current['sessionIndex'] as int
        : 0;
    if (items.isEmpty) {
      sessionActive = false;
      sessionLogic = null;
      return;
    }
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
  }

  /// استئناف التلقائي من الحالة المحفوظة + تعويض الوقت الفائت.
  /// يرجع true لو استؤنف المحرك (ولم يكتمل الهدف أثناء التعويض).
  Future<bool> _restoreAutoRun() async {
    final autoRun = AutoRunState.fromJsonString(storage.loadAutoRunRaw());
    if (autoRun == null || mode != CountMode.auto) return false;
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
    final finishedDuringCatchUp =
        counter.isComplete || (autoRun.sessionMode && !sessionActive);
    if (!finishedDuringCatchUp) {
      _startEngine(Duration(milliseconds: autoRun.intervalMs), now,
          persist: true);
      return true;
    }
    await storage.clearAutoRun();
    return false;
  }

  /// إيقاف المحرك المحلي مع الاحتفاظ بحالة التشغيل المحفوظة
  /// (لتكملها الخدمة الأمامية في أندرويد) — بلا مسح autoRun.
  Future<void> suspendLocalAuto() async {
    final engine = _engine;
    if (engine == null) return;
    await _saveAutoRun(); // المحرك شغال: تُحفظ الحالة قبل إيقافه.
    _autoTimer?.cancel();
    _autoTimer = null;
    engine.stop();
    _engine = null;
    await wakeLock.release();
  }

  // ---------- العداد المصغر ----------
  /// لقطة الحالة الحالية للعائم (ألوان الثيم الفعّالة كـ ARGB ints).
  MiniSnapshot _miniSnapshot() {
    final s = settings;
    // السطوع الفعّال: صريح من الإعدادات، أو من النظام عبر
    // PlatformDispatcher مباشرة (بلا WidgetsBinding حتى لا ينكسر
    // في اختبارات الوحدة التي بلا binding؛ والفشل يرجع للنهاري).
    Brightness brightness;
    if (s.themeMode == ThemeModeChoice.dark) {
      brightness = Brightness.dark;
    } else if (s.themeMode == ThemeModeChoice.light) {
      brightness = Brightness.light;
    } else {
      try {
        brightness = ui.PlatformDispatcher.instance.platformBrightness;
      } catch (_) {
        brightness = Brightness.light;
      }
    }
    final seed = AppTheme.seedFor(s.colorTheme, brightness);
    final scheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: brightness,
    );
    _miniLocalUpdatedAtMs = DateTime.now().millisecondsSinceEpoch;
    return MiniSnapshot(
      count: counter.count,
      countText: formatCount(counter.count,
          useArabicDigits: s.showArabicDigits),
      dhikrText: currentDhikr.textAr,
      dhikrId: currentDhikrId,
      autoRunning: isAutoRunning,
      autoPaused: isAutoPaused,
      primary: scheme.primary.value,
      container: scheme.primaryContainer.value,
      onContainer: scheme.onPrimaryContainer.value,
      surface: scheme.surface.value,
      updatedAtMs: _miniLocalUpdatedAtMs,
      useArabicDigits: s.showArabicDigits,
      pipSize: s.miniPipSize,
      goal: counter.target,
    );
  }

  /// مزامنة فورية مع النافذة العائمة/الإشعار بعد كل تغيير حالة.
  void _syncMini() {
    unawaited(mini.sync(_miniSnapshot()));
  }

  /// دمج ضغطات الإشعار الثابت (IndexedDB): الأحدث يكسب، والفرق يُطبَّق
  /// على العداد والإحصائيات اليومية مع احترام الحد.
  Future<void> _mergeMiniRemoteState() async {
    if (!settings.floatEnabled) return;
    try {
      final remote = await mini.readRemoteState();
      if (remote == null) return;
      final delta = mergeMiniDelta(
        localCount: counter.count,
        localUpdatedAtMs: _miniLocalUpdatedAtMs,
        remoteCount: remote.count,
        remoteUpdatedAtMs: remote.updatedAtMs,
      );
      if (delta == 0) return;
      if (delta > 0) {
        final apply = counter.isOpen
            ? delta
            : delta.clamp(0, counter.remaining);
        for (var i = 0; i < apply; i++) {
          counter.autoTick();
        }
        _addDaily(apply, DateTime.now());
        if (counter.isComplete) {
          await _handleComplete();
        }
      } else {
        final apply = (-delta).clamp(0, counter.count);
        for (var i = 0; i < apply; i++) {
          counter.undo();
        }
        _addDaily(-apply, DateTime.now());
      }
      _miniLocalUpdatedAtMs = remote.updatedAtMs;
      await _saveCurrent();
    } catch (_) {}
  }

  /// تشغيل/إيقاف العداد العائم من مفتاح الإعدادات.
  /// يرجع رسالة خطأ عربية لو فشل الفتح (وعندها يرجع المفتاح مقفولاً).
  Future<String?> setFloatEnabled(bool value) async {
    if (value) {
      if (!settings.floatEnabled) {
        settings = settings.copyWith(floatEnabled: true);
        _propagateSettings();
        await _persistSettings();
      }
      final err = await mini.enable(_miniSnapshot());
      if (err != null) {
        settings = settings.copyWith(floatEnabled: false);
        _propagateSettings();
        await _persistSettings();
        notifyListeners();
        return err;
      }
      notifyListeners();
      return null;
    } else {
      await mini.disable();
      settings = settings.copyWith(floatEnabled: false);
      _propagateSettings();
      await _persistSettings();
      notifyListeners();
      return null;
    }
  }

  /// زر «عداد عائم» في شاشة العد: فتح/إغلاق النافذة،
  /// والمفتاح يعكس الحالة الفعلية (مغلق ← مقفول).
  Future<String?> toggleMini() async {
    if (mini.isOpen) {
      return setFloatEnabled(false);
    }
    return setFloatEnabled(true);
  }

  /// أُغلقت النافذة العائمة من الخارج (زر X في الـ PiP أو سحب
  /// الإشعار الثابت): المفتاح يرجع مقفولاً وتتحدث الحالة.
  /// على أندرويد: النافذة فقط تُقفل — الخدمة الأمامية والإشعار
  /// يستمران (مسؤولية المتحكم عبر closeOverlayOnly).
  Future<void> handleMiniExternalClose() async {
    if (!settings.floatEnabled && !mini.isOpen) return;
    await mini.closeOverlayOnly();
    settings = settings.copyWith(floatEnabled: false);
    _propagateSettings();
    await _persistSettings();
    notifyListeners();
  }

  /// أفعال قادمة من العداد العائم (نافذة PiP / إشعار / Media Session).
  Future<void> handleMiniAction(String action) async {
    switch (action) {
      case 'tap':
        await tap();
        break;
      case 'autoToggle':
        if (isAutoRunning) {
          await pauseAuto();
        } else if (isAutoPaused) {
          await resumeAuto();
        } else {
          await startAuto();
        }
        break;
      case 'autoStart':
        if (isAutoPaused) {
          await resumeAuto();
        } else if (!isAutoRunning) {
          await startAuto();
        }
        break;
      case 'autoPause':
        if (isAutoRunning) await pauseAuto();
        break;
      default:
        return;
    }
    _syncMini();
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
    _syncMini();
    notifyListeners();
  }

  Future<void> undo() async {
    if (!counter.undo()) return;
    _addDaily(-1, DateTime.now());
    await _saveCurrent();
    _syncMini();
    notifyListeners();
  }

  Future<void> undoMany() async {
    final undone = counter.undoMany(10);
    if (undone == 0) return;
    _addDaily(-undone, DateTime.now());
    await _saveCurrent();
    _syncMini();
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
    _syncMini();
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
    _syncMini();
  }

  Future<void> pauseAuto() async {
    if (_engine == null) return;
    _engine!.pause(DateTime.now());
    _autoTimer?.cancel();
    await storage.clearAutoRun();
    await wakeLock.release();
    await _saveCurrent();
    notifyListeners();
    // بلا تكات بعد الإيقاف، لا أحد يحدّث حالة Media Session،
    // فتظل أيقونة التشغيل/الإيقاف في الـ PiP على «playing».
    _syncMini();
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
    _syncMini();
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
    _syncMini();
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
    _syncMini();
    notifyListeners();
  }

  /// عند الذهاب للخلفية (أندرويد): أوقف المحرك المحلي من غير مسح
  /// حالة التشغيل، وسلّم العد للخدمة الأمامية لتكمله.
  Future<void> onBackground() async {
    if (!isAndroidApp) return;
    if (!mini.android.isRunning) return;
    if (_engine != null) {
      await suspendLocalAuto();
    }
    await mini.android.takeOverAuto();
  }

  /// دمج ما غيّرته الخدمة الأمامية في التخزين أثناء الخلفية
  /// (أندرويد): العدد والذكر والوضع والإحصائيات وسجل الجلسات.
  Future<void> _mergeAndroidServiceState() async {
    final current = storage.loadCurrent();
    if (current != null) {
      final id = '${current['dhikrId'] ?? ''}';
      if (id.isNotEmpty && dhikrs.any((d) => d.id == id)) {
        currentDhikrId = id;
      }
      final savedCount = current['count'];
      if (savedCount is int) counter.setCount(savedCount);
      counter.setTarget(currentDhikr.target);
      mode = current['mode'] == 'auto'
          ? CountMode.auto
          : CountMode.manual;
      sessionActive = current['sessionActive'] == true;
      _rebuildSessionFromCurrent(current);
    }
    daily = storage.loadDaily();
    sessions = storage.loadSessions();
    storageNearlyFull = storage.isNearlyFull;
  }

  /// عند الرجوع للمقدمة: عوض الوقت الفائت كله دفعة واحدة.
  Future<void> onForeground() async {
    // أولاً: دمج أي ضغطات تمت من الإشعار الثابت أثناء الغياب.
    await _mergeMiniRemoteState();
    if (isAndroidApp && mini.android.isRunning) {
      // الخدمة كانت تملك العد: أوقف محركها أولاً، ثم اعتمد ما حفظته
      // واستأنف محلياً من الحالة المحفوظة.
      await mini.android.releaseAuto();
      await _mergeAndroidServiceState();
      await _restoreAutoRun();
      _syncMini();
      notifyListeners();
      return;
    }
    final engine = _engine;
    if (engine != null && engine.isRunning) {
      final ticks = engine.catchUp(DateTime.now());
      if (ticks > 0) {
        caughtUpCount = ticks;
        _applyAutoTicks(ticks, fromCatchUp: true);
        await _saveCurrent();
        await _saveAutoRun();
        _syncMini();
        notifyListeners();
      }
    }
  }

  /// تطبيق عدد من التكات مع احترام الحد والجلسة المتسلسلة.
  /// (المنطق في applyAutoTicks المشترك مع مهمة الخلفية في أندرويد.)
  void _applyAutoTicks(int ticks, {required bool fromCatchUp}) {
    final outcome = applyAutoTicks(
      counter: counter,
      session: sessionActive ? sessionLogic : null,
      ticks: ticks,
      now: DateTime.now(),
      currentDhikrId: currentDhikrId,
      onRecordSession: (count, dhikrId) {
        _recordSession(count, _sessionStartedAt ?? DateTime.now(),
            DateTime.now());
      },
    );
    _addDaily(outcome.applied, DateTime.now());
    if (outcome.sessionAdvanced && outcome.nextDhikrId != null) {
      // انتقلنا للذكر التالي في الجلسة.
      final next = dhikrs.firstWhere((d) => d.id == outcome.nextDhikrId,
          orElse: () => currentDhikr);
      currentDhikrId = next.id;
      counter.setTarget(outcome.nextItemCount > 0
          ? outcome.nextItemCount
          : next.target);
      _sessionStartedAt = DateTime.now();
    }
    if (outcome.sessionFinished) {
      sessionActive = false;
      sessionLogic = null;
      unawaited(stopAutoKeepCount());
      _sessionStartedAt = DateTime.now();
    }
    if (outcome.singleCompleted) {
      // اكتمل ذكر واحد: أوقف التلقائي واحتفل
      // (التسجيل تم في onRecordSession أعلاه).
      unawaited(stopAutoKeepCount());
      unawaited(sound.playComplete());
      unawaited(vibration.vibrateComplete());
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
    // إتمام ذكر واحد.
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
    _syncMini();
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
    _syncMini();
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
    _syncMini();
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
    _syncMini();
    notifyListeners();
  }

  Future<void> _persistSettings() async {
    await storage.saveSettings(settings);
    storageNearlyFull = storage.isNearlyFull;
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
