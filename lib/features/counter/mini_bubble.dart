// البالون العائم داخل التطبيق — In-app floating bubble.
// Flutter خالص، قابل للسحب، يظهر على كل شاشات التطبيق لما يكون مفعّلاً.
// فيه العدد وزر +1. موضعه الافتراضي أعلى اليمين تحت الـ AppBar،
// ولا يحجب زر السبحة الرئيسي (في منتصف الشاشة).

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/utils/arabic_numbers.dart';
import 'counter_controller.dart';

class MiniBubble extends StatefulWidget {
  const MiniBubble({super.key});

  @override
  State<MiniBubble> createState() => _MiniBubbleState();
}

class _MiniBubbleState extends State<MiniBubble> {
  Offset? _pos;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<CounterController>();
    final useAr = controller.settings.showArabicDigits;
    final size = MediaQuery.of(context).size;
    const bubbleW = 168.0;
    final defaultPos = Offset(size.width - bubbleW - 12, 96);
    final pos = _pos ?? defaultPos;
    final colors = Theme.of(context).colorScheme;
    return Positioned(
      left: pos.dx.clamp(8.0, size.width - bubbleW - 8),
      top: pos.dy.clamp(72.0, size.height - 200),
      child: GestureDetector(
        onPanUpdate: (details) => setState(() {
          final p = _pos ?? defaultPos;
          _pos = p + details.delta;
        }),
        child: Semantics(
          label:
              'بالون العداد: ${formatCount(controller.counter.count, useArabicDigits: useAr)}. اسحب لنقله',
          child: Material(
            elevation: 6,
            borderRadius: BorderRadius.circular(24),
            color: colors.primaryContainer,
            child: Padding(
              padding: const EdgeInsetsDirectional.only(
                  start: 14, end: 6, top: 6, bottom: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    formatCount(controller.counter.count,
                        useArabicDigits: useAr),
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                      color: colors.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Semantics(
                    button: true,
                    label: 'زائد واحد',
                    child: IconButton(
                      icon: const Icon(Icons.add),
                      tooltip: 'زائد واحد',
                      color: colors.onPrimaryContainer,
                      onPressed: () => controller.tap(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
