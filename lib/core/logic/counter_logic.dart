// منطق العداد الخالص — Pure counter logic (no Flutter imports).
// يُختبر بالكامل في test/counter_logic_test.dart.

/// منطق العداد: زيادة، تراجع، حد، debounce للضغطات السريعة جداً.
class CounterLogic {
  int _count = 0;
  int target = 0; // 0 = مفتوح بلا حد
  final List<int> _history = [];
  int _lastTapMs = -1000000;

  /// أقل زمن بين ضغطتين يدويتين بالمللي ثانية (debounce).
  static const int minTapGapMs = 50;

  /// أقصى عدد قبل التوقف القسري (حماية من الأرقام الضخمة).
  static const int maxCount = 1000000;

  int get count => _count;
  bool get isComplete => target > 0 && _count >= target;
  bool get isOpen => target == 0;
  bool get canUndo => _history.isNotEmpty;

  double get progress =>
      target <= 0 ? 0 : (_count / target).clamp(0.0, 1.0);

  int get remaining => target <= 0 ? 0 : (target - _count).clamp(0, target);

  void setCount(int value) {
    _count = value.clamp(0, maxCount);
    _history.clear();
  }

  void setTarget(int value) {
    target = value.clamp(0, maxCount);
  }

  /// ضغطة يدوية مع debounce. ترجع true لو اتحسبت.
  /// Manual tap with debounce. Returns true if counted.
  bool tap({required int nowMs}) {
    if (nowMs - _lastTapMs < minTapGapMs) return false; // ضغطة سريعة جداً: تجاهل
    if (isComplete) return false;
    if (_count >= maxCount) return false;
    _lastTapMs = nowMs;
    _pushHistory();
    _count++;
    return true;
  }

  /// زيادة من المؤقت التلقائي (بلا debounce).
  bool autoTick() {
    if (isComplete) return false;
    if (_count >= maxCount) return false;
    _pushHistory();
    _count++;
    return true;
  }

  void _pushHistory() {
    _history.add(_count);
    if (_history.length > 200) _history.removeAt(0);
  }

  /// تراجع عن آخر ضغطة.
  bool undo() {
    if (_history.isEmpty) return false;
    _count = _history.removeLast();
    return true;
  }

  /// تراجع عن آخر 10 ضغطات (الضغط الطويل على زر التراجع).
  int undoMany(int steps) {
    var undone = 0;
    for (var i = 0; i < steps && _history.isNotEmpty; i++) {
      _count = _history.removeLast();
      undone++;
    }
    return undone;
  }

  void reset() {
    _count = 0;
    _history.clear();
  }
}
