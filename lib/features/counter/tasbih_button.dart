// زر السبحة الدائري الكبير — Big circular tasbih button.
// أنيميشن ضغط ناعم (يُلغى عند تفعيل "تقليل الأنيميشن").
// Semantics label لقارئ الشاشة، وحجم لمس كبير (220 أو 260).

import 'package:flutter/material.dart';

class TasbihButton extends StatefulWidget {
  final VoidCallback onTap;
  final bool enabled;
  final bool large;
  final bool reduceAnimations;
  final String semanticsLabel;

  const TasbihButton({
    super.key,
    required this.onTap,
    this.enabled = true,
    this.large = false,
    this.reduceAnimations = false,
    this.semanticsLabel = 'اضغط للتسبيح',
  });

  @override
  State<TasbihButton> createState() => _TasbihButtonState();
}

class _TasbihButtonState extends State<TasbihButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 120),
    );
    _scale = Tween<double>(begin: 1.0, end: 0.94).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _press() {
    if (!widget.enabled) return;
    if (!widget.reduceAnimations) {
      _controller.forward().then((_) => _controller.reverse());
    }
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.large ? 260.0 : 220.0;
    final colors = Theme.of(context).colorScheme;
    final button = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [colors.primary, colors.primaryContainer],
        ),
        boxShadow: [
          BoxShadow(
            color: colors.primary.withOpacity(0.35),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
        border: Border.all(color: colors.onPrimary.withOpacity(0.25), width: 3),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.fingerprint,
                size: 44, color: colors.onPrimary),
            const SizedBox(height: 6),
            Text(
              'سبّح',
              style: TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.bold,
                color: colors.onPrimary,
              ),
            ),
          ],
        ),
      ),
    );

    final animated = widget.reduceAnimations
        ? button
        : ScaleTransition(scale: _scale, child: button);

    return Semantics(
      button: true,
      label: widget.semanticsLabel,
      child: GestureDetector(
        onTap: _press,
        behavior: HitTestBehavior.opaque,
        child: IgnorePointer(child: animated),
      ),
    );
  }
}
