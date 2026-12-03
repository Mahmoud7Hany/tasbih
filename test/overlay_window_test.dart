// اختبارات ودجت النافذة العائمة (OverlayWindowView النقية).
// تضخ الواجهة بالمقاسات الثلاثة (صغير/متوسط/كبير) + مقاس أصغر
// كحالة حدّية، وتؤكد عدم وجود overflow، وأن الأزرار (إغلاق/+1/
// أحجام) والسحب تستدعي ردّاتها الصحيحة.
// منطق Dart خالص — لا يتطلب جهازاً ولا المضيف الأصلي.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasbih_app/core/logic/mini_counter_logic.dart';
import 'package:tasbih_app/features/counter/overlay_window.dart';

void main() {
  OverlayWindowState state({
    int count = 5,
    int goal = 33,
    MiniPipSize size = MiniPipSize.large,
  }) =>
      OverlayWindowState(
        count: count,
        countText: '٥',
        dhikrText: 'سبحان الله',
        autoRunning: false,
        autoPaused: false,
        goal: goal,
        useArabicDigits: true,
        size: size,
      );

  Future<void> pumpView(
    WidgetTester tester,
    Size size,
    OverlayWindowState viewState, {
    VoidCallback? onTap,
    VoidCallback? onClose,
    VoidCallback? onAutoToggle,
    ValueChanged<MiniPipSize>? onSizeSelected,
    ValueChanged<Offset>? onDrag,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: size.width,
            height: size.height,
            child: OverlayWindowView(
              state: viewState,
              onTap: onTap ?? () {},
              onClose: onClose ?? () {},
              onAutoToggle: onAutoToggle ?? () {},
              onSizeSelected: onSizeSelected ?? (_) {},
              onDrag: onDrag ?? (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('لا overflow في أي مقاس', () {
    const sizes = <(String, Size)>[
      ('صغير', Size(250, 210)),
      ('متوسط', Size(310, 260)),
      ('كبير', Size(370, 310)),
      ('حدّي أصغر', Size(200, 140)),
    ];
    for (final (name, size) in sizes) {
      testWidgets('مقاس $name (${size.width}×${size.height}) بهدف',
          (tester) async {
        await pumpView(tester, size, state());
        expect(tester.takeException(), isNull);
        expect(find.text('٥'), findsOneWidget);
        expect(find.text('٥ / ٣٣'), findsOneWidget);
        expect(find.byKey(const Key('overlay-plus-one')), findsOneWidget);
        expect(find.byKey(const Key('overlay-close')), findsOneWidget);
      });
      testWidgets('مقاس $name (${size.width}×${size.height}) بلا هدف',
          (tester) async {
        await pumpView(tester, size, state(goal: 0));
        expect(tester.takeException(), isNull);
        expect(find.text('٥'), findsOneWidget);
        expect(find.textContaining('/'), findsNothing);
      });
    }
  });

  group('الأزرار والسحب', () {
    testWidgets('زر +1 يستدعي onTap', (tester) async {
      var tapped = 0;
      await pumpView(
        tester,
        const Size(370, 310),
        state(),
        onTap: () => tapped++,
      );
      await tester.tap(find.byKey(const Key('overlay-plus-one')));
      await tester.pump();
      expect(tapped, 1);
    });

    testWidgets('زر الإغلاق X يستدعي onClose وهدف لمسه 48×48',
        (tester) async {
      var closed = false;
      await pumpView(
        tester,
        const Size(370, 310),
        state(),
        onClose: () => closed = true,
      );
      expect(
        tester.getSize(find.byKey(const Key('overlay-close'))),
        const Size(48, 48),
      );
      await tester.tap(find.byKey(const Key('overlay-close')));
      await tester.pump();
      expect(closed, isTrue);
    });

    testWidgets('أزرار الحجم تستدعي onSizeSelected بالمقاس الصحيح',
        (tester) async {
      final selected = <MiniPipSize>[];
      await pumpView(
        tester,
        const Size(370, 310),
        state(),
        onSizeSelected: selected.add,
      );
      await tester.tap(find.byKey(const Key('overlay-size-small')));
      await tester.tap(find.byKey(const Key('overlay-size-medium')));
      await tester.tap(find.byKey(const Key('overlay-size-large')));
      expect(selected, [
        MiniPipSize.small,
        MiniPipSize.medium,
        MiniPipSize.large,
      ]);
    });

    testWidgets('سحب منطقة السحب يستدعي onDrag بالإزاحة', (tester) async {
      var total = Offset.zero;
      await pumpView(
        tester,
        const Size(370, 310),
        state(),
        onDrag: (d) => total += d,
      );
      await tester.drag(
        find.byKey(const Key('overlay-drag')),
        const Offset(12, 8),
      );
      await tester.pump();
      expect(total.dx, closeTo(12, 0.5));
      expect(total.dy, closeTo(8, 0.5));
    });

    testWidgets('زر تبديل التلقائي يستدعي onAutoToggle', (tester) async {
      var toggled = false;
      await pumpView(
        tester,
        const Size(370, 310),
        state(),
        onAutoToggle: () => toggled = true,
      );
      await tester.tap(find.text('تشغيل التلقائي'));
      await tester.pump();
      expect(toggled, isTrue);
    });
  });

  group('OverlayWindowState.fromMap', () {
    test('خريطة كاملة تُقرأ صح', () {
      final s = OverlayWindowState.fromMap({
        'count': 7,
        'countText': '٧',
        'dhikrText': 'الحمد لله',
        'autoRunning': true,
        'autoPaused': false,
        'goal': 99,
        'useArabicDigits': true,
        'pipSize': 'medium',
        'primary': 0xFF112233,
        'container': 0xFF445566,
        'onContainer': 0xFF778899,
        'surface': 0xFFAABBCC,
      });
      expect(s.count, 7);
      expect(s.countText, '٧');
      expect(s.dhikrText, 'الحمد لله');
      expect(s.autoRunning, isTrue);
      expect(s.goal, 99);
      expect(s.size, MiniPipSize.medium);
      expect(s.primary, const Color(0xFF112233));
      expect(s.surface, const Color(0xFFAABBCC));
    });

    test('خريطة فارغة/تالفة ترجع الافتراضيات ولا ترمي', () {
      final s = OverlayWindowState.fromMap({
        'pipSize': 'غير معروف',
        'primary': 'ليس رقماً',
      });
      expect(s.count, 0);
      expect(s.countText, '٠');
      expect(s.dhikrText, 'سبحان الله');
      expect(s.size, MiniPipSize.large);
      expect(s.primary, const Color(0xFF0E7C5B));
    });
  });
}
