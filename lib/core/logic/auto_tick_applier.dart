// تطبيق تكات تلقائية على العداد والجلسة — منطق خالص مشترك.
// يستخدمه المتحكم (الواجهة) ومعالج مهمة الخلفية (الخدمة الأمامية
// في أندرويد) حتى يعدّ التلقائي بنفس القواعد في الحالتين:
// احترام الحد، والتقدم للذكر التالي عند اكتمال عنصر الجلسة،
// وتسجيل كل عنصر مكتمل. لا يعرف شيئاً عن التخزين أو الصوت.
//
// ملاحظة: هذا إصلاح لعطل كامن في حلقة المتحكم القديمة — كان
// recordTap يقدّم الجلسة داخلياً قبل أن يفحص المتحكم الاكتمال،
// فتخطّى التسجيل والتقدم وكسر الحلقة عند أول عنصر مكتمل،
// فتنتهي الجلسة بعد الذكر الأول فقط (أُثبت باختبار حي قبل الاستخراج).

import 'counter_logic.dart';
import 'session_logic.dart';

/// نتيجة تطبيق التكات: ما الذي حدث ليتصرف المتصل
/// (تسجيل جلسة، إيقاف التلقائي، تغيير الذكر الحالي).
class AutoTickOutcome {
  /// عدد الضغطات المطبقة فعلاً على العداد.
  final int applied;

  /// اكتمل ذكر واحد (بلا جلسة) — المتصل يوقف التلقائي ويحتفل.
  final bool singleCompleted;

  /// انتهت الجلسة كلها (آخر عنصر اكتمل).
  final bool sessionFinished;

  /// انتقلنا لذكر تالٍ في الجلسة (والعداد اتصفّر للعنصر الجديد).
  final bool sessionAdvanced;

  /// معرّف الذكر التالي بعد التقدم (إن وجد).
  final String? nextDhikrId;

  /// عدد العنصر التالي (0 = بلا عدد محدد، فيُستخدم هدف الذكر نفسه).
  final int nextItemCount;

  const AutoTickOutcome({
    required this.applied,
    this.singleCompleted = false,
    this.sessionFinished = false,
    this.sessionAdvanced = false,
    this.nextDhikrId,
    this.nextItemCount = 0,
  });
}

/// يطبّق [ticks] تكة على [counter] والجلسة [session] (لو نشطة).
/// [onRecordSession] تُستدعى لكل عنصر/ذكر مكتمل بعدده ومعرّف ذكره
/// (المتصل يحفظ سجل الجلسة). يعيد وصف ما حدث.
AutoTickOutcome applyAutoTicks({
  required CounterLogic counter,
  required SessionLogic? session,
  required int ticks,
  required DateTime now,
  required String currentDhikrId,
  required void Function(int count, String dhikrId) onRecordSession,
}) {
  var remainingTicks = ticks;
  var applied = 0;
  var singleCompleted = false;
  var sessionFinished = false;
  var sessionAdvanced = false;
  String? nextDhikrId;
  var nextItemCount = 0;
  var guard = 0;

  while (remainingTicks > 0 && guard < 10000) {
    guard++;
    // انتهاء مدة العنصر الحالي (للأذكار المحددة بوقت):
    // العنصر المنتهي يُتخطى بلا تسجيل (عدده صفر بعد التقدم).
    if (session != null && session.checkTimeExpired(now)) {
      if (session.isFinished) {
        sessionFinished = true;
        remainingTicks = 0;
        break;
      }
      final next = session.currentItem;
      if (next != null) {
        sessionAdvanced = true;
        nextDhikrId = next.dhikrId;
        nextItemCount = next.count;
        counter.reset();
      }
      continue;
    }
    if (session != null && !session.isFinished) {
      final item = session.currentItem;
      if (item == null) break;
      final itemRemaining = item.count > 0
          ? (item.count - session.currentCount)
          : remainingTicks;
      final apply = itemRemaining <= 0
          ? remainingTicks
          : remainingTicks.clamp(0, itemRemaining);
      var itemDone = false;
      for (var i = 0; i < apply; i++) {
        if (counter.autoTick()) applied++;
        // recordTap يرجع true عند اكتمال العنصر وتقدمه داخلياً.
        if (session.recordTap(now)) itemDone = true;
      }
      remainingTicks -= apply;
      if (itemDone) {
        onRecordSession(item.count, item.dhikrId);
        if (session.isFinished) {
          sessionFinished = true;
          remainingTicks = 0;
          break;
        }
        final next = session.currentItem;
        if (next != null) {
          sessionAdvanced = true;
          nextDhikrId = next.dhikrId;
          nextItemCount = next.count;
          counter.reset();
        }
      }
      if (counter.isComplete) break;
    } else {
      // ذكر واحد.
      final apply = counter.isOpen
          ? remainingTicks
          : remainingTicks.clamp(0, counter.remaining);
      for (var i = 0; i < apply; i++) {
        if (counter.autoTick()) applied++;
      }
      remainingTicks -= apply;
      if (counter.isComplete) {
        singleCompleted = true;
        onRecordSession(counter.count, currentDhikrId);
        remainingTicks = 0;
        break;
      }
      if (apply == 0) break;
    }
  }

  return AutoTickOutcome(
    applied: applied,
    singleCompleted: singleCompleted,
    sessionFinished: sessionFinished,
    sessionAdvanced: sessionAdvanced,
    nextDhikrId: nextDhikrId,
    nextItemCount: nextItemCount,
  );
}
