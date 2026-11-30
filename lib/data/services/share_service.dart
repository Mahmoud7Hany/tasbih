// المشاركة — Share service.
// مشاركة الإنجاز كنص (Web Share API إن وُجد، وإلا نسخ للحافظة)،
// وكمشاركة صورة: الواجهة تلتقط كارت الإنجاز PNG، وهنا ننزّله
// (أو نشاركه كنص معه) — في الويب لا توجد مشاركة ملفات موثوقة
// بدون خادم، فالتحميل هو البديل الصادق.

import 'dart:convert';

import 'web_apis.dart';

class ShareService {
  const ShareService();

  bool get canShare => WebApis.supportsShare;

  String achievementText({
    required String dhikrText,
    required int count,
    required DateTime date,
    required bool useArabicDigits,
  }) {
    final countText = useArabicDigits
        ? count.toString().split('').map((c) {
            const w = '0123456789';
            const e = '٠١٢٣٤٥٦٧٨٩';
            final i = w.indexOf(c);
            return i >= 0 ? e[i] : c;
          }).join()
        : count.toString();
    final day =
        '${date.day}/${date.month}/${date.year}';
    return '📿 سبحت $countText مرة «$dhikrText» يوم $day — تطبيق سبحة إلكترونية ذكية';
  }

  /// مشاركة كنص؛ لو المشاركة غير مدعومة ننسخ للحافظة.
  /// Returns 'shared' | 'copied' | 'failed'.
  Future<String> shareText(String text) async {
    if (await WebApis.shareText(text)) return 'shared';
    if (await WebApis.copyToClipboard(text)) return 'copied';
    return 'failed';
  }

  /// تحميل صورة كارت الإنجاز PNG.
  Future<void> downloadImage(List<int> pngBytes) async {
    final stamp = DateTime.now().toIso8601String().substring(0, 10);
    await WebApis.downloadFile(
        'tasbih-$stamp.png', pngBytes, 'image/png');
  }

  /// تحميل نسخة احتياطية JSON.
  /// ملاحظة: لازم الترميز UTF-8 (utf8.encode) — لا `codeUnits` أبداً:
  /// codeUnits وحدات UTF-16، والحرف العربي فيها أكبر من 255، فحشوه
  /// في بايتات كان بيقطع البايت العالي ويحوّل «سبحان الله» إلى
  /// "3(-'F 'DDG" (latin1/cp1256) في الملف.
  Future<void> downloadBackup(String json) async {
    final stamp = DateTime.now().toIso8601String().substring(0, 10);
    await WebApis.downloadFile(
        'tasbih-backup-$stamp.json', utf8.encode(json), 'application/json');
  }
}
