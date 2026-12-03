// نقطة الدخول — App entry point.
// عربي RTL فقط، بدون تسجيل دخول وبدون سيرفر. كل شيء محلي أوفلاين.
// معالجة أخطاء عامة + شاشة ودية بدل الشاشة الحمراء.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'core/errors/error_handler.dart';
import 'core/theme/app_theme.dart';
import 'data/models/settings.dart';
import 'data/services/mini_counter_service.dart';
import 'data/services/share_service.dart';
import 'data/services/sound_service.dart';
import 'data/services/storage_service.dart';
import 'data/services/vibration_service.dart';
import 'data/services/wake_lock_service.dart';
import 'data/services/web_apis.dart';
import 'features/counter/counter_controller.dart';
import 'features/counter/counter_screen.dart';
import 'features/counter/mini_bubble.dart';
import 'features/counter/overlay_window.dart';
import 'features/settings/onboarding_screen.dart';
import 'features/settings/settings_screen.dart';
import 'features/stats/stats_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  installErrorHandlers();

  // أي خطأ في بناء واجهة يظهر شاشة ودية بزر إعادة المحاولة، لا شاشة حمراء.
  ErrorWidget.builder = (FlutterErrorDetails details) {
    ErrorLog.record(details.exception, details.stack);
    return const FriendlyErrorScreen(
      message: 'حصلت مشكلة بسيطة في عرض هذه الشاشة.',
      onRetry: WebApis.reloadApp,
    );
  };

  WebApis.ensureInitialized();

  final storage = await StorageService.init();
  ErrorLog.loadSaved(storage.loadErrors());
  ErrorLog.onNewEntry = (entry) {
    // حفظ سجل الأخطاء محلياً (بدون انتظار).
    storage.saveErrors(ErrorLog.entries);
  };

  const initialSettings = AppSettings();
  final sound = SoundService(initialSettings);
  final vibration = VibrationService(initialSettings);
  final wakeLock = WakeLockService(initialSettings);
  const share = ShareService();
  final mini = MiniCounterService();
  // على أندرويد الأصلي فقط: العداد العائم خدمة أمامية + overlay
  // (لا PiP). على الويب يبقى مسار PiP/الإشعار كما هو.
  if (!kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android) {
    mini.androidMode = true;
  }

  final controller = CounterController(
    storage: storage,
    sound: sound,
    vibration: vibration,
    wakeLock: wakeLock,
    share: share,
    mini: mini,
  );
  // أفعال العداد المصغر (نافذة PiP / إشعار / Media Session) تعود للمتحكم.
  mini.onAction = controller.handleMiniAction;
  // إغلاق النافذة من الخارج (زر X / سحب الإشعار): المفتاح يرجع مقفولاً.
  mini.onExternalClose =
      () => unawaited(controller.handleMiniExternalClose());
  // تغيير الحجم من داخل النافذة العائمة نفسها (ص/م/ك): يُحفظ في
  // الإعدادات ليبقى متسقاً مع شاشة الإعدادات.
  mini.onOverlaySizeChanged = (size) {
    unawaited(
      controller.updateSettings(
        controller.settings.copyWith(miniPipSize: size),
      ),
    );
  };
  // تهيئة الخدمة الأمامية (أندرويد فقط؛ على الويب ترجع فوراً).
  await mini.android.init();
  await controller.load();

  // الرجوع من الخلفية (visibilitychange) -> back-fill فوراً.
  WebApis.onVisibilityReturn = () {
    controller.onForeground();
  };

  await runAppGuarded(MyApp(controller: controller));
}

/// نقطة دخول النافذة العائمة (محرك Flutter منفصل).
/// يبحث عنها المضيف الأصلي (TasbihOverlayHost) بالاسم «overlayMain».
@pragma('vm:entry-point')
void overlayMain() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const OverlayWindowApp());
}

class MyApp extends StatelessWidget {
  final CounterController controller;
  const MyApp({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<CounterController>.value(
      value: controller,
      child: Consumer<CounterController>(
        builder: (context, ctrl, _) {
          final settings = ctrl.settings;
          final themeMode = settings.themeMode == ThemeModeChoice.system
              ? ThemeMode.system
              : settings.themeMode == ThemeModeChoice.dark
                  ? ThemeMode.dark
                  : ThemeMode.light;
          return MaterialApp(
            title: 'سبحة إلكترونية ذكية',
            debugShowCheckedModeBanner: false,
            locale: const Locale('ar'),
            supportedLocales: const [Locale('ar')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: AppTheme.build(
              settings.copyWith(themeMode: ThemeModeChoice.light),
              Brightness.light,
            ),
            darkTheme: AppTheme.build(
              settings.copyWith(themeMode: ThemeModeChoice.dark),
              Brightness.dark,
            ),
            themeMode: themeMode,
            builder: (context, child) {
              // فرض RTL دائماً (التطبيق عربي فقط).
              return Directionality(
                textDirection: TextDirection.rtl,
                child: child ?? const SizedBox.shrink(),
              );
            },
            home: ctrl.settings.onboardingSeen
                ? const HomeShell()
                : OnboardingScreen(
                    onDone: () {
                      ctrl.updateSettings(
                          ctrl.settings.copyWith(onboardingSeen: true));
                    },
                  ),
          );
        },
      ),
    );
  }
}

/// الهيكل الرئيسي: تنقل سفلي بين السبحة والإحصائيات والإعدادات.
/// معامل البدء ?tab=stats من اختصارات الـ manifest يفتح التبويب الصحيح.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final tab = Uri.base.queryParameters['tab'];
    if (tab == 'stats') {
      _index = 1;
    } else if (tab == 'settings') {
      _index = 2;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = context.read<CounterController>();
    if (state == AppLifecycleState.resumed) {
      // الرجوع للمقدمة: back-fill فوراً من ساعة الحائط.
      controller.onForeground();
    } else if (state == AppLifecycleState.paused) {
      // الذهاب للخلفية (أندرويد): سلّم العد للخدمة الأمامية.
      controller.onBackground();
    }
  }

  @override
  Widget build(BuildContext context) {
    const pages = [
      CounterScreen(),
      StatsScreen(),
      SettingsScreen(),
    ];
    // البالون العائم فوق كل التبويبات (Stack فوق الـ Scaffold).
    final bubbleEnabled =
        context.watch<CounterController>().settings.bubbleEnabled;
    return Stack(
      children: [
        Scaffold(
          body: IndexedStack(index: _index, children: pages),
          bottomNavigationBar: Semantics(
            label: 'التنقل الرئيسي',
            child: NavigationBar(
              selectedIndex: _index,
              onDestinationSelected: (i) => setState(() => _index = i),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.fingerprint),
                  label: 'السبحة',
                ),
                NavigationDestination(
                  icon: Icon(Icons.bar_chart),
                  label: 'الإحصائيات',
                ),
                NavigationDestination(
                  icon: Icon(Icons.settings),
                  label: 'الإعدادات',
                ),
              ],
            ),
          ),
        ),
        if (bubbleEnabled) const MiniBubble(),
      ],
    );
  }
}
