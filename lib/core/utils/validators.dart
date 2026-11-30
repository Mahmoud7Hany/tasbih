// التحقق من الإدخالات — Input validators.
// كل القواعد هنا خالصة (Pure Dart) حتى تُختبر بسهولة.
// All rules are pure Dart so they can be unit-tested easily.

import 'arabic_numbers.dart';

/// نتيجة تحقق: إما قيمة صحيحة أو رسالة خطأ عربية ودودة.
class ValidationResult<T> {
  final T? value;
  final String? error;
  const ValidationResult.ok(this.value) : error = null;
  const ValidationResult.err(this.error) : value = null;
  bool get isOk => error == null;
}

/// تحويل نص إلى عدد صحيح مع قبول الأرقام العربية، ورفض الفراغ وغير الصالح.
ValidationResult<int> parsePositiveInt(
  String raw, {
  int min = 1,
  int max = 1000000,
  String fieldName = 'العدد',
}) {
  final cleaned = fromArabicDigits(raw.trim());
  if (cleaned.isEmpty) {
    return ValidationResult.err('$fieldName فارغ، اكتب رقماً من فضلك');
  }
  final value = int.tryParse(cleaned);
  if (value == null) {
    return const ValidationResult.err('الرقم غير صالح، اكتب أرقاماً فقط');
  }
  if (value < min) {
    return ValidationResult.err('$fieldName لازم يكون $min أو أكثر');
  }
  if (value > max) {
    return ValidationResult.err(
        '$fieldName كبير جداً، الحد الأقصى ${formatWithSeparators(max, useArabicDigits: false)}');
  }
  return ValidationResult.ok(value);
}

/// تحقق من فاصل العد التلقائي بالثواني: بين 0.3 و 10 ثوانٍ.
ValidationResult<double> parseIntervalSeconds(String raw) {
  final cleaned = fromArabicDigits(raw.trim());
  if (cleaned.isEmpty) {
    return const ValidationResult.err('الفاصل فارغ، اكتب رقماً من فضلك');
  }
  final value = double.tryParse(cleaned);
  if (value == null || value.isNaN || value.isInfinite) {
    return const ValidationResult.err('الفاصل غير صالح، اكتب رقماً مثل 1 أو 0.5');
  }
  if (value < 0.3) {
    return const ValidationResult.err('الفاصل صغير جداً، أقل فاصل 0.3 ثانية');
  }
  if (value > 10) {
    return const ValidationResult.err('الفاصل كبير جداً، أقصى فاصل 10 ثوانٍ');
  }
  return ValidationResult.ok(value);
}

/// تحقق من نص الذكر: غير فارغ، وطوله معقول.
ValidationResult<String> parseDhikrText(String raw) {
  final text = raw.trim();
  if (text.isEmpty) {
    return const ValidationResult.err('اكتب نص الذكر أولاً');
  }
  if (text.length > 200) {
    return const ValidationResult.err('نص الذكر طويل جداً (أقصى 200 حرف)');
  }
  return ValidationResult.ok(text);
}

/// تحقق من وقت التذكير بصيغة HH:MM.
ValidationResult<String> parseTimeOfDay(String raw) {
  final parts = raw.trim().split(':');
  if (parts.length != 2) {
    return const ValidationResult.err('الوقت لازم يكون بالصيغة HH:MM مثل 06:00');
  }
  final h = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) {
    return const ValidationResult.err('الوقت غير صالح');
  }
  final hh = h.toString().padLeft(2, '0');
  final mm = m.toString().padLeft(2, '0');
  return ValidationResult.ok('$hh:$mm');
}
