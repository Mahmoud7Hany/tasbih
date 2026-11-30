// الجلسة المتسلسلة المخصصة — Custom sequential session setup.
// اختر أذكاراً من القائمة، ولكل ذكر عدد؛ عند انتهاء ذكر ينتقل
// التطبيق تلقائياً للذكر التالي.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/utils/arabic_numbers.dart';
import '../../core/utils/validators.dart';
import '../../data/models/dhikr.dart';
import '../counter/counter_controller.dart';

class SessionModeScreen extends StatefulWidget {
  const SessionModeScreen({super.key});

  @override
  State<SessionModeScreen> createState() => _SessionModeScreenState();
}

class _SessionModeScreenState extends State<SessionModeScreen> {
  final Map<String, int> _selected = {};
  final Map<String, TextEditingController> _countControllers = {};

  @override
  void dispose() {
    for (final c in _countControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<CounterController>();
    return Scaffold(
      appBar: AppBar(title: const Text('جلسة متسلسلة مخصصة')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'اختار الأذكار بالترتيب، ولكل ذكر عدد. عند انتهاء ذكر ينتقل التطبيق تلقائياً للذكر اللي بعده.',
            style: TextStyle(fontSize: 15, height: 1.6),
          ),
          const SizedBox(height: 16),
          for (final dhikr in controller.dhikrs)
            _DhikrPickTile(
              dhikr: dhikr,
              selected: _selected.containsKey(dhikr.id),
              countController: _countControllers.putIfAbsent(
                dhikr.id,
                () => TextEditingController(
                    text: dhikr.target == 0 ? '33' : '${dhikr.target}'),
              ),
              onToggle: (on) {
                setState(() {
                  if (on) {
                    _selected[dhikr.id] = dhikr.target == 0 ? 33 : dhikr.target;
                  } else {
                    _selected.remove(dhikr.id);
                  }
                });
              },
            ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _selected.isEmpty
                ? null
                : () async {
                    final items = <SessionItem>[];
                    for (final entry in _selected.entries) {
                      final raw = _countControllers[entry.key]?.text ?? '';
                      final parsed = parsePositiveInt(raw,
                          min: 1, max: 1000000, fieldName: 'العدد');
                      if (!parsed.isOk) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(parsed.error!)),
                        );
                        return;
                      }
                      items.add(SessionItem(
                          dhikrId: entry.key, count: parsed.value!));
                    }
                    await controller.startSession(items);
                    if (context.mounted) {
                      Navigator.of(context)
                        ..pop()
                        ..pop();
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                            content: Text('بدأت الجلسة المتسلسلة')),
                      );
                    }
                  },
            icon: const Icon(Icons.play_arrow),
            label: IgnorePointer(child: Text(
                'ابدأ الجلسة (${_selected.length} أذكار)')),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

class _DhikrPickTile extends StatelessWidget {
  final Dhikr dhikr;
  final bool selected;
  final TextEditingController countController;
  final ValueChanged<bool> onToggle;

  const _DhikrPickTile({
    required this.dhikr,
    required this.selected,
    required this.countController,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: CheckboxListTile(
        value: selected,
        onChanged: (v) => onToggle(v ?? false),
        title: Text(dhikr.textAr, style: const TextStyle(fontSize: 18)),
        subtitle: selected
            ? Row(
                children: [
                  const Text('العدد: '),
                  SizedBox(
                    width: 90,
                    child: TextField(
                      controller: countController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              )
            : Text(
                'الهدف الافتراضي: ${dhikr.target == 0 ? 'مفتوح' : formatCount(dhikr.target, useArabicDigits: true)}'),
      ),
    );
  }
}
