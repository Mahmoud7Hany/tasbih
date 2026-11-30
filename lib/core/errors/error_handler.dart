// معالج الأخطاء العام — Global error handler.
// يلتقط أي استثناء غير متوقع، يسجّله محلياً، ويعرض شاشة بديلة ودودة
// بدل الشاشة الحمراء. لا يتوقف التطبيق أبداً بسبب خطأ واحد.

import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// سجل أخطاء محلي بسيط (في الذاكرة + يُحفظ في التخزين عند توفره).
class ErrorLog {
  static final List<String> _entries = [];
  static void Function(String entry)? onNewEntry;

  static List<String> get entries => List.unmodifiable(_entries);

  static void record(Object error, [StackTrace? stack]) {
    final time = DateTime.now().toIso8601String();
    final entry = '[$time] $error';
    _entries.add(entry);
    if (_entries.length > 50) _entries.removeAt(0);
    onNewEntry?.call(entry);
    debugPrint('Tasbih error: $entry');
    if (stack != null) debugPrint(stack.toString());
  }

  static void loadSaved(List<String> saved) {
    _entries
      ..clear()
      ..addAll(saved.take(50));
  }
}

/// تثبيت معالجات الأخطاء العامة. يُستدعى مرة واحدة من main().
void installErrorHandlers() {
  FlutterError.onError = (FlutterErrorDetails details) {
    ErrorLog.record(details.exception, details.stack);
    // لا نعيد رمي الخطأ: التطبيق يكمل عمله.
    FlutterError.presentError(details);
  };
  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    ErrorLog.record(error, stack);
    return true; // تم التعامل مع الخطأ، لا توقف التطبيق.
  };
}

/// تشغيل التطبيق داخل منطقة محمية تلتقط أي خطأ غير متوقع.
Future<void> runAppGuarded(Widget app) async {
  await runZonedGuarded(() async {
    runApp(app);
  }, (Object error, StackTrace stack) {
    ErrorLog.record(error, stack);
  });
}

/// شاشة بديلة ودودة تظهر عند فشل بناء جزء من الواجهة.
class FriendlyErrorScreen extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const FriendlyErrorScreen({
    super.key,
    required this.message,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.sentiment_dissatisfied, size: 64),
              const SizedBox(height: 16),
              const Text(
                'حصلت مشكلة بسيطة',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(message, textAlign: TextAlign.center),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: const IgnorePointer(child: Text('إعادة المحاولة')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
