// قائمة الأذكار — Dhikr list screen.
// إضافة ذكر مخصص وتعديله وحذفه وإعادة ترتيبه (سحب)، مع هدف لكل ذكر.
// وجلستا الصباح والمساء والجلسة المخصصة من هنا أيضاً.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/utils/validators.dart';
import '../../data/models/dhikr.dart';
import '../counter/counter_controller.dart';
import 'session_mode.dart';

class DhikrListScreen extends StatelessWidget {
  const DhikrListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<CounterController>();
    return Scaffold(
      appBar: AppBar(title: const Text('الأذكار')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showDhikrDialog(context, controller, null),
        icon: const Icon(Icons.add),
        label: const Text('أضف ذكراً'),
      ),
      body: SingleChildScrollView(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('جلسات جاهزة',
                          style: TextStyle(
                              fontSize: 17, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: () async {
                                await controller
                                    .startSession(controller.morningSession());
                                if (context.mounted) {
                                  Navigator.of(context).pop();
                                }
                              },
                              icon: const Icon(Icons.wb_sunny),
                              label: const IgnorePointer(child: Text('أذكار الصباح')),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: () async {
                                await controller
                                    .startSession(controller.eveningSession());
                                if (context.mounted) {
                                  Navigator.of(context).pop();
                                }
                              },
                              icon: const Icon(Icons.nights_stay),
                              label: const IgnorePointer(child: Text('أذكار المساء')),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                                builder: (_) => const SessionModeScreen()),
                          );
                        },
                        icon: const Icon(Icons.playlist_play),
                        label: const IgnorePointer(child: Text('جلسة متسلسلة مخصصة')),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Icon(Icons.drag_handle, size: 18),
                  SizedBox(width: 6),
                  Text('اسحب من المقبض لإعادة الترتيب',
                      style: TextStyle(fontSize: 13)),
                ],
              ),
            ),
            const SizedBox(height: 8),
            ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: controller.dhikrs.length,
              onReorder: (oldIndex, newIndex) =>
                  controller.reorderDhikrs(oldIndex, newIndex),
              itemBuilder: (context, index) {
                final dhikr = controller.dhikrs[index];
                final isCurrent = dhikr.id == controller.currentDhikrId;
                return Card(
                  key: ValueKey(dhikr.id),
                  margin:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  color: isCurrent
                      ? Theme.of(context).colorScheme.primaryContainer
                      : null,
                  child: ListTile(
                    leading: const Icon(Icons.drag_handle),
                    title: IgnorePointer(child: Text(dhikr.textAr,
                        style: const TextStyle(fontSize: 18))),
                    subtitle: IgnorePointer(child: Text(
                      dhikr.target == 0
                          ? 'عداد مفتوح'
                          : 'الهدف: ${dhikr.target}',
                    )),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (isCurrent)
                          const Icon(Icons.check_circle,
                              color: Colors.green),
                        IconButton(
                          tooltip: 'تعديل الذكر',
                          icon: const Icon(Icons.edit),
                          onPressed: () => _showDhikrDialog(
                              context, controller, dhikr),
                        ),
                        IconButton(
                          tooltip: 'حذف الذكر',
                          icon: const Icon(Icons.delete),
                          onPressed: () => _confirmDelete(
                              context, controller, dhikr),
                        ),
                      ],
                    ),
                    onTap: () async {
                      await controller.selectDhikr(dhikr.id);
                      if (context.mounted) Navigator.of(context).pop();
                    },
                  ),
                );
              },
            ),
            const SizedBox(height: 90),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context,
      CounterController controller, Dhikr dhikr) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف الذكر؟'),
        content: Text('سيتم حذف «${dhikr.textAr}» نهائياً.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const IgnorePointer(child: Text('إلغاء')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const IgnorePointer(child: Text('حذف')),
          ),
        ],
      ),
    );
    if (ok == true) {
      await controller.deleteDhikr(dhikr.id);
    }
  }

  Future<void> _showDhikrDialog(BuildContext context,
      CounterController controller, Dhikr? existing) async {
    final textController =
        TextEditingController(text: existing?.textAr ?? '');
    int target = existing?.target ?? 33;
    String? customTarget;
    String? error;
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) {
          return AlertDialog(
            title: Text(existing == null ? 'أضف ذكراً' : 'تعديل الذكر'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: textController,
                    autofocus: true,
                    decoration: const InputDecoration(
                      labelText: 'نص الذكر',
                      hintText: 'مثال: سبحان الله',
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text('الهدف',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final option in [33, 99, 100, 0])
                        ChoiceChip(
                          label: IgnorePointer(child: Text(option == 0
                              ? 'مفتوح'
                              : option.toString())),
                          selected: target == option,
                          onSelected: (_) =>
                              setState(() => target = option),
                        ),
                      ChoiceChip(
                        label: const IgnorePointer(child: Text('مخصص')),
                        selected: target == -1,
                        onSelected: (_) => setState(() => target = -1),
                      ),
                    ],
                  ),
                  if (target == -1) ...[
                    const SizedBox(height: 10),
                    TextField(
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'عدد مخصص (١ - ١٠٠٠٠٠٠)',
                        hintText: 'مثال: ٥٠٠',
                      ),
                      onChanged: (v) => customTarget = v,
                    ),
                  ],
                  if (error != null) ...[
                    const SizedBox(height: 10),
                    Text(error!,
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error)),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const IgnorePointer(child: Text('إلغاء')),
              ),
              FilledButton(
                onPressed: () {
                  final textResult =
                      parseDhikrText(textController.text);
                  if (!textResult.isOk) {
                    setState(() => error = textResult.error);
                    return;
                  }
                  var finalTarget = target;
                  if (target == -1) {
                    final parsed = parsePositiveInt(customTarget ?? '',
                        min: 1, max: 1000000, fieldName: 'الهدف');
                    if (!parsed.isOk) {
                      setState(() => error = parsed.error);
                      return;
                    }
                    finalTarget = parsed.value!;
                  }
                  if (existing == null) {
                    controller.addDhikr(textResult.value!, finalTarget);
                  } else {
                    controller.updateDhikr(
                        existing.id, textResult.value!, finalTarget);
                  }
                  Navigator.of(context).pop(true);
                },
                child: const IgnorePointer(child: Text('حفظ')),
              ),
            ],
          );
        },
      ),
    );
    if (result == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم الحفظ')),
      );
    }
  }
}
