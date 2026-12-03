'use strict';
const MANIFEST = 'flutter-app-manifest';
const TEMP = 'flutter-temp-cache';
const CACHE_NAME = 'flutter-app-cache';

const RESOURCES = {"canvaskit/skwasm.worker.js": "89990e8c92bcb123999aa81f7e203b1c",
"canvaskit/skwasm.js.symbols": "262f4827a1317abb59d71d6c587a93e2",
"canvaskit/skwasm.wasm": "9f0c0c02b82a910d12ce0543ec130e60",
"canvaskit/chromium/canvaskit.wasm": "b1ac05b29c127d86df4bcfbf50dd902a",
"canvaskit/chromium/canvaskit.js": "671c6b4f8fcc199dcc551c7bb125f239",
"canvaskit/chromium/canvaskit.js.symbols": "a012ed99ccba193cf96bb2643003f6fc",
"canvaskit/canvaskit.wasm": "1f237a213d7370cf95f443d896176460",
"canvaskit/canvaskit.js": "66177750aff65a66cb07bb44b8c6422b",
"canvaskit/canvaskit.js.symbols": "48c83a2ce573d9692e8d970e288d75f7",
"canvaskit/skwasm.js": "694fda5704053957c2594de355805228",
"flutter.js": "f393d3c16b631f36852323de8e583132",
"flutter_bootstrap.js": "3fd54f52f2dbddca9de637676baf07e3",
"index.html": "81f68acd91fc3f2c59204062eaacdc70",
"/": "81f68acd91fc3f2c59204062eaacdc70",
"main.dart.js": "dc792addc1b9f964733f3e41563c19b4",
"version.json": "f6f2872eef5f0e85ab0cd1159df6c9d6",
"assets/assets/fonts/NotoNaskhArabic-Regular.ttf": "ad3d01148a936df63dd38195d7963694",
"assets/assets/fonts/NotoNaskhArabic-Bold.ttf": "62b087766826127c8931bfaa2c1ea70d",
"assets/assets/fonts/NotoSansArabic-Regular.ttf": "3621f989c6af1564410f43568a752f10",
"assets/assets/fonts/NotoSansArabic-Bold.ttf": "a9bbeefc82cedd91af2aedfd6ad4f38f",
"assets/assets/fonts/DejaVuSans.ttf": "18756952572508cb0948b3a884128a0f",
"assets/assets/fonts/DejaVuSans-Bold.ttf": "8fa78d2221201107e6494d67d83123c2",
"assets/assets/fonts/Roboto-Regular.ttf": "86da78cb59576328483a11c6ef74bc2b",
"assets/assets/fonts/Roboto-Bold.ttf": "dff90a732eb2770d7ceb0af40a87485a",
"assets/packages/cupertino_icons/assets/CupertinoIcons.ttf": "b93248a553f9e8bc17f1065929d5934b",
"assets/fonts/MaterialIcons-Regular.otf": "e7069dfd19b331be16bed984668fe080",
"assets/shaders/ink_sparkle.frag": "ecc85a2e95f5e9f53123dcaf8cb9b6ce",
"assets/AssetManifest.json": "8c1d83cc756a0f5c4093804f1ececce0",
"assets/AssetManifest.bin": "e60ccd40df3f72f5f9f7d7a370aeed70",
"assets/FontManifest.json": "91aa2d0adde10926eb07ba733d1ccbbd",
"assets/NOTICES": "59294fc61b652f2527fbb0928bbb2053",
"assets/AssetManifest.bin.json": "09ddbb6f51137d8367ef675539799938",
"favicon.png": "31386787797d01abbf02992cb43820a0",
"icons/Icon-maskable-512.png": "8e74670a821f7d66b63a1f7d76f5f4bf",
"icons/Icon-512.png": "18f9a6c0a6c066eb6ac9177e576e5204",
"icons/Icon-maskable-192.png": "bca3bd3caf139c76cc30caf37758a997",
"icons/Icon-192.png": "2b3517349daebbfe99bd74dc1eccf3ce",
"manifest.json": "e1ad06bc32e97fd629771494e4083cb7"};
// The application shell files that are downloaded before a service worker can
// start.
const CORE = ["main.dart.js",
"index.html",
"flutter_bootstrap.js",
"assets/AssetManifest.bin.json",
"assets/FontManifest.json"];

