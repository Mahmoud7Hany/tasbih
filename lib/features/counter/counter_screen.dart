// الشاشة الرئيسية — Counter screen (home).
// العداد الكبير، زر السبحة، الوضع اليدوي/التلقائي، الهدف، التراجع،
// المشاركة، وحوار استئناف الجلسة والتنبيهات.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/utils/arabic_numbers.dart';
import '../../core/utils/validators.dart';
import '../../data/models/settings.dart';
import '../dhikr/dhikr_list.dart';
import '../settings/install_banner.dart';
import '../share/share_card.dart';
import 'beads_widget.dart';
import 'counter_controller.dart';
import 'tasbih_button.dart';

class CounterScreen extends StatefulWidget {
  const CounterScreen({super.key});

  @override
  State<CounterScreen> createState() => _CounterScreenState();
}

class _CounterScreenState extends State<CounterScreen> {
  final _shareKey = GlobalKey();
  bool _completionShownFor = false;
  int _completionShownCount = -1;
  bool _resumeDialogShown = false;
  bool _permissionDialogShown = false;
  bool _caughtUpShown = false;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<CounterController>();
    final s = controller.settings;
    final useAr = s.showArabicDigits;
    final dhikr = controller.currentDhikr;
    final target = controller.counter.target;

    // حوارات بعد بناء الإطار (استئناف / إتمام / إذن إشعارات / تعويض).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (controller.pendingResume && !_resumeDialogShown) {
        _resumeDialogShown = true;
        _showResumeDialog(controller);
      }
      if (controller.counter.isComplete &&
          (!_completionShownFor ||
              _completionShownCount != controller.counter.count)) {
        _completionShownFor = true;
        _completionShownCount = controller.counter.count;
        _showCompletionDialog(controller);
      }
      if (controller.askNotificationPermission && !_permissionDialogShown) {
        _permissionDialogShown = true;
        _showPermissionDialog(controller);
      }
      if (controller.caughtUpCount > 0 && !_caughtUpShown) {
        _caughtUpShown = true;
        final n = controller.caughtUpCount;
        controller.caughtUpCount = 0;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                'كمّلت ${formatCount(n, useArabicDigits: useAr)} تسبيحة أثناء غيابك'),
            duration: const Duration(seconds: 5),
          ),
        );
      }
      if (controller.caughtUpCount == 0) _caughtUpShown = false;
    });

    final today = controller.daily.totalOn(DateTime.now());
    final goalProgress = s.dailyGoal > 0
        ? (today / s.dailyGoal).clamp(0.0, 1.0)
        : 0.0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('سبحة إلكترونية ذكية'),
        actions: [
          IconButton(
            tooltip: 'الأذكار',
            icon: const Icon(Icons.menu_book),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                    builder: (_) => const DhikrListScreen()),
              );
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Column(
              children: [
                const UpdateBanner(),
                InstallBanner(
                  dismissed: s.installBannerDismissed,
                  onDismiss: () {
                    controller.updateSettings(
                        s.copyWith(installBannerDismissed: true));
                  },
                ),
                if (controller.sessionActive) _sessionBar(controller),
                const SizedBox(height: 8),
                // اسم الذكر (اضغط لتغييره).
                Semantics(
                  button: true,
                  label: 'الذكر الحالي: ${dhikr.textAr}. اضغط لتغيير الذكر',
                  child: InkWell(
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                            builder: (_) => const DhikrListScreen()),
                      );
                    },
                    borderRadius: BorderRadius.circular(12),
                    child: IgnorePointer(child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 8),
                      child: Text(
                        dhikr.textAr,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.bold,
                          height: 1.5,
                        ),
                      ),
                    )),
                  ),
                ),
                // هدف الذكر الحالي فوق العداد.
                Text(
                  target == 0
                      ? 'عداد مفتوح'
                      : 'الهدف: ${formatCount(target, useArabicDigits: useAr)}'
                          ' — بقي ${formatCount(controller.counter.remaining, useArabicDigits: useAr)}',
                  style: TextStyle(
                    fontSize: 16,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                // العداد الكبير.
                Semantics(
                  label:
                      'العدد الحالي ${formatCount(controller.counter.count, useArabicDigits: useAr)}',
                  child: Text(
                    formatCount(controller.counter.count,
                        useArabicDigits: useAr),
                    style: const TextStyle(
                      fontSize: 76,
                      fontWeight: FontWeight.bold,
                      height: 1.1,
                    ),
                  ),
                ),
                if (s.showProgressBar && target > 0)
                  Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 48),
                    child: LinearProgressIndicator(
                      value: controller.counter.progress,
                      minHeight: 10,
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
                const SizedBox(height: 6),
                if (!s.reduceAnimations)
                  BeadsWidget(
                      progress: controller.counter.progress,
                      useArabicDigits: useAr),
                const SizedBox(height: 10),
                TasbihButton(
                  enabled: !(controller.mode == CountMode.auto &&
                      controller.isAutoRunning),
                  large: s.largeButton,
                  reduceAnimations: s.reduceAnimations,
                  onTap: () => controller.tap(),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Semantics(
                      button: true,
                      label: 'تراجع عن آخر ضغطة. الضغط الطويل يتراجع عن آخر عشر ضغطات',
                      child: OutlinedButton.icon(
                        onPressed: controller.counter.canUndo
                            ? () => controller.undo()
                            : null,
                        onLongPress: () => controller.undoMany(),
                        icon: const Icon(Icons.undo),
                        label: const IgnorePointer(child: Text('تراجع')),
                      ),
                    ),
                    const SizedBox(width: 12),
                    OutlinedButton.icon(
                      onPressed: () => controller.reset(),
                      icon: const Icon(Icons.refresh),
                      label: const IgnorePointer(child: Text('إعادة ضبط')),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                _modeSection(controller, s),
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    FilledButton.icon(
                      onPressed: () => _showShareDialog(controller),
                      icon: const Icon(Icons.share),
                      label: const IgnorePointer(child: Text('شارك إنجازك')),
                    ),
                    const SizedBox(width: 12),
                    OutlinedButton.icon(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) => const DhikrListScreen()),
                        );
                      },
                      icon: const Icon(Icons.list),
                      label: const IgnorePointer(child: Text('كل الأذكار')),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                // تقدم الهدف اليومي.
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('هدف اليوم'),
                          Text(
                            '${formatCount(today, useArabicDigits: useAr)} / ${formatCount(s.dailyGoal, useArabicDigits: useAr)}',
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      LinearProgressIndicator(
                        value: goalProgress,
                        minHeight: 8,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 28),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _sessionBar(CounterController controller) {
    final logic = controller.sessionLogic;
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: colors.tertiaryContainer,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const Icon(Icons.playlist_play),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              logic == null
                  ? 'جلسة متسلسلة'
                  : 'جلسة متسلسلة: الذكر ${logic.index + 1} من ${logic.totalItems}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          TextButton(
            onPressed: () => controller.endSession(),
            child: const IgnorePointer(child: Text('إنهاء الجلسة')),
          ),
        ],
      ),
    );
  }

  Widget _modeSection(CounterController controller, AppSettings s) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            SegmentedButton<CountMode>(
              segments: const [
                ButtonSegment(
                    value: CountMode.manual,
                    icon: Icon(Icons.touch_app),
                    label: Text('يدوي')),
                ButtonSegment(
                    value: CountMode.auto,
                    icon: Icon(Icons.autorenew),
                    label: Text('تلقائي')),
              ],
              selected: {controller.mode},
              onSelectionChanged: (set) =>
                  controller.setMode(set.first),
            ),
            if (controller.mode == CountMode.auto) ...[
              const SizedBox(height: 14),
              const Text('الفاصل بين كل تسبيحة (ثوانٍ)'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  for (final option in [0.5, 1.0, 2.0])
                    ChoiceChip(
                      label: IgnorePointer(child: Text(
                          '${formatDecimal(option, useArabicDigits: s.showArabicDigits)} ث')),
                      selected:
                          (controller.autoIntervalSeconds - option).abs() <
                              0.01,
                      onSelected: (_) =>
                          controller.setAutoInterval(option),
                    ),
                  ChoiceChip(
                    label: const IgnorePointer(child: Text('مخصص')),
                    selected: ![0.5, 1.0, 2.0].contains(
                        controller.autoIntervalSeconds),
                    onSelected: (_) => _showCustomInterval(controller),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'الفاصل الحالي: ${formatDecimal(controller.autoIntervalSeconds, useArabicDigits: s.showArabicDigits)} ثانية',
                style: const TextStyle(fontSize: 14),
              ),
              const SizedBox(height: 12),
              // ملاحظة: نصوص الأزرار ملفوفة بـ IgnorePointer (إصلاح عطل
              // محرك الويب: النقر على نص عربي داخل زرار كان يضيّع الضغطة).
              if (controller.isAutoPaused)
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    FilledButton.icon(
                      onPressed: () => controller.resumeAuto(),
                      icon: const Icon(Icons.play_arrow),
                      label: const IgnorePointer(child: Text('استئناف')),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton(
                      onPressed: () => controller.stopAuto(),
                      child: const IgnorePointer(child: Text('إيقاف')),
                    ),
                  ],
                )
              else
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (!controller.isAutoRunning)
                      FilledButton.icon(
                        onPressed: () => controller.startAuto(),
                        icon: const Icon(Icons.play_arrow),
                        label: const IgnorePointer(child: Text('تشغيل')),
                      )
                    else
                      FilledButton.icon(
                        onPressed: () => controller.pauseAuto(),
                        icon: const Icon(Icons.pause),
                        label: const IgnorePointer(child: Text('إيقاف مؤقت')),
                      ),
                  ],
                ),
              const SizedBox(height: 8),
              const Text(
                'ملاحظة: في نسخة الويب، لو قفلت المتصفح أو التبويب راح للخلفية، المؤقت بيتجمّد، ولما ترجع بنحسب التسبيحات اللي فاتت ونكمّلها لك.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, height: 1.6),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _showCustomInterval(CounterController controller) async {
    final textController = TextEditingController(
        text: '${controller.autoIntervalSeconds}');
    String? error;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('فاصل مخصص'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: textController,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'الفاصل بالثواني (٠.٣ - ١٠)',
                  hintText: 'مثال: ١.٥',
                ),
              ),
              if (error != null) ...[
                const SizedBox(height: 8),
                Text(error!,
                    style: TextStyle(
                        color: Theme.of(context).colorScheme.error)),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const IgnorePointer(child: Text('إلغاء')),
            ),
            FilledButton(
              onPressed: () {
                final parsed =
                    parseIntervalSeconds(textController.text);
                if (!parsed.isOk) {
                  setState(() => error = parsed.error);
                  return;
                }
                controller.setAutoInterval(parsed.value!);
                Navigator.of(context).pop(true);
              },
              child: const IgnorePointer(child: Text('حفظ')),
            ),
          ],
        ),
      ),
    );
    if (ok == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حفظ الفاصل')),
      );
    }
  }

  Future<void> _showResumeDialog(CounterController controller) async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('تكمل من حيث وقفت؟'),
        content: Text(
            'آخر جلسة كانت: ${controller.resumeSummary}\nتحب تكمل ولا تبدأ من جديد؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const IgnorePointer(child: Text('ابدأ من جديد')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const IgnorePointer(child: Text('كمّل')),
          ),
        ],
      ),
    );
    if (result == true) {
      await controller.confirmResume();
    } else {
      await controller.discardResume();
    }
  }

  Future<void> _showCompletionDialog(CounterController controller) async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('ما شاء الله! اكتمل الهدف'),
        content: Text(
            'أكملت «${controller.currentDhikr.textAr}» — تقبّل الله منك.'),
        actions: [
          FilledButton(
            onPressed: () {
              Navigator.of(context).pop();
              controller.reset();
            },
            child: const IgnorePointer(child: Text('ابدأ من جديد')),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const IgnorePointer(child: Text('تمام')),
          ),
        ],
      ),
    );
  }

  Future<void> _showPermissionDialog(CounterController controller) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تذكير لطيف؟'),
        content: const Text(
            'نقدر نفكّرك بأذكار الصباح والمساء مرة في اليوم، ونبعت لك إشعاراً لما تكمل هدفك. لو رفضت، التطبيق هيفضل شغال عادي من غير أي مشكلة.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const IgnorePointer(child: Text('بعدين')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const IgnorePointer(child: Text('اسمح')),
          ),
        ],
      ),
    );
    if (result == true) {
      final granted = await controller.requestNotificationPermissionNow();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(granted
                ? 'تم تفعيل الإشعارات، جزاك الله خيراً'
                : 'الإشعارات متعطلة، التطبيق شغال عادي'),
          ),
        );
      }
    } else {
      await controller.dismissNotificationAsk();
    }
  }

  Future<void> _showShareDialog(CounterController controller) async {
    final useAr = controller.settings.showArabicDigits;
    final colors = Theme.of(context).colorScheme;
    final text = controller.share.achievementText(
      dhikrText: controller.currentDhikr.textAr,
      count: controller.counter.count,
      date: DateTime.now(),
      useArabicDigits: useAr,
    );
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('شارك إنجازك'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              RepaintBoundary(
                key: _shareKey,
                child: ShareCard(
                  dhikrText: controller.currentDhikr.textAr,
                  count: controller.counter.count,
                  date: DateTime.now(),
                  useArabicDigits: useAr,
                ),
              ),
              const SizedBox(height: 12),
              Text(text, textAlign: TextAlign.center),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              final result = await controller.share.shareText(text);
              if (context.mounted) {
                Navigator.of(context).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(result == 'shared'
                        ? 'تمت المشاركة'
                        : result == 'copied'
                            ? 'تم نسخ النص، الصقه حيث تريد'
                            : 'تعذّرت المشاركة من هذا المتصفح'),
                  ),
                );
              }
            },
            child: const IgnorePointer(child: Text('مشاركة كنص')),
          ),
          FilledButton(
            onPressed: () async {
              final bytes = await controller.share.captureShareImage(
                _shareKey,
                dhikrText: controller.currentDhikr.textAr,
                countText: formatCount(controller.counter.count,
                    useArabicDigits: useAr),
                dateText: formatDateAr(DateTime.now(),
                    useArabicDigits: useAr),
                primary: colors.primary.value,
                container: colors.primaryContainer.value,
                onContainer: colors.onPrimaryContainer.value,
              );
              if (bytes == null) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                        content: Text('تعذّر إنشاء الصورة، جرّب مشاركة كنص')),
                  );
                }
                return;
              }
              await controller.share.downloadImage(bytes);
              if (context.mounted) {
                Navigator.of(context).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('تم تنزيل الصورة')),
                );
              }
            },
            child: const IgnorePointer(child: Text('تحميل الصورة')),
          ),
        ],
      ),
    );
  }
}
