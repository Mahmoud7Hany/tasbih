// منطق المؤقت التلقائي الخالص — Pure auto-timer logic (no Flutter).
// يمنع تداخل مؤقتين، ويحسب تعويض الوقت الفائت عند الرجوع من الخلفية.
// Tested in test/timer_logic_test.dart.

enum AutoTimerState { stopped, running, paused }

/// مؤقت تلقائي يعتمد على ساعة قابلة للحقن (للاختبار).
class AutoTimer {
  final Duration interval;
  AutoTimerState _state = AutoTimerState.stopped;
  DateTime? _lastTickAt;
  DateTime? _pausedAt;

  AutoTimer({required this.interval})
      : assert(interval.inMilliseconds >= 300 &&
            interval.inMilliseconds <= 10000);

  AutoTimerState get state => _state;
  bool get isRunning => _state == AutoTimerState.running;
  bool get isPaused => _state == AutoTimerState.paused;
  bool get isStopped => _state == AutoTimerState.stopped;

  /// بدء المؤقت. لو شغال أصلاً، لا ينشئ مؤقتاً ثانياً (يرجع false).
  /// Starting twice is a no-op: prevents overlapping timers.
  bool start(DateTime now) {
    if (_state == AutoTimerState.running) return false;
    _state = AutoTimerState.running;
    _lastTickAt = now;
    _pausedAt = null;
    return true;
  }

  /// إيقاف مؤقت (يمكن الاستئناف).
  bool pause(DateTime now) {
    if (_state != AutoTimerState.running) return false;
    _state = AutoTimerState.paused;
    _pausedAt = now;
    return true;
  }

  /// استئناف بعد إيقاف مؤقت. يرجع عدد الضغطات الفائتة أثناء الإيقاف؟
  /// لا: أثناء الإيقاف المؤقت لا يُحتسب شيء. لكن عند الرجوع من الخلفية
  /// (والمؤقت كان شغالاً) نستخدم [catchUp] بدلاً من ذلك.
  bool resume(DateTime now) {
    if (_state != AutoTimerState.paused) return false;
    _state = AutoTimerState.running;
    _lastTickAt = now;
    _pausedAt = null;
    return true;
  }

  /// إيقاف كامل وإعادة ضبط.
  void stop() {
    _state = AutoTimerState.stopped;
    _lastTickAt = null;
    _pausedAt = null;
  }

  /// هل حان وقت ضغطة الآن؟ يُستدعى من Timer.periodic.
  bool isTickDue(DateTime now) {
    if (_state != AutoTimerState.running || _lastTickAt == null) {
      return false;
    }
    return now.difference(_lastTickAt!) >= interval;
  }

  /// تسجيل أن ضغطة تمت الآن.
  void markTicked(DateTime now) {
    _lastTickAt = now;
  }

  /// تعويض الوقت الفائت: عند الرجوع من الخلفية والمؤقت شغال،
  /// احسب كم ضغطة فاتت. الحد الأقصى 1000 ضغطة حتى لا ينفجر العدد
  /// لو الجهاز نام ساعات طويلة.
  int catchUp(DateTime now, {int maxTicks = 1000}) {
    if (_state != AutoTimerState.running || _lastTickAt == null) return 0;
    final elapsed = now.difference(_lastTickAt!);
    if (elapsed < interval) return 0;
    final ticks = elapsed.inMilliseconds ~/ interval.inMilliseconds;
    final applied = ticks.clamp(0, maxTicks);
    // نحرّك آخر ضغطة للأمام بمقدار ما تم تعويضه.
    _lastTickAt = _lastTickAt!
        .add(Duration(milliseconds: applied * interval.inMilliseconds));
    return applied;
  }

  /// مدة الإيقاف المؤقت (للتشخيص فقط).
  Duration pausedFor(DateTime now) {
    if (_pausedAt == null) return Duration.zero;
    return now.difference(_pausedAt!);
  }
}
