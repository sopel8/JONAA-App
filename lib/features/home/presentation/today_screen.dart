import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/theme.dart';
import '../../../app/widgets/progress_ring.dart';
import '../../../app/widgets/section_header.dart';
import '../../../app/widgets/stat_card.dart';
import '../../../core/models/drink_event.dart';
import '../../../core/providers.dart';
import '../../device/data/device_service.dart';

/// Today tab (plan A3, first version): goal ring, live bottle card, today's drinks.
/// TODO(Airidas): mini stats row, streak, next reminder, celebration.
class TodayScreen extends ConsumerWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final drinks = ref.watch(todayDrinksProvider).valueOrNull ?? const <DrinkEvent>[];
    final goal = ref.watch(dailyGoalProvider);
    final reading = ref.watch(bottleReadingProvider).valueOrNull;
    final state = ref.watch(connectionStateProvider).valueOrNull ?? DeviceConnState.disconnected;
    final total = drinks.fold<int>(0, (sum, d) => sum + d.amountMl);
    final t = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Today')),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Add a drink by hand',
        onPressed: () => _quickAdd(context, ref),
        child: const Icon(Icons.add),
      ),
      body: ListView(
        padding: const EdgeInsets.all(Gap.l),
        children: [
          Center(
            child: ProgressRing(
              progress: goal == 0 ? 0 : total / goal,
              center: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('${(total / 1000).toStringAsFixed(1)} L', style: t.headlineMedium),
                Text('of ${(goal / 1000).toStringAsFixed(1)} L', style: t.bodyMedium),
                Text('${(goal == 0 ? 0 : total * 100 / goal).round()} %', style: t.labelLarge),
              ]),
            ),
          ),
          const SizedBox(height: Gap.l),
          Card(
            child: ListTile(
              leading: Icon(
                state == DeviceConnState.connected ? Icons.bluetooth_connected : Icons.bluetooth_disabled,
                color: state == DeviceConnState.connected ? Colors.green : null,
              ),
              title: Text(state == DeviceConnState.connected
                  ? 'Bottle connected'
                  : 'Bottle not connected'),
              subtitle: reading == null || state != DeviceConnState.connected
                  ? const Text('Tap to pair')
                  : Text('${reading.volumeMl} ml left · ${reading.temperatureC.toStringAsFixed(1)} °C'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.go('/device'),
            ),
          ),
          const SizedBox(height: Gap.s),
          Row(children: [
            Expanded(child: StatCard(title: 'Drinks', value: '${drinks.length}')),
            Expanded(
              child: StatCard(
                title: 'Last drink',
                value: drinks.isEmpty ? '–' : _ago(drinks.last.timestamp),
              ),
            ),
          ]),
          const SectionHeader('Timeline'),
          if (drinks.isEmpty)
            const EmptyState(icon: Icons.water_drop_outlined, message: 'No drinks yet today.')
          else
            for (final d in drinks.reversed)
              ListTile(
                leading: Icon(d.source == DrinkSource.bottle ? Icons.water_drop : Icons.edit_note),
                title: Text('${d.amountMl} ml'),
                subtitle: d.waterTempC == null ? null : Text('${d.waterTempC!.toStringAsFixed(1)} °C'),
                trailing: Text(DateFormat.Hm().format(d.timestamp)),
              ),
        ],
      ),
    );
  }

  static String _ago(DateTime t) {
    final m = DateTime.now().difference(t).inMinutes;
    if (m < 1) return 'now';
    if (m < 60) return '$m min';
    return '${m ~/ 60} h ${m % 60} m';
  }

  /// TODO(Nathan): replace with showQuickAddSheet(context).
  Future<void> _quickAdd(BuildContext context, WidgetRef ref) async {
    final ml = await showModalBottomSheet<int>(
      context: context,
      builder: (context) => SafeArea(
        child: Wrap(children: [
          for (final amount in const [100, 200, 250, 330, 500])
            ListTile(
              leading: const Icon(Icons.local_drink_outlined),
              title: Text('$amount ml'),
              onTap: () => Navigator.pop(context, amount),
            ),
        ]),
      ),
    );
    if (ml == null) return;
    await ref.read(drinkRepositoryProvider).addDrink(
          DrinkEvent(timestamp: DateTime.now(), amountMl: ml, source: DrinkSource.manual),
        );
  }
}
