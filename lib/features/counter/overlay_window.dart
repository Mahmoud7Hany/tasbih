// واجهة النافذة العائمة — تعمل في محرك Flutter منفصل (overlayMain).
// عدد ضخم وزر +1 كبير حقيقي قابل للمس، مع ذكر الحالي وزر تشغيل/
// إيقاف التلقائي وزر إغلاق وسحب وتغيير حجم.
// تستقبل الحالة من التطبيق عبر MethodChannel 'tasbih/overlay_window'
// (المضيف الأصلي TasbihOverlayHost)، وترسل أفعالها عبر نفس القناة.
// لا flutter_overlay_window هنا — انظر TasbihOverlayHost.kt لسبب
// الاستبدال (رسائل الإضافة كانت ترجع للنافذة نفسها ولا تصل للتطبيق).
//
// التخطيط كسري بالكامل — علاج الـ overflow نهائياً:
// كل الأبناء Expanded بنسب من ارتفاع النافذة الفعلي (LayoutBuilder
// ضمني)، والنصوص داخل FittedBox (تصغير فقط)، وتكبير خط النظام
// مقيّد بـ 1.0 هنا، فلا يفيض المحتوى أبداً مهما كان مقاس النافذة
// (صغير/متوسط/كبير) أو شاشة الجهاز.
// قاعدة صارمة: مفيش -1 هنا — لا زر إنقاص ولا تراجع.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/logic/mini_counter_logic.dart';
import '../../core/utils/arabic_numbers.dart';

/// حالة النافذة المعروضة (تأتي من التطبيق الرئيسي عبر القناة).
class OverlayWindowState {
  final int count;
  final String countText;
  final String dhikrText;
  final bool autoRunning;
  final bool autoPaused;
  final int goal;
  final bool useArabicDigits;
  final MiniPipSize size;
  final Color primary;
  final Color container;
  final Color onContainer;
  final Color surface;

  const OverlayWindowState({
    this.count = 0,
    this.countText = '٠',
    this.dhikrText = 'سبحان الله',
    this.autoRunning = false,
    this.autoPaused = false,
    this.goal = 0,
    this.useArabicDigits = true,
    this.size = MiniPipSize.large,
    this.primary = const Color(0xFF0E7C5B),
    this.container = const Color(0xFFD8EFE6),
    this.onContainer = const Color(0xFF0E3B2E),
    this.surface = const Color(0xFFFFFFFF),
  });

  static Color _color(dynamic v, Color fallback) {
    if (v is int) return Color(v);
    if (v is num) return Color(v.toInt());
    return fallback;
  }

  factory OverlayWindowState.fromMap(Map<String, dynamic> map) {
    MiniPipSize size = MiniPipSize.large;
    final sizeName = '${map['pipSize'] ?? ''}';
    for (final s in MiniPipSize.values) {
      if (s.name == sizeName) {
        size = s;
        break;
      }
    }
    return OverlayWindowState(
      count: (map['count'] as num?)?.toInt() ?? 0,
      countText: '${map['countText'] ?? '٠'}',
      dhikrText: '${map['dhikrText'] ?? 'سبحان الله'}',
      autoRunning: map['autoRunning'] == true,
      autoPaused: map['autoPaused'] == true,
      goal: (map['goal'] as num?)?.toInt() ?? 0,
      useArabicDigits: map['useArabicDigits'] != false,
      size: size,
      primary: _color(map['primary'], const Color(0xFF0E7C5B)),
      container: _color(map['container'], const Color(0xFFD8EFE6)),
      onContainer: _color(map['onContainer'], const Color(0xFF0E3B2E)),
      surface: _color(map['surface'], const Color(0xFFFFFFFF)),
    );
  }

  OverlayWindowState copyWith({int? count, String? countText}) =>
      OverlayWindowState(
        count: count ?? this.count,
        countText: countText ?? this.countText,
        dhikrText: dhikrText,
        autoRunning: autoRunning,
        autoPaused: autoPaused,
        goal: goal,
        useArabicDigits: useArabicDigits,
        size: size,
        primary: primary,
        container: container,
        onContainer: onContainer,
        surface: surface,
      );
}

/// واجهة النافذة العائمة النقية (بلا قنوات — قابلة للاختبار بالودجت).
/// كل الأبناء Expanded بنسب ثابتة من الارتفاع المتاح؛ لا ارتفاعات
/// ثابتة بالبكسل إلا شريط الأدوات العلوي (48dp — يساوي هدف اللمس
/// نفسه)، وكل نص داخل FittedBox فيصغَّر بدل أن يفيض.
class OverlayWindowView extends StatelessWidget {
  final OverlayWindowState state;
  final VoidCallback onTap;
  final VoidCallback onClose;
  final VoidCallback onAutoToggle;
  final ValueChanged<MiniPipSize> onSizeSelected;
  final ValueChanged<Offset> onDrag;

