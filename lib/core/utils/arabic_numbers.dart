// أدوات الأرقام العربية — Arabic numerals utilities.
// Converts Western digits (0-9) to Eastern Arabic digits (٠-٩) and back.
// Pure Dart, no Flutter dependency, fully testable.

/// تحويل الأرقام الغربية إلى أرقام عربية مشرقية: 33 -> ٣٣
String toArabicDigits(String input) {
  const western = '0123456789';
  const eastern = '٠١٢٣٤٥٦٧٨٩';
  final buffer = StringBuffer();
  for (var i = 0; i < input.length; i++) {
    final ch = input[i];
    final idx = western.indexOf(ch);
    buffer.write(idx >= 0 ? eastern[idx] : ch);
  }
  return buffer.toString();
}

/// تحويل الأرقام العربية المشرقية إلى غربية: ٣٣ -> 33
String fromArabicDigits(String input) {
  const western = '0123456789';
  const eastern = '٠١٢٣٤٥٦٧٨٩';
  final buffer = StringBuffer();
  for (var i = 0; i < input.length; i++) {
    final ch = input[i];
    final idx = eastern.indexOf(ch);
    buffer.write(idx >= 0 ? western[idx] : ch);
  }
  return buffer.toString();
}

/// تنسيق عدد للعرض حسب الإعداد: أرقام عربية أو غربية.
/// Format a number for display: Arabic-Indic digits or Western digits.
String formatCount(int value, {required bool useArabicDigits}) {
  final text = value.toString();
  return useArabicDigits ? toArabicDigits(text) : text;
}

/// تنسيق عدد عشري للعرض (للفواصل): 0.5 -> ٠.٥
String formatDecimal(double value, {required bool useArabicDigits}) {
  final text = value % 1 == 0
      ? value.toInt().toString()
      : value.toStringAsFixed(1);
  return useArabicDigits ? toArabicDigits(text) : text;
}

/// تنسيق عدد كبير بفواصل آلاف: 1234 -> 1,234
String formatWithSeparators(int value, {required bool useArabicDigits}) {
  final raw = value.toString();
  final buffer = StringBuffer();
  for (var i = 0; i < raw.length; i++) {
    if (i > 0 && (raw.length - i) % 3 == 0) buffer.write(',');
    buffer.write(raw[i]);
  }
  final text = buffer.toString();
  return useArabicDigits ? toArabicDigits(text) : text;
}

/// تنسيق تاريخ بصيغة عربية: ٣٠/١١/٢٠٢٦
String formatDateAr(DateTime date, {bool useArabicDigits = true}) {
  final text =
      '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  return useArabicDigits ? toArabicDigits(text) : text;
}

/// تنسيق وقت بصيغة عربية: ٠٦:٠٠
String formatTimeAr(DateTime date, {bool useArabicDigits = true}) {
  final text =
      '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  return useArabicDigits ? toArabicDigits(text) : text;
}
