// بانر التثبيت — Install banner.
// يظهر عند توفر beforeinstallprompt، أو كتلميح لطيف لو التطبيق
// يعمل في المتصفح فقط (وليس مثبّتاً).

import 'package:flutter/material.dart';

import '../../data/services/web_apis.dart';
import 'install_help.dart';

class InstallBanner extends StatelessWidget {
  final VoidCallback onDismiss;
  final bool dismissed;

  const InstallBanner({
    super.key,
    required this.onDismiss,
    this.dismissed = false,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: WebApis.installAvailable,
      builder: (context, available, _) {
        if (available) {
          return _banner(
            context,
            icon: Icons.install_mobile,
            text: 'ثبّت التطبيق على جهازك عشان يفتح بسرعة ويشتغل أوفلاين',
            actionLabel: 'تثبيت',
            onAction: () async {
              await WebApis.promptInstall();
            },
          );
        }
        if (!dismissed && !WebApis.isStandalone) {
          return _banner(
            context,
            icon: Icons.phone_android,
            text: 'ثبّت التطبيق عشان يشتغل زي تطبيق عادي من غير شريط المتصفح',
            actionLabel: 'إزاي؟',
            onAction: () => showInstallHelp(context),
            onClose: onDismiss,
          );
        }
        return const SizedBox.shrink();
      },
    );
  }

  Widget _banner(
    BuildContext context, {
    required IconData icon,
    required String text,
    required String actionLabel,
    required VoidCallback onAction,
    VoidCallback? onClose,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      label: 'بانر تثبيت التطبيق',
      child: Container(
        margin: const EdgeInsets.all(12),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: colors.primaryContainer,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Icon(icon, color: colors.onPrimaryContainer),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text,
                style: TextStyle(color: colors.onPrimaryContainer),
              ),
            ),
            TextButton(
              onPressed: onAction,
              child: IgnorePointer(child: Text(actionLabel)),
            ),
            if (onClose != null)
              IconButton(
                tooltip: 'إغلاق',
                icon: const Icon(Icons.close, size: 20),
                onPressed: onClose,
              ),
          ],
        ),
      ),
    );
  }
}

/// بانر تحديث Service Worker: «يوجد تحديث» مع زر إعادة التحميل.
class UpdateBanner extends StatelessWidget {
  const UpdateBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: WebApis.updateAvailable,
      builder: (context, available, _) {
        if (!available) return const SizedBox.shrink();
        final colors = Theme.of(context).colorScheme;
        return Container(
          margin: const EdgeInsets.all(12),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: colors.tertiaryContainer,
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Row(
            children: [
              Icon(Icons.system_update),
              SizedBox(width: 10),
              Expanded(child: Text('يوجد تحديث جديد للتطبيق')),
              FilledButton(
                onPressed: WebApis.reloadApp,
                child: IgnorePointer(child: Text('تحديث الصفحة')),
              ),
            ],
          ),
        );
      },
    );
  }
}
