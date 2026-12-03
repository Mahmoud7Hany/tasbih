// شاشة الإعدادات كاملة — Settings screen (all sections).
// المظهر، الخط والأرقام، الصوت والاهتزاز، العد التلقائي، الأهداف،
// التثبيت (الحالة)، البيانات، حول التطبيق.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/logic/mini_counter_logic.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/arabic_numbers.dart';
import '../../core/utils/validators.dart';
import '../../data/models/settings.dart';
import '../../data/services/android_counter_service.dart';
import '../../data/services/web_apis.dart';
import '../counter/counter_controller.dart';
import 'install_help.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<CounterController>();
    final s = controller.settings;
    final useAr = s.showArabicDigits;
    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (controller.storageNearlyFull)
                  _warningCard(
                    context,
                    'التخزين قرب يتملى — صدّر نسخة احتياطية واحذف جلسات قديمة إن أمكن.',
                  ),
                if (controller.lastError != null)
                  _warningCard(context, controller.lastError!),
                _section(context, 'المظهر', [
                  _radioRow<ThemeModeChoice>(
                    context,
                    label: 'وضع العرض',
                    value: s.themeMode,
                    options: const {
                      ThemeModeChoice.light: 'نهاري',
                      ThemeModeChoice.dark: 'ليلي',
                      ThemeModeChoice.system: 'حسب النظام',
                    },
                    onChanged: (v) =>
                        controller.updateSettings(s.copyWith(themeMode: v)),
                  ),
                  const SizedBox(height: 12),
                  const Text('لون التطبيق',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final theme in ColorTheme.values)
                        ChoiceChip(
                          label: IgnorePointer(child: Text(
                              AppTheme.colorThemeName(theme, true))),
                          selected: s.colorTheme == theme,
                          onSelected: (_) => controller.updateSettings(
                              s.copyWith(colorTheme: theme)),
                        ),
                    ],
                  ),
                ]),
                _section(context, 'الخط والأرقام', [
                  Row(
                    children: [
                      const Text('حجم الخط'),
                      Expanded(
                        child: Slider(
                          value: s.fontScale,
                          min: 0.85,
                          max: 1.4,
                          divisions: 11,
                          label:
                              '${formatCount((s.fontScale * 100).round(), useArabicDigits: s.showArabicDigits)}٪',
                          onChanged: (v) => controller.updateSettings(
                              s.copyWith(fontScale: v)),
                        ),
                      ),
                    ],
                  ),
                  SwitchListTile(
                    title: const Text('أرقام عربية (٣٣)'),
                    subtitle: const Text('لو قفلتها تظهر الأرقام الإنجليزية'),
                    value: s.showArabicDigits,
                    onChanged: (v) => controller.updateSettings(
                        s.copyWith(arabicDigitsExplicit: v)),
                  ),
                  SwitchListTile(
                    title: const Text('إظهار شريط التقدم'),
                    value: s.showProgressBar,
                    onChanged: (v) => controller.updateSettings(
                        s.copyWith(showProgressBar: v)),
                  ),
                  SwitchListTile(
                    title: const Text('تكبير زر السبحة'),
                    value: s.largeButton,
                    onChanged: (v) => controller.updateSettings(
                        s.copyWith(largeButton: v)),
                  ),
                  SwitchListTile(
                    title: const Text('تقليل الأنيميشن (توفير البطارية)'),
                    value: s.reduceAnimations,
                    onChanged: (v) => controller.updateSettings(
                        s.copyWith(reduceAnimations: v)),
                  ),
                ]),
                _section(context, 'الصوت والاهتزاز', [
                  _radioRow<SoundType>(
                    context,
                    label: 'صوت النقر',
                    value: s.soundType,
                    options: const {
                      SoundType.click: 'نقر خفيف',
                      SoundType.beep: 'بيب',
                      SoundType.silent: 'صامت',
                    },
                    onChanged: (v) =>
                        controller.updateSettings(s.copyWith(soundType: v)),
                  ),
                  Row(
                    children: [
                      const Text('شدة الصوت'),
                      Expanded(
                        child: Slider(
                          value: s.soundVolume,
                          min: 0,
                          max: 1,
                          onChanged: (v) => controller.updateSettings(
                              s.copyWith(soundVolume: v)),
                        ),
                      ),
                    ],
                  ),
                  SwitchListTile(
                    title: const Text('الاهتزاز عند الضغط'),
                    subtitle: Text(WebApis.supportsVibration
                        ? 'مدعوم في هذا المتصفح'
                        : 'غير مدعوم في هذا المتصفح — الميزة متعطلة بهدوء'),
                    value: s.vibrationEnabled && WebApis.supportsVibration,
                    onChanged: WebApis.supportsVibration
                        ? (v) => controller.updateSettings(
                            s.copyWith(vibrationEnabled: v))
                        : null,
                  ),
                  Row(
                    children: [
                      const Text('شدة الاهتزاز'),
                      Expanded(
                        child: Slider(
                          value: s.vibrationIntensity,
                          min: 0,
                          max: 1,
                          onChanged: (v) => controller.updateSettings(
                              s.copyWith(vibrationIntensity: v)),
                        ),
                      ),
                    ],
                  ),
                  const Text(
                    'عند إتمام الهدف تسمع صوتاً مختلفاً (نغمتان) مع اهتزاز أطول.',
                    style: TextStyle(fontSize: 13),
                  ),
                ]),
                _section(context, 'العد التلقائي', [
                  const Text('السرعة الافتراضية (ثوانٍ بين كل تسبيحة)'),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final option in [0.5, 1.0, 2.0])
                        ChoiceChip(
                          label: IgnorePointer(child: Text(
                              '${formatDecimal(option, useArabicDigits: useAr)} ث')),
                          selected:
                              (s.defaultAutoInterval - option).abs() < 0.01,
                          onSelected: (_) => controller.setAutoInterval(option),
                        ),
                      ChoiceChip(
                        label: const IgnorePointer(child: Text('مخصص')),
                        selected: ![0.5, 1.0, 2.0]
                            .contains(s.defaultAutoInterval),
                        onSelected: (_) =>
                            _customIntervalDialog(context, controller),
                      ),
                    ],
                  ),
                ]),
                _section(context, 'العداد المصغر', [
                  ListenableBuilder(
                    listenable: controller.mini,
                    builder: (context, _) => SwitchListTile(
                      title: const Text('العداد العائم فوق التطبيقات'),
                      subtitle: Text(controller.mini.statusText),
                      value: s.floatEnabled,
                      onChanged: (v) async {
                        final err = await controller.setFloatEnabled(v);
                        if (err != null && context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(err)),
                          );
                        }
                      },
                    ),
                  ),
                  Padding(
                    padding:
                        const EdgeInsets.only(top: 4, bottom: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('حجم النافذة العائمة'),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          children: [
                            ChoiceChip(
                              label: const IgnorePointer(
                                  child: Text('صغير')),
                              selected:
                                  s.miniPipSize == MiniPipSize.small,
                              onSelected: (_) =>
                                  controller.updateSettings(
                                      s.copyWith(
                                          miniPipSize:
                                              MiniPipSize.small)),
                            ),
                            ChoiceChip(
                              label: const IgnorePointer(
                                  child: Text('متوسط')),
                              selected:
                                  s.miniPipSize == MiniPipSize.medium,
                              onSelected: (_) =>
                                  controller.updateSettings(
                                      s.copyWith(
                                          miniPipSize:
                                              MiniPipSize.medium)),
                            ),
                            ChoiceChip(
                              label: const IgnorePointer(
                                  child: Text('كبير')),
                              selected:
                                  s.miniPipSize == MiniPipSize.large,
                              onSelected: (_) =>
                                  controller.updateSettings(
                                      s.copyWith(
                                          miniPipSize:
                                              MiniPipSize.large)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          isAndroidApp
                              ? 'صغير 250×210 • متوسط 310×260 • كبير 370×310. يسري فوراً على النافذة المفتوحة، ويمكنك تغييره أيضاً من داخل النافذة نفسها (ص/م/ك)، وسحب النافذة من الشريط العلوي'
                              : 'صغير: عريضة قصيرة • متوسط: 4:3 • كبير: مربعة وهي الأكبر. يسري عند الفتح التالي، ويمكنك تكبير النافذة بإصبعين أو بضغطتين',
                          style: const TextStyle(fontSize: 13, height: 1.6),
                        ),
                      ],
                    ),
                  ),
                  SwitchListTile(
                    title: const Text('بالون عائم داخل التطبيق'),
                    subtitle: const Text(
                        'بالون صغير قابل للسحب يظهر على كل شاشات التطبيق'),
                    value: s.bubbleEnabled,
                    onChanged: (v) => controller.updateSettings(
                        s.copyWith(bubbleEnabled: v)),
                  ),
                  SwitchListTile(
                    title: const Text('الشاشة منورة أثناء العد'),
                    subtitle: Text(controller.wakeLock.supported
                        ? (controller.wakeLock.isHeld
                            ? 'مفعّل الآن أثناء الجلسة'
                            : 'مدعوم في هذا المتصفح')
                        : 'غير مدعوم في هذا المتصفح — الميزة متعطلة بهدوء'),
                    value: s.wakeLockEnabled,
                    onChanged: (v) => controller.updateSettings(
                        s.copyWith(wakeLockEnabled: v)),
                  ),
                  // بطاقة صلاحيات أندرويد — تظهر في التطبيق المثبت (APK) فقط.
                  if (controller.mini.androidMode)
                    _AndroidPermissionsCard(controller: controller),
                  const Text(
                    'ملاحظة صادقة: على أندرويد يظهر العداد في نافذة عائمة فوق التطبيقات، ولو متصفحك لا يدعمها يظهر إشعار ثابت بدلاً منها. إذن الإشعارات يُطلب فقط لما تشغّل العداد العائم، ولا توجد أي تذكيرات مجدولة.',
                    style: TextStyle(fontSize: 13, height: 1.6),
                  ),
                ]),
                _section(context, 'الأهداف', [
                  Row(
                    children: [
                      const Expanded(child: Text('الهدف اليومي (تسبيحة)')),
                      SizedBox(
                        width: 110,
                        child: TextFormField(
                          initialValue:
                              '${s.dailyGoal}',
                          keyboardType: TextInputType.number,
                          textAlign: TextAlign.center,
                          decoration: const InputDecoration(
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          onFieldSubmitted: (v) {
                            final parsed = parsePositiveInt(v,
                                min: 10,
                                max: 100000,
                                fieldName: 'الهدف اليومي');
                            if (!parsed.isOk) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text(parsed.error!)));
                              return;
                            }
                            controller.updateSettings(
                                s.copyWith(dailyGoal: parsed.value));
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'هدفك اليوم: ${formatCount(controller.daily.totalOn(DateTime.now()), useArabicDigits: useAr)} / ${formatCount(s.dailyGoal, useArabicDigits: useAr)} — أيام متتالية: ${formatCount(controller.daily.currentStreak(), useArabicDigits: useAr)}',
                  ),
                ]),
                _section(context, 'التثبيت', [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      WebApis.isStandalone
                          ? Icons.check_circle
                          : Icons.phone_android,
                      color: WebApis.isStandalone ? Colors.green : null,
                    ),
                    title: IgnorePointer(child: Text(WebApis.isStandalone
                        ? 'التطبيق مثبّت ويعمل ملء الشاشة'
                        : 'التطبيق يعمل في المتصفح فقط')),
                    subtitle: IgnorePointer(child: Text(WebApis.isStandalone
                        ? 'حالة: مثبّت'
                        : 'ثبّته عشان يفتح بسرعة ويشتغل أوفلاين')),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: WebApis.installAvailable.value
                              ? () => WebApis.promptInstall()
                              : null,
                          icon: const Icon(Icons.install_mobile),
                          label: const IgnorePointer(child: Text('ثبّت التطبيق')),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => showInstallHelp(context),
                          child: const IgnorePointer(child: Text('خطوات التثبيت')),
                        ),
                      ),
                    ],
                  ),
                ]),
                _section(context, 'البيانات', [
                  if (s.lastBackupAt != null)
                    Text(
                      'آخر نسخة احتياطية: ${formatDateAr(DateTime.tryParse(s.lastBackupAt!) ?? DateTime.now(), useArabicDigits: useAr)}',
                    ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () async {
                            await controller.exportBackup();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content: Text(
                                        'تم تصدير نسخة احتياطية (ملف JSON)')),
                              );
                            }
                          },
                          icon: const Icon(Icons.download),
                          label: const IgnorePointer(child: Text('تصدير نسخة احتياطية')),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _importBackup(context, controller),
                          icon: const Icon(Icons.upload),
                          label: const IgnorePointer(child: Text('استيراد نسخة احتياطية')),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () => _clearAllDialog(context, controller),
                    icon: const Icon(Icons.delete_forever, color: Colors.red),
                    label: const IgnorePointer(child: Text('مسح كل البيانات',
                        style: TextStyle(color: Colors.red))),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'حجم البيانات المحفوظة تقريباً: ${(controller.storage.estimateSizeBytes() / 1024).toStringAsFixed(1)} ك.ب من حد ~٥ م.ب',
                    style: const TextStyle(fontSize: 13),
                  ),
                ]),
                _section(context, 'حول التطبيق', [
                  const Text('الإصدار: ١.٠.٠+١',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  const Text(
                    'البيانات على جهازك بس، مفيش حساب ومفيش سيرفر.',
                    style: TextStyle(fontSize: 15),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'يعمل أوفلاين بالكامل، كل بياناتك على جهازك فقط، بدون حساب وبدون إنترنت.',
                    style: TextStyle(fontSize: 14, height: 1.6),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'العدّ التلقائي في الخلفية (نسخة الويب)',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'في نسخة الويب، المتصفح بيجمّد المؤقت لما التبويب يتقفل أو يروح للخلفية، فالعدّاد مش بيشتغل لحظياً والمتصفح مقفول. اللي بنعمله بدل كده: لما ترجع بنحسب التسبيحات اللي كان المفروض تحصل من وقت الغياب ونكمّلها لك. العدّ الحقيقي لحظة بلحظة في الخلفية بيحتاج نسخة من التطبيق خارج المتصفح.',
                    style: TextStyle(fontSize: 14, height: 1.7),
                  ),
                  const SizedBox(height: 16),
                  OutlinedButton(
                    onPressed: () async {
                      await controller.updateSettings(const AppSettings());
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              content: Text('تمت إعادة الإعدادات للافتراضي')),
                        );
                      }
                    },
                    child: const IgnorePointer(child: Text('إعادة الإعدادات للافتراضي')),
                  ),
                ]),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _warningCard(BuildContext context, String text) {
    return Card(
      color: Theme.of(context).colorScheme.errorContainer,
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            const Icon(Icons.warning),
            const SizedBox(width: 10),
            Expanded(child: Text(text)),
          ],
        ),
      ),
    );
  }

  Widget _section(BuildContext context, String title, List<Widget> children) {
    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: const TextStyle(
                    fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _radioRow<T>(
    BuildContext context, {
    required String label,
    required T value,
    required Map<T, String> options,
    required ValueChanged<T> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
        Wrap(
          spacing: 4,
          children: [
            for (final entry in options.entries)
              ChoiceChip(
                label: IgnorePointer(child: Text(entry.value)),
                selected: value == entry.key,
                onSelected: (_) => onChanged(entry.key),
              ),
          ],
        ),
      ],
    );
  }

  Future<void> _customIntervalDialog(
      BuildContext context, CounterController controller) async {
    final textController = TextEditingController(
        text: '${controller.settings.defaultAutoInterval}');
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
    if (ok == true && context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('تم حفظ الفاصل')));
    }
  }

  Future<void> _importBackup(
      BuildContext context, CounterController controller) async {
    final raw = await WebApis.pickTextFile();
    if (raw == null) return;
    final error = await controller.importBackupFromText(raw);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error ?? 'تم استيراد النسخة الاحتياطية بنجاح'),
        ),
      );
    }
  }

  Future<void> _clearAllDialog(
      BuildContext context, CounterController controller) async {
    // الخطوة 1: تأكيد أول.
    final step1 = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('مسح كل البيانات؟'),
        content: const Text(
            'سيتم مسح العداد والأذكار المخصصة والإحصائيات والجلسات والإعدادات نهائياً من جهازك.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const IgnorePointer(child: Text('إلغاء')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const IgnorePointer(child: Text('متابعة')),
          ),
        ],
      ),
    );
    if (step1 != true || !context.mounted) return;
    // الخطوة 2: تأكيد أخير + نسخة احتياطية تلقائية قبل المسح.
    final step2 = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تأكيد أخير'),
        content: const Text(
            'قبل المسح، سيتم تحميل نسخة احتياطية (ملف JSON) تلقائياً حتى تستطيع استرجاع بياناتك لاحقاً. هل أنت متأكد تماماً؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const IgnorePointer(child: Text('إلغاء')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const IgnorePointer(child: Text('امسح كل حاجة')),
          ),
        ],
      ),
    );
    if (step2 != true || !context.mounted) return;
    await controller.clearAllData();
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('تم مسح كل البيانات، وتم تحميل نسخة احتياطية قبل المسح')),
      );
    }
  }
}

