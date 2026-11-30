#!/usr/bin/env python3
"""ترقيع flutter_service_worker.js بعد `flutter build web` ليعمل تحت مسار فرعي.

المشكلة: الـ SW المولّد من Flutter يحسب مفتاح المورد من الأصل فقط:
    key = url.substring(origin.length + 1)   # -> "tasbih/main.dart.js"
بينما مفاتيح RESOURCES نسبية بدون بادئة المسار ("main.dart.js")،
فلا يطابق أي طلب أبداً تحت --base-href /tasbih/، والكاش لا يعمل
أوفلاين، والتنقل أوفلاين يفشل بـ ERR_INTERNET_DISCONNECTED.

الترقيع: اشتقاق بادئة نطاق الـ SW من موقعه نفسه
(self.location.pathname)، وتجريدها من المفتاح قبل المطابقة.
يعمل لأي مسار (جذر أو فرعي)، ويُعاد تطبيقه بعد كل بناء لأنه
يعدّل ملفاً مولّداً:
    flutter build web --release --web-renderer html --base-href /tasbih/
    python3 tool/patch_sw.py
"""
import pathlib
import sys

SW = pathlib.Path(__file__).resolve().parent.parent / "build" / "web" / "flutter_service_worker.js"

OLD = """  var origin = self.location.origin;
  var key = event.request.url.substring(origin.length + 1);"""

NEW = """  var origin = self.location.origin;
  var key = event.request.url.substring(origin.length + 1);
  // [tasbih v2] تجريد بادئة نطاق الـ SW (مثلاً "tasbih/") من المفتاح حتى
  // يطابق مفاتيح RESOURCES النسبية تحت أي base-href (جذر أو فرعي).
  var scopePrefix = self.location.pathname.substring(0, self.location.pathname.lastIndexOf('/') + 1).substring(1);
  if (scopePrefix && key.startsWith(scopePrefix)) {
    key = key.substring(scopePrefix.length);
  }
  if (key == scopePrefix.replace(/\\/$/, '')) {
    key = '';
  }
  // [tasbih v2] تجريد الاستعلام (مثلاً "?tab=stats") من المفتاح: التنقل
  // إلى جذر النطاق بأي استعلام يُعامل كمفتاح "" ثم "/" (index.html)،
  // وإلا وقع الطلب للشبكة وفشل أوفلاين بـ ERR_INTERNET_DISCONNECTED.
  if (key.indexOf('?') != -1) {
    key = key.split('?')[0];
  }"""

OLD_ONLINE_FIRST = """    }).catch((error) => {
      return caches.open(CACHE_NAME).then((cache) => {
        return cache.match(event.request).then((response) => {
          if (response != null) {
            return response;
          }
          throw error;
        });
      });
    })"""

NEW_ONLINE_FIRST = """    }).catch((error) => {
      return caches.open(CACHE_NAME).then((cache) => {
        return cache.match(event.request).then((response) => {
          if (response != null) {
            return response;
          }
          // [tasbih] التنقل أوفلاين: طلب "/" مخزّن باسم "index.html"
          // (رابط مختلف)، فجرّب نسخة index.html المخزّنة قبل الاستسلام.
          return cache.match('index.html').then((indexResponse) => {
            if (indexResponse != null) {
              return indexResponse;
            }
            throw error;
          });
        });
      });
    })"""


def main() -> int:
    text = SW.read_text(encoding="utf-8")
    changed = False
    if "[tasbih]" not in text:
        if OLD not in text:
            print("patch_sw: لم أجد مقطع المفتاح المتوقع في SW، لم أعدّل شيئاً")
            return 1
        text = text.replace(OLD, NEW)
        changed = True
    if "cache.match('index.html')" not in text:
        if OLD_ONLINE_FIRST not in text:
            print("patch_sw: لم أجد مقطع onlineFirst المتوقع، لم أعدّل شيئاً")
            return 1
        text = text.replace(OLD_ONLINE_FIRST, NEW_ONLINE_FIRST)
        changed = True
    if changed:
        SW.write_text(text, encoding="utf-8")
        print("patch_sw: تم ترقيع flutter_service_worker.js للعمل تحت المسار الفرعي")
    else:
        print("patch_sw: الترقيع مطبّق بالفعل، لا تغيير")
    return 0


if __name__ == "__main__":
    sys.exit(main())
