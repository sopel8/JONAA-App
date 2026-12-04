import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/providers.dart';

/// 3-step calibration wizard (J6): tare empty → known amount → check.
class CalibrationScreen extends ConsumerStatefulWidget {
  const CalibrationScreen({super.key});

  @override
  ConsumerState<CalibrationScreen> createState() => _CalibrationScreenState();
}

class _CalibrationScreenState extends ConsumerState<CalibrationScreen> {
  int _step = 0;
  bool _busy = false;
  final _capacity = TextEditingController(text: '500');

  @override
  void dispose() {
    _capacity.dispose();
    super.dispose();
  }

  Future<void> _do(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
      if (mounted) setState(() => _step++);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final device = ref.watch(deviceServiceProvider);
    final reading = ref.watch(bottleReadingProvider).valueOrNull;

    return Scaffold(
      appBar: AppBar(title: const Text('Calibrate bottle')),
      body: Stepper(
        currentStep: _step.clamp(0, 2),
        controlsBuilder: (context, details) => const SizedBox.shrink(),
        steps: [
          Step(
            title: const Text('Put the empty bottle on the sleeve'),
            isActive: _step >= 0,
            state: _step > 0 ? StepState.complete : StepState.indexed,
            content: Align(
              alignment: Alignment.centerLeft,
              child: FilledButton(
                onPressed: _busy ? null : () => _do(device.calibrateEmpty),
                child: const Text('It is empty (tare)'),
              ),
            ),
          ),
          Step(
            title: const Text('Add a known amount of water'),
            isActive: _step >= 1,
            state: _step > 1 ? StepState.complete : StepState.indexed,
            content: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _capacity,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Water now in the bottle (ml)', helperText: 'e.g. pour in 500 ml with a measuring jug'),
                ),
                const SizedBox(height: Gap.m),
                FilledButton(
                  onPressed: _busy
                      ? null
                      : () {
                          final ml = int.tryParse(_capacity.text.trim());
                          if (ml == null || ml <= 0 || ml > 5000) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Enter an amount between 1 and 5000 ml')),
                            );
                            return;
                          }
                          _do(() => device.calibrateFull(ml));
                        },
                  child: const Text('Calibrate'),
                ),
              ],
            ),
          ),
          Step(
            title: const Text('Check'),
            isActive: _step >= 2,
            content: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  reading == null ? 'Waiting for a reading…' : 'The bottle now reads ${reading.volumeMl} ml.',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: Gap.s),
                const Text('Pour some out: the number should drop by about the same amount.'),
                const SizedBox(height: Gap.m),
                OutlinedButton(onPressed: () => setState(() => _step = 0), child: const Text('Start again')),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
