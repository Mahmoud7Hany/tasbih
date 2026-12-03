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

# --- [tasbih-mini v3] العداد المصغر: إشعار ثابت احتياطي بأزرار +1 وتشغيل/إيقاف.
# يعمل فقط عندما يكون وضع الإشعار هو النشط؛ لا تذكيرات ولا جدولة.
# يُلحق في نهاية الملف مرة واحدة (idempotent عبر العلامة).
MINI_MARKER = "[tasbih-mini v3]"
MINI_BLOCK = """
/* [tasbih-mini v3] العداد المصغر: إشعار ثابت احتياطي بأزرار +1 وتشغيل/إيقاف.
   يعمل فقط عندما يكون وضع الإشعار هو النشط؛ لا تذكيرات ولا جدولة. */
(function () {
  var MINI_DB = 'tasbih-mini';
  var MINI_STORE = 'state';
  var MINI_TAG = 'tasbih-mini';
  // علم يكتم حدث notificationclose الناتج عن إغلاق برمجي (نقرة زر
  // تعيد الإظهار، أو نقرة جسم تفتح التطبيق) حتى لا يطفي المفتاح خطأً.
  var miniReopening = false;

  function formatMiniCount(n, arabic) {
    var s = String(n);
    if (arabic === false) return s;
    return s.replace(/[0-9]/g, function (d) { return '٠١٢٣٤٥٦٧٨٩'[Number(d)]; });
  }

  function openDb() {
    return new Promise(function (resolve, reject) {
      var req = indexedDB.open(MINI_DB, 1);
      req.onupgradeneeded = function (e) {
        var db = e.target.result;
        if (!db.objectStoreNames.contains(MINI_STORE)) {
          db.createObjectStore(MINI_STORE);
        }
      };
      req.onsuccess = function (e) { resolve(e.target.result); };
      req.onerror = function () { reject(req.error); };
    });
  }

  function getState() {
    return openDb().then(function (db) {
      return new Promise(function (resolve, reject) {
        var tx = db.transaction(MINI_STORE, 'readonly');
        var req = tx.objectStore(MINI_STORE).get('current');
        req.onsuccess = function () {
          var value = req.result;
          db.close();
          if (typeof value !== 'string' || !value) { resolve(null); return; }
          try { resolve(JSON.parse(value)); } catch (e) { resolve(null); }
        };
        req.onerror = function () { db.close(); reject(req.error); };
      });
    });
  }

  function putState(s) {
    return openDb().then(function (db) {
      return new Promise(function (resolve, reject) {
        var tx = db.transaction(MINI_STORE, 'readwrite');
        tx.objectStore(MINI_STORE).put(JSON.stringify(s), 'current');
        tx.oncomplete = function () { db.close(); resolve(); };
        tx.onerror = function () { db.close(); reject(tx.error); };
      });
    });
  }

  function showMini(s) {
    var title = s.dhikrText || 'سبحة إلكترونية ذكية';
    var body = 'العدد: ' + formatMiniCount(s.count || 0, s.useArabicDigits) +
      (s.autoRunning ? ' • تلقائي يعمل' : '');
    return self.registration.showNotification(title, {
      body: body,
      tag: MINI_TAG,
      requireInteraction: true,
      silent: true,
      actions: [
        { action: 'plus', title: '+١' },
        { action: 'toggle', title: s.autoRunning ? 'إيقاف التلقائي' : 'تشغيل التلقائي' }
      ],
      data: { count: s.count || 0 }
    });
  }

  self.addEventListener('message', function (event) {
    var data = event.data;
    if (!data || typeof data !== 'object') return;
    if (data.type === 'tasbih-mini-show') {
      event.waitUntil(putState(data).then(function () { return showMini(data); }));
    } else if (data.type === 'tasbih-mini-hide') {
      event.waitUntil(
        self.registration.getNotifications({ tag: MINI_TAG }).then(function (list) {
          list.forEach(function (n) { n.close(); });
        })
      );
    }
  });

  self.addEventListener('notificationclick', function (event) {
    if (!event.notification || event.notification.tag !== MINI_TAG) return;
    var action = event.action;
    // إغلاق برمجي من النقرة نفسها (يعيد الإظهار أو يفتح التطبيق):
    // اكتم حدث notificationclose التالي له، وإلا طفّى المفتاح خطأً.
    miniReopening = true;
    setTimeout(function () { miniReopening = false; }, 3000);
    event.notification.close();
    if (!action) {
      event.waitUntil(
        self.clients.matchAll({ type: 'window', includeUncontrolled: true }).then(function (list) {
          for (var i = 0; i < list.length; i++) {
            if ('focus' in list[i]) return list[i].focus();
          }
          return self.clients.openWindow('./');
        })
      );
      return;
    }
    event.waitUntil(
      getState().then(function (s) {
        if (!s) return;
        if (action === 'plus') {
          s.count = (s.count || 0) + 1;
        } else if (action === 'toggle') {
          s.autoRunning = !s.autoRunning;
        } else {
          return;
        }
        s.updatedAtMs = Date.now();
        return putState(s).then(function () {
          return Promise.all([
            showMini(s),
            self.clients.matchAll({ type: 'window', includeUncontrolled: true }).then(function (list) {
              list.forEach(function (c) {
                c.postMessage({
                  type: 'tasbih-mini-action',
                  action: action === 'plus' ? 'tap' : 'autoToggle'
                });
              });
            })
          ]).then(function () { miniReopening = false; });
        });
      })
    );
  });

  // سحب الإشعار من الشريط (إغلاق من المستخدم نفسه، لا من نقرة زر):
  // أبلغ الصفحة المفتوحة لتطفي مفتاح العائم. النقرات على الأزرار/الجسم
  // تُكتم عبر العلم أعلاه لأنها تغلق الإشعار برمجياً ثم تعيد إظهاره
  // أو تفتح التطبيق.
  self.addEventListener('notificationclose', function (event) {
    if (!event.notification || event.notification.tag !== MINI_TAG) return;
    if (miniReopening) return;
    event.waitUntil(
      self.clients.matchAll({ type: 'window', includeUncontrolled: true }).then(function (list) {
        list.forEach(function (c) {
          c.postMessage({ type: 'tasbih-mini-closed' });
        });
      })
    );
  });
})();
"""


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
    if MINI_MARKER not in text:
        text = text.rstrip() + "\n" + MINI_BLOCK
        changed = True
    if changed:
        SW.write_text(text, encoding="utf-8")
        print("patch_sw v3: تم ترقيع flutter_service_worker.js "
              "(مسار فرعي + أوفلاين + إشعار العداد المصغر)")
    else:
        print("patch_sw v3: الترقيع مطبّق بالفعل، لا تغيير")
    return 0


if __name__ == "__main__":
    sys.exit(main())