  const OverlayWindowView({
    super.key,
    required this.state,
    required this.onTap,
    required this.onClose,
    required this.onAutoToggle,
    required this.onSizeSelected,
    required this.onDrag,
  });

  @override
  Widget build(BuildContext context) {
    final s = state;
    return MediaQuery.withClampedTextScaling(
      minScaleFactor: 0.8,
      maxScaleFactor: 1.0,
      child: Container(
        decoration: BoxDecoration(
          color: s.surface,
          border: Border.all(color: s.primary.withOpacity(0.5)),
          borderRadius: BorderRadius.circular(16),
        ),
        padding: const EdgeInsets.fromLTRB(10, 4, 10, 6),
        child: Column(
          children: [
            // شريط علوي ثابت 48dp: إغلاق (يمين) + سحب (الوسط) + أحجام.
            SizedBox(
              height: 48,
              child: Row(
                children: [
                  // زر إغلاق حقيقي 48×48 — يقفل النافذة عبر القناة،
                  // والمضيف يغلقها فوراً ويحفظ المفتاح مقفولاً.
                  SizedBox(
                    width: 48,
                    height: 48,
                    child: IconButton(
                      key: const Key('overlay-close'),
                      onPressed: onClose,
                      icon: const Icon(Icons.close),
                      iconSize: 28,
                      padding: EdgeInsets.zero,
                      tooltip: 'إغلاق النافذة',
                      color: s.onContainer,
                    ),
                  ),
                  // منطقة السحب: تملأ المسافة بين الإغلاق والأحجام.
                  // السحب هنا (وليس على زر +1) يحرّك النافذة.
                  Expanded(
                    child: GestureDetector(
                      key: const Key('overlay-drag'),
                      behavior: HitTestBehavior.opaque,
                      onPanUpdate: (details) => onDrag(details.delta),
                      child: Center(
                        child: Icon(
                          Icons.drag_handle,
                          color: s.onContainer.withOpacity(0.5),
                        ),
                      ),
                    ),
                  ),
                  _SizeChip(
                    label: 'ص',
                    size: MiniPipSize.small,
                    selected: s.size == MiniPipSize.small,
                    onSelected: onSizeSelected,
                    primary: s.primary,
                    onContainer: s.onContainer,
                  ),
                  _SizeChip(
                    label: 'م',
                    size: MiniPipSize.medium,
                    selected: s.size == MiniPipSize.medium,
                    onSelected: onSizeSelected,
                    primary: s.primary,
                    onContainer: s.onContainer,
                  ),
                  _SizeChip(
                    label: 'ك',
                    size: MiniPipSize.large,
                    selected: s.size == MiniPipSize.large,
                    onSelected: onSizeSelected,
                    primary: s.primary,
                    onContainer: s.onContainer,
                  ),
                ],
              ),
            ),
            // الذكر الحالي.
            Expanded(
              flex: 2,
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    s.dhikrText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: s.onContainer,
                    ),
                  ),
                ),
              ),
            ),
            // العدد — يملأ خانته (الخط الأساسي 96 ويُصغَّر عند الحاجة).
            Expanded(
              flex: 6,
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    s.countText,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 96,
                      fontWeight: FontWeight.w800,
                      color: s.primary,
                      height: 1.0,
                    ),
                  ),
                ),
              ),
            ),
            // التقدم نحو الهدف (لو هدف محدد).
            if (s.goal > 0)
              Expanded(
                flex: 2,
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 180,
                          height: 6,
                          child: LinearProgressIndicator(
                            value: s.goal == 0
                                ? 0
                                : (s.count / s.goal).clamp(0.0, 1.0),
                            backgroundColor: s.onContainer.withOpacity(0.25),
                            valueColor: AlwaysStoppedAnimation<Color>(
                              s.primary,
                            ),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${formatCount(s.count, useArabicDigits: s.useArabicDigits)} / ${formatCount(s.goal, useArabicDigits: s.useArabicDigits)}',
                          style: TextStyle(
                            fontSize: 12,
                            color: s.onContainer.withOpacity(0.8),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            // زر +1 الكبير — قطره أصغر بُعد في خانته، فلا يفيض أبداً.
            Expanded(
              flex: 6,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final d = constraints.maxWidth < constraints.maxHeight
                      ? constraints.maxWidth
                      : constraints.maxHeight;
                  return Center(
                    child: SizedBox(
                      width: d,
                      height: d,
                      child: ElevatedButton(
                        key: const Key('overlay-plus-one'),
                        onPressed: onTap,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: s.primary,
                          foregroundColor: Colors.white,
                          padding: EdgeInsets.zero,
                          shape: const CircleBorder(),
                          elevation: 2,
                        ),
                        child: Text(
                          '+1',
                          style: TextStyle(
                            fontSize: d * 0.32,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            // تبديل التلقائي.
            Expanded(
              flex: 2,
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: TextButton(
                    onPressed: onAutoToggle,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 2,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      foregroundColor: s.onContainer,
                    ),
                    child: Text(
                      s.autoRunning
                          ? 'إيقاف مؤقت'
                          : (s.autoPaused ? 'استئناف' : 'تشغيل التلقائي'),
                      style: const TextStyle(fontSize: 15),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// زر حجم صغير (ص/م/ك) في الشريط العلوي.
class _SizeChip extends StatelessWidget {
  final String label;
  final MiniPipSize size;
  final bool selected;
  final ValueChanged<MiniPipSize> onSelected;
  final Color primary;
  final Color onContainer;

  const _SizeChip({
    required this.label,
    required this.size,
    required this.selected,
    required this.onSelected,
    required this.primary,
    required this.onContainer,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 4),
      child: InkWell(
        key: Key('overlay-size-${size.name}'),
        onTap: () => onSelected(size),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 9),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? primary : primary.withOpacity(0.12),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: selected ? Colors.white : onContainer,
            ),
          ),
        ),
      ),
    );
  }
}

/// واجهة النافذة العاملة (محرك منفصل؛ بلا متحكم ولا تخزين مباشر).
/// تتصل بالمضيف الأصلي عبر MethodChannel 'tasbih/overlay_window':
/// تسجّل نفسها (registerOverlay) ثم تطلب الحالة الحالية (ready)،
/// وبعدها تصلها التحديثات بدفع 'state'.
class OverlayWindowApp extends StatefulWidget {
  const OverlayWindowApp({super.key});

  @override
  State<OverlayWindowApp> createState() => _OverlayWindowAppState();
}

class _OverlayWindowAppState extends State<OverlayWindowApp> {
  static const MethodChannel _channel =
      MethodChannel('tasbih/overlay_window');

  OverlayWindowState _state = const OverlayWindowState();

  @override
  void initState() {
    super.initState();
    _channel.setMethodCallHandler(_onMethodCall);
    _init();
  }

  Future<void> _init() async {
    try {
      await _channel.invokeMethod('registerOverlay');
      final raw = await _channel.invokeMethod<Map>('ready');
      if (raw != null && mounted) {
        setState(
          () => _state =
              OverlayWindowState.fromMap(Map<String, dynamic>.from(raw)),
        );
      }
    } catch (_) {
      // بلا مضيف (اختبارات/تشغيل مستقل): تبقى الحالة الافتراضية.
    }
  }

  Future<dynamic> _onMethodCall(MethodCall call) async {
    if (call.method == 'state' && call.arguments is Map) {
      if (mounted) {
        setState(
          () => _state = OverlayWindowState.fromMap(
            Map<String, dynamic>.from(call.arguments as Map),
          ),
        );
      }
    }
    return null;
  }

  Future<void> _invoke(String method, [Map<String, dynamic>? args]) async {
    try {
      await _channel.invokeMethod(method, args);
    } catch (_) {
      // المضيف غائب — لا شيء نفعله من النافذة.
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: _state.surface,
          body: OverlayWindowView(
            state: _state,
            onTap: () {
              // تحديث متفائل فوري + إرسال الفعل للتطبيق الرئيسي.
              final next = _state.count + 1;
              setState(
                () => _state = _state.copyWith(
                  count: next,
                  countText: formatCount(
                    next,
                    useArabicDigits: _state.useArabicDigits,
                  ),
                ),
              );
              _invoke('tap');
            },
            onClose: () => _invoke('close'),
            onAutoToggle: () => _invoke('autoToggle'),
            onSizeSelected: (size) {
              final density = MediaQuery.of(context).devicePixelRatio;
              final px = overlaySizePx(size, density);
              _invoke('resize', {
                'size': size.name,
                'widthPx': px.width,
                'heightPx': px.height,
              });
            },
            onDrag: (delta) => _invoke('drag', {
              'dx': delta.dx,
              'dy': delta.dy,
            }),
          ),
        ),
      ),
    );
  }
}
