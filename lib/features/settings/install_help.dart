// شاشة «كيف تثبّت» — Install help dialog.
// خطوات التثبيت لأندرويد وiOS وسطح المكتب.

import 'package:flutter/material.dart';

import '../../core/utils/arabic_numbers.dart';

Future<void> showInstallHelp(BuildContext context) async {
  await showDialog<void>(
    context: context,
    builder: (context) => const InstallHelpDialog(),
  );
}

class InstallHelpDialog extends StatelessWidget {
  const InstallHelpDialog({super.key});

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('كيف تثبّت التطبيق؟'),
      content: const SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _Step(
              title: 'أندرويد (كروم)',
              steps: [
                'افتح الموقع في متصفح كروم',
                'اضغط قائمة النقاط الثلاث ⋮',
                'اختر «تثبيت التطبيق» أو «إضافة إلى الشاشة الرئيسية»',
              ],
            ),
            SizedBox(height: 12),
            _Step(
              title: 'آيفون / آيباد (سفاري)',
              steps: [
                'افتح الموقع في متصفح سفاري',
                'اضغط زر المشاركة',
                'اختر «إضافة إلى الشاشة الرئيسية»',
              ],
            ),
            SizedBox(height: 12),
            _Step(
              title: 'سطح المكتب (كروم / إيدج)',
              steps: [
                'افتح الموقع في المتصفح',
                'اضغط أيقونة التثبيت في شريط العنوان',
                'أو من القائمة ⋮ اختر «تثبيت التطبيق»',
              ],
            ),
            SizedBox(height: 12),
            Text(
              'بعد التثبيت يفتح التطبيق ملء الشاشة من غير شريط متصفح، ويشتغل أوفلاين بالكامل.',
              style: TextStyle(fontSize: 13),
            ),
          ],
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const IgnorePointer(child: Text('تمام')),
        ),
      ],
    );
  }
}

class _Step extends StatelessWidget {
  final String title;
  final List<String> steps;
  const _Step({required this.title, required this.steps});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        for (var i = 0; i < steps.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Text('${toArabicDigits('${i + 1}')}. ${steps[i]}'),
          ),
      ],
    );
  }
}
