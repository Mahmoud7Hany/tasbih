// واجهات المتصفح — Browser APIs (conditional import).
// النسخة الحقيقية في web_apis_web.dart (dart:html) والبديلة في
// web_apis_stub.dart (خارج الويب: كل شيء يرجع "غير مدعوم" بهدوء).
// Web-only code lives ONLY here, never in main or screens.
export 'web_apis_stub.dart'
    if (dart.library.html) 'web_apis_web.dart';