/// بطاقة صلاحيات أندرويد — تظهر في التطبيق المثبت (APK) فقط.
/// ثلاث صلاحيات مستقلة: العرض فوق التطبيقات (لازمة للنافذة العائمة)،
/// الإشعارات (أندرويد 13+، للإشعار الثابت)، وإعفاء تحسين البطارية
/// (حتى تستمر الخدمة الأمامية في الخلفية). عند الرفض تتعطل الميزة
/// المرتبطة بهدوء ويبقى التطبيق شغالاً — البطاقة تعرض الحالة بوضوح
/// وتسمح بإعادة الطلب في أي وقت.
class _AndroidPermissionsCard extends StatefulWidget {
  final CounterController controller;
  const _AndroidPermissionsCard({required this.controller});

  @override
  State<_AndroidPermissionsCard> createState() =>
      _AndroidPermissionsCardState();
}

class _AndroidPermissionsCardState extends State<_AndroidPermissionsCard> {
  bool? _overlayGranted;
  bool? _notifGranted;
  bool? _batteryIgnored;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final android = widget.controller.mini.android;
    final overlay = await android.checkOverlayPermission();
    final notif = await android.checkNotificationPermission();
    final battery = await android.checkBatteryOptimizationIgnored();
    if (!mounted) return;
    setState(() {
      _overlayGranted = overlay;
      _notifGranted = notif;
      _batteryIgnored = battery;
    });
  }

  Future<void> _run(Future<bool> Function() action) async {
    await action();
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final android = widget.controller.mini.android;
    return Card(
      margin: const EdgeInsets.only(top: 8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Text(
                'صلاحيات أندرويد',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
            ),
            _row(
              title: 'العرض فوق التطبيقات',
              status: _overlayGranted == null
                  ? 'جارٍ الفحص…'
                  : _overlayGranted!
                      ? 'ممنوح — النافذة العائمة تظهر فوق التطبيقات'
                      : 'غير ممنوح — النافذة العائمة لن تظهر',
              granted: _overlayGranted == true,
              actionLabel: 'فتح الإعدادات',
              onAction: () => _run(android.requestOverlayPermission),
            ),
            _row(
              title: 'الإشعارات',
              status: _notifGranted == null
                  ? 'جارٍ الفحص…'
                  : _notifGranted!
                      ? 'ممنوح — الإشعار الثابت يظهر في شريط الإشعارات'
                      : 'غير ممنوح — الإشعار الثابت قد لا يظهر',
              granted: _notifGranted == true,
              actionLabel: 'طلب الإذن',
              onAction: () => _run(android.requestNotificationPermission),
            ),
            _row(
              title: 'تجاهل تحسين البطارية',
              status: _batteryIgnored == null
                  ? 'جارٍ الفحص…'
                  : _batteryIgnored!
                      ? 'مُعفى — الخدمة تستمر في الخلفية'
                      : 'غير مُعفى — النظام قد يوقف الخدمة لتوفير البطارية',
              granted: _batteryIgnored == true,
              actionLabel: 'فتح الإعدادات',
              onAction: () => _run(android.openBatteryOptimizationSettings),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row({
    required String title,
    required String status,
    required bool granted,
    required String actionLabel,
    required VoidCallback onAction,
  }) {
    return ListTile(
      leading: Icon(
        granted ? Icons.check_circle : Icons.warning_amber,
        color: granted ? Colors.green : Colors.orange,
      ),
      title: Text(title),
      subtitle: Text(status),
      trailing: TextButton(
        onPressed: onAction,
        child: IgnorePointer(child: Text(actionLabel)),
      ),
    );
  }
}