// During install, the TEMP cache is populated with the application shell files.
self.addEventListener("install", (event) => {
  self.skipWaiting();
  return event.waitUntil(
    caches.open(TEMP).then((cache) => {
      return cache.addAll(
        CORE.map((value) => new Request(value, {'cache': 'reload'})));
    })
  );
});
// During activate, the cache is populated with the temp files downloaded in
// install. If this service worker is upgrading from one with a saved
// MANIFEST, then use this to retain unchanged resource files.
self.addEventListener("activate", function(event) {
  return event.waitUntil(async function() {
    try {
      var contentCache = await caches.open(CACHE_NAME);
      var tempCache = await caches.open(TEMP);
      var manifestCache = await caches.open(MANIFEST);
      var manifest = await manifestCache.match('manifest');
      // When there is no prior manifest, clear the entire cache.
      if (!manifest) {
        await caches.delete(CACHE_NAME);
        contentCache = await caches.open(CACHE_NAME);
        for (var request of await tempCache.keys()) {
          var response = await tempCache.match(request);
          await contentCache.put(request, response);
        }
        await caches.delete(TEMP);
        // Save the manifest to make future upgrades efficient.
        await manifestCache.put('manifest', new Response(JSON.stringify(RESOURCES)));
        // Claim client to enable caching on first launch
        self.clients.claim();
        return;
      }
      var oldManifest = await manifest.json();
      var origin = self.location.origin;
      for (var request of await contentCache.keys()) {
        var key = request.url.substring(origin.length + 1);
        if (key == "") {
          key = "/";
        }
        // If a resource from the old manifest is not in the new cache, or if
        // the MD5 sum has changed, delete it. Otherwise the resource is left
        // in the cache and can be reused by the new service worker.
        if (!RESOURCES[key] || RESOURCES[key] != oldManifest[key]) {
          await contentCache.delete(request);
        }
      }
      // Populate the cache with the app shell TEMP files, potentially overwriting
      // cache files preserved above.
      for (var request of await tempCache.keys()) {
        var response = await tempCache.match(request);
        await contentCache.put(request, response);
      }
      await caches.delete(TEMP);
      // Save the manifest to make future upgrades efficient.
      await manifestCache.put('manifest', new Response(JSON.stringify(RESOURCES)));
      // Claim client to enable caching on first launch
      self.clients.claim();
      return;
    } catch (err) {
      // On an unhandled exception the state of the cache cannot be guaranteed.
      console.error('Failed to upgrade service worker: ' + err);
      await caches.delete(CACHE_NAME);
      await caches.delete(TEMP);
      await caches.delete(MANIFEST);
    }
  }());
});
// The fetch handler redirects requests for RESOURCE files to the service
// worker cache.
self.addEventListener("fetch", (event) => {
  if (event.request.method !== 'GET') {
    return;
  }
  var origin = self.location.origin;
  var key = event.request.url.substring(origin.length + 1);
  // [tasbih v2] تجريد بادئة نطاق الـ SW (مثلاً "tasbih/") من المفتاح حتى
  // يطابق مفاتيح RESOURCES النسبية تحت أي base-href (جذر أو فرعي).
  var scopePrefix = self.location.pathname.substring(0, self.location.pathname.lastIndexOf('/') + 1).substring(1);
  if (scopePrefix && key.startsWith(scopePrefix)) {
    key = key.substring(scopePrefix.length);
  }
  if (key == scopePrefix.replace(/\/$/, '')) {
    key = '';
  }
  // [tasbih v2] تجريد الاستعلام (مثلاً "?tab=stats") من المفتاح: التنقل
  // إلى جذر النطاق بأي استعلام يُعامل كمفتاح "" ثم "/" (index.html)،
  // وإلا وقع الطلب للشبكة وفشل أوفلاين بـ ERR_INTERNET_DISCONNECTED.
  if (key.indexOf('?') != -1) {
    key = key.split('?')[0];
  }
  // Redirect URLs to the index.html
  if (key.indexOf('?v=') != -1) {
    key = key.split('?v=')[0];
  }
  if (event.request.url == origin || event.request.url.startsWith(origin + '/#') || key == '') {
    key = '/';
  }
  // If the URL is not the RESOURCE list then return to signal that the
  // browser should take over.
  if (!RESOURCES[key]) {
    return;
  }
  // If the URL is the index.html, perform an online-first request.
  if (key == '/') {
    return onlineFirst(event);
  }
  event.respondWith(caches.open(CACHE_NAME)
    .then((cache) =>  {
      return cache.match(event.request).then((response) => {
        // Either respond with the cached resource, or perform a fetch and
        // lazily populate the cache only if the resource was successfully fetched.
        return response || fetch(event.request).then((response) => {
          if (response && Boolean(response.ok)) {
            cache.put(event.request, response.clone());
          }
          return response;
        });
      })
    })
  );
});
self.addEventListener('message', (event) => {
  // SkipWaiting can be used to immediately activate a waiting service worker.
  // This will also require a page refresh triggered by the main worker.
  if (event.data === 'skipWaiting') {
    self.skipWaiting();
    return;
  }
  if (event.data === 'downloadOffline') {
    downloadOffline();
    return;
  }
});
// Download offline will check the RESOURCES for all files not in the cache
// and populate them.
async function downloadOffline() {
  var resources = [];
  var contentCache = await caches.open(CACHE_NAME);
  var currentContent = {};
  for (var request of await contentCache.keys()) {
    var key = request.url.substring(origin.length + 1);
    if (key == "") {
      key = "/";
    }
    currentContent[key] = true;
  }
  for (var resourceKey of Object.keys(RESOURCES)) {
    if (!currentContent[resourceKey]) {
      resources.push(resourceKey);
    }
  }
  return contentCache.addAll(resources);
}
// Attempt to download the resource online before falling back to
// the offline cache.
function onlineFirst(event) {
  return event.respondWith(
    fetch(event.request).then((response) => {
      return caches.open(CACHE_NAME).then((cache) => {
        cache.put(event.request, response.clone());
        return response;
      });
    }).catch((error) => {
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
    })
  );
}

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
