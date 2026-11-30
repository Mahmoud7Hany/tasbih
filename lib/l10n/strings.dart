// النصوص — عربي فقط (التطبيق عربي RTL بلغة واحدة).
// Arabic-only strings. No English anywhere in the UI.

class AppStrings {
  const AppStrings();

  String get appName => 'سبحة إلكترونية ذكية';
  String get appTagline => 'عداد أذكار هادئ يعمل أوفلاين';
  String get home => 'السبحة';
  String get stats => 'الإحصائيات';
  String get settings => 'الإعدادات';
  String get adhkar => 'الأذكار';
  String get manual => 'يدوي';
  String get auto => 'تلقائي';
  String get start => 'تشغيل';
  String get pause => 'إيقاف مؤقت';
  String get resume => 'استئناف';
  String get reset => 'إعادة ضبط';
  String get undo => 'تراجع';
  String get undo10 => 'تراجع 10';
  String get target => 'الهدف';
  String get openCount => 'عداد مفتوح';
  String get completed => 'ما شاء الله! اكتمل الهدف';
  String get completedBody => 'أكملت الذكر، تقبّل الله منك';
  String get intervalSeconds => 'الفاصل (ثوانٍ)';
  String get addDhikr => 'أضف ذكراً';
  String get editDhikr => 'تعديل الذكر';
  String get deleteDhikr => 'حذف الذكر';
  String get dhikrText => 'نص الذكر';
  String get save => 'حفظ';
  String get cancel => 'إلغاء';
  String get delete => 'حذف';
  String get today => 'اليوم';
  String get week => 'الأسبوع';
  String get month => 'الشهر';
  String get dailyGoal => 'الهدف اليومي';
  String get streak => 'أيام متتالية';
  String get sessions => 'سجل الجلسات';
  String get noSessionsYet => 'لا توجد جلسات بعد، ابدأ التسبيح!';
  String get morningAdhkar => 'أذكار الصباح';
  String get eveningAdhkar => 'أذكار المساء';
  String get sequentialSession => 'جلسة متسلسلة';
  String get singleDhikr => 'ذكر واحد';
  String get installApp => 'ثبّت التطبيق';
  String get installHelp => 'كيف تثبّت التطبيق؟';
  String get shareAchievement => 'شارك إنجازك';
  String get shareAsText => 'مشاركة كنص';
  String get shareAsImage => 'مشاركة كصورة';
  String get downloadImage => 'تحميل الصورة';
  String get exportBackup => 'تصدير نسخة احتياطية';
  String get importBackup => 'استيراد نسخة احتياطية';
  String get clearData => 'مسح كل البيانات';
  String get about => 'حول التطبيق';
  String get appearance => 'المظهر';
  String get soundVibration => 'الصوت والاهتزاز';
  String get autoCount => 'العد التلقائي';
  String get goals => 'الأهداف';
  String get reminders => 'التذكيرات';
  String get languageFont => 'الخط والأرقام';
  String get data => 'البيانات';
  String get lightMode => 'نهاري';
  String get darkMode => 'ليلي';
  String get systemMode => 'حسب النظام';
  String get arabicDigits => 'أرقام عربية (٣٣)';
  String get keepScreenOn => 'إبقاء الشاشة مضاءة أثناء الجلسة';
  String get resumeSessionTitle => 'تكمل من حيث وقفت؟';
  String get continueBtn => 'كمّل';
  String get startOver => 'ابدأ من جديد';
  String get caughtUp => 'كمّلت تسبيحات أثناء غيابك';
  String get notificationTitle => 'وقت الذكر';
  String get notificationBody => 'تعالى سبّح شوية، دقيقة واحدة تفرق';
  String get notificationAskTitle => 'تذكير لطيف؟';
  String get notificationAskBody =>
      'نقدر نفكّرك بأذكار الصباح والمساء مرة في اليوم. لو رفضت، التطبيق هيفضل شغال عادي من غير أي مشكلة.';
  String get askLater => 'بعدين';
  String get allow => 'اسمح';
  String get updateAvailable => 'يوجد تحديث جديد للتطبيق';
  String get reload => 'تحديث الصفحة';
  String get later => 'لاحقاً';

  /// شرح صريح لحدود نسخة الويب في الخلفية — يُعرض في الإعدادات والمساعدة.
  String get backgroundLimitsTitle => 'العدّ التلقائي في الخلفية (نسخة الويب)';
  String get backgroundLimitsBody =>
      'في نسخة الويب، المتصفح بيجمّد المؤقت لما التبويب يتقفل أو يروح للخلفية، فالعدّاد مش بيشتغل لحظياً والمتصفح مقفول. اللي بنعمله بدل كده: لما ترجع بنحسب التسبيحات اللي كان المفروض تحصل من وقت الغياب ونكمّلها لك. الإشعار الثابت والعدّ الحقيقي في الخلفية بيحتاج نسخة من التطبيق خارج المتصفح.';

  String get versionLabel => 'الإصدار';
  String get offlineNote =>
      'يعمل أوفلاين بالكامل، كل بياناتك على جهازك فقط، بدون حساب وبدون إنترنت.';
  String get privacyNote =>
      'البيانات على جهازك بس، مفيش حساب ومفيش سيرفر.';
  String get installSection => 'التثبيت';
  String get onboardingTitle => 'أهلاً بك في السبحة';
  String get skip => 'تخطي';
  String get next => 'التالي';
  String get startNow => 'ابدأ';
}
