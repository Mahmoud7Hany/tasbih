// منطق الجلسة المتسلسلة الخالص — Pure sequential session logic.
// ينتقل تلقائياً للذكر التالي عند انتهاء الحالي.
// Tested in test/session_test.dart.

import '../../data/models/dhikr.dart';

/// جلسة متسلسلة: قائمة أذكار، لكل ذكر عدد (أو مدة بالدقائق).
class SessionLogic {
  final List<SessionItem> items;
  int _index = 0;
  int _currentCount = 0;
  DateTime? _itemStartedAt;

  SessionLogic(this.items);

  bool get isEmpty => items.isEmpty;
  bool get isFinished => _index >= items.length;
  int get index => _index;
  int get totalItems => items.length;
  int get currentCount => _currentCount;
  SessionItem? get currentItem =>
      (_index >= 0 && _index < items.length) ? items[_index] : null;

  double get overallProgress =>
      items.isEmpty ? 0 : (_index / items.length).clamp(0.0, 1.0);

  double get itemProgress {
    final item = currentItem;
    if (item == null) return 0;
    if (item.count > 0) return (_currentCount / item.count).clamp(0.0, 1.0);
    return 0;
  }

  void start(DateTime now) {
    _index = 0;
    _currentCount = 0;
    _itemStartedAt = now;
  }

  /// تسجيل ضغطة في العنصر الحالي. ترجع true لو اكتمل العنصر وانتقلنا.
  /// Returns true when the current item completed and we advanced.
  bool recordTap(DateTime now) {
    final item = currentItem;
    if (item == null) return false;
    _currentCount++;
    if (item.count > 0 && _currentCount >= item.count) {
      _advance(now);
      return true;
    }
    return false;
  }

  /// تحقق من انتهاء مدة العنصر الحالي (للأذكار المحددة بوقت).
  /// Returns true when a time-based item expired and we advanced.
  bool checkTimeExpired(DateTime now) {
    final item = currentItem;
    if (item == null || item.minutes <= 0 || _itemStartedAt == null) {
      return false;
    }
    if (now.difference(_itemStartedAt!).inMinutes >= item.minutes) {
      _advance(now);
      return true;
    }
    return false;
  }

  void _advance(DateTime now) {
    _index++;
    _currentCount = 0;
    _itemStartedAt = now;
  }

  /// تخطي العنصر الحالي يدوياً.
  void skip(DateTime now) {
    if (!isFinished) _advance(now);
  }
}
