// واجهة النافذة العائمة — تعمل في محرك Flutter منفصل (overlayMain).
// عدد ضخم وزر +1 كبير حقيقي قابل للمس، مع ذكر الحالي وزر تشغيل/
// إيقاف التلقائي وزر إغلاق. تستقبل الحالة من التطبيق عبر
// overlayListener، وترسل أفعالها عبر shareData.
// قاعدة صارمة: مفيش -1 هنا — لا زر إنقاص ولا تراجع.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';

/// واجهة النافذة العائمة (محرك منفصل؛ بلا متحكم ولا تخزين مباشر).
class OverlayWindowApp extends StatefulWidget {
  const OverlayWindowApp({super.key});

  @override
  State<OverlayWindowApp> createState() => _OverlayWindowAppState();
}

class _OverlayWindowAppState extends State<OverlayWindowApp> {
  StreamSubscription<dynamic>? _sub;
  String _countText = '٠';
  String _dhikrText = 'سبحان الله';
  bool _autoRunning = false;
  bool _autoPaused = false;
  int _goal = 0;
  int _count = 0;
  Color _primary = const Color(0xFF0E7C5B);
  Color _container = const Color(0xFFD8EFE6);
  Color _onContainer = const Color(0xFF0E3B2E);
  Color _surface = const Color(0xFFFFFFFF);

  @override
  void initState() {
    super.initState();
    _sub = FlutterOverlayWindow.overlayListener.listen((message) {
      if (message is! Map) return;
      final map = Map<String, dynamic>.from(message);
      if ('${map['type'] ?? ''}' != 'state') return;
      if (!mounted) return;
      setState(() {
        final count = map['count'];
        if (count is int) _count = count;
        final countText = map['countText'];
        if (countText is String) _countText = countText;
        final dhikrText = map['dhikrText'];
        if (dhikrText is String && dhikrText.isNotEmpty) {
          _dhikrText = dhikrText;
        }
        _autoRunning = map['autoRunning'] == true;
        _autoPaused = map['autoPaused'] == true;
        final goal = map['goal'];
        if (goal is int) _goal = goal;
        final primary = map['primary'];
        if (primary is int) _primary = Color(primary);
        final container = map['container'];
        if (container is int) _container = Color(container);
        final onContainer = map['onContainer'];
        if (onContainer is int) _onContainer = Color(onContainer);
        final surface = map['surface'];
        if (surface is int) _surface = Color(surface);
      });
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  void _sendAction(String action) {
    unawaited(FlutterOverlayWindow.shareData({'action': action}));
  }

  void _onTap() {
    // تحديث متفائل فوري (الاستجابة)، والحالة الرسمية تصل بعدها.
    setState(() {
      _count++;
    });
    _sendAction('tap');
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: _surface,
          body: LayoutBuilder(
            builder: (context, constraints) {
              final w = constraints.maxWidth;
              final h = constraints.maxHeight;
              final m = w < h ? w : h;
              final countSize = (m * 0.30).clamp(28.0, 96.0);
              final buttonSize = (m * 0.34).clamp(64.0, 120.0);
              final progress =
                  _goal > 0 ? (_count / _goal).clamp(0.0, 1.0) : 0.0;
              return Container(
                decoration: BoxDecoration(
                  color: _surface,
                  border: Border.all(color: _primary.withOpacity(0.5)),
                  borderRadius: BorderRadius.circular(16),
                ),
                padding: const EdgeInsets.symmetric(
                    horizontal: 10, vertical: 8),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    Text(
                      _dhikrText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: _onContainer,
                        fontSize: (m * 0.075).clamp(12.0, 22.0),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      _countText,
                      maxLines: 1,
                      style: TextStyle(
                        color: _primary,
                        fontSize: countSize,
                        fontWeight: FontWeight.w800,
                        height: 1.0,
                      ),
                    ),
                    if (_goal > 0)
                      Column(
                        children: [
                          SizedBox(
                            width: w * 0.7,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: progress,
                                backgroundColor:
                                    _onContainer.withOpacity(0.25),
                                color: _primary,
                                minHeight: 6,
                              ),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '$_count / $_goal',
                            style: TextStyle(
                              color: _onContainer.withOpacity(0.85),
                              fontSize: (m * 0.055).clamp(10.0, 16.0),
                            ),
                          ),
                        ],
                      ),
                    SizedBox(
                      width: buttonSize,
                      height: buttonSize,
                      child: ElevatedButton(
                        onPressed: _onTap,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _primary,
                          foregroundColor: Colors.white,
                          shape: const CircleBorder(),
                          padding: EdgeInsets.zero,
                        ),
                        child: Text(
                          '+1',
                          style: TextStyle(
                            fontSize: (buttonSize * 0.32)
                                .clamp(20.0, 38.0),
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    Container(
                      decoration: BoxDecoration(
                        color: _container,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 4, vertical: 2),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          TextButton(
                            onPressed: () => _sendAction('autoToggle'),
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 0),
                              minimumSize: Size.zero,
                              tapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: IgnorePointer(
                              child: Text(
                                _autoRunning
                                    ? 'إيقاف مؤقت'
                                    : (_autoPaused
                                        ? 'استئناف'
                                        : 'تشغيل التلقائي'),
                                style: TextStyle(
                                  color: _onContainer,
                                  fontSize:
                                      (m * 0.055).clamp(10.0, 15.0),
                                ),
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: () => _sendAction('close'),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            icon: Icon(Icons.close,
                                color: _onContainer, size: 20),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
