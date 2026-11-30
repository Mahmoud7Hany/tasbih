// شاشة التعريف أول مرة — Onboarding (3 خطوات قصيرة فقط).
// تظهر أول مرة بس، مع زر «تخطي» وزر «ابدأ».

import 'package:flutter/material.dart';

class OnboardingScreen extends StatefulWidget {
  final VoidCallback onDone;
  const OnboardingScreen({super.key, required this.onDone});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _pageController = PageController();
  int _page = 0;

  static const _pages = [
    (
      icon: Icons.fingerprint,
      title: 'اضغط لتسبّح',
      body: 'الزر الكبير في النص هو سبحتك: كل ضغطة = تسبيحة واحدة، والعداد بيتحفظ لوحده حتى لو قفلت التطبيق.',
    ),
    (
      icon: Icons.menu_book,
      title: 'غيّر الذكر بسهولة',
      body: 'اضغط على اسم الذكر فوق العداد عشان تختار ذكر تاني، أو تضيف ذكرك الخاص بهدفه.',
    ),
    (
      icon: Icons.install_mobile,
      title: 'ثبّته زي تطبيق عادي',
      body: 'من قائمة المتصفح اختر «تثبيت التطبيق» فينزل على شاشتك ويشتغل أوفلاين من غير إنترنت.',
    ),
  ];

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: widget.onDone,
                child: const IgnorePointer(child: Text('تخطي')),
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                onPageChanged: (i) => setState(() => _page = i),
                itemCount: _pages.length,
                itemBuilder: (context, i) {
                  final page = _pages[i];
                  return Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        CircleAvatar(
                          radius: 56,
                          backgroundColor: colors.primaryContainer,
                          child: Icon(page.icon,
                              size: 52, color: colors.onPrimaryContainer),
                        ),
                        const SizedBox(height: 28),
                        Text(
                          page.title,
                          style: const TextStyle(
                              fontSize: 26, fontWeight: FontWeight.bold),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 14),
                        Text(
                          page.body,
                          style: const TextStyle(fontSize: 17, height: 1.7),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < _pages.length; i++)
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: _page == i ? 24 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: _page == i
                          ? colors.primary
                          : colors.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: FilledButton(
                onPressed: () {
                  if (_page < _pages.length - 1) {
                    _pageController.nextPage(
                      duration: const Duration(milliseconds: 300),
                      curve: Curves.easeOut,
                    );
                  } else {
                    widget.onDone();
                  }
                },
                child: SizedBox(
                  width: double.infinity,
                  child: Text(
                    _page < _pages.length - 1 ? 'التالي' : 'ابدأ',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 28),
          ],
        ),
      ),
    );
  }
}
