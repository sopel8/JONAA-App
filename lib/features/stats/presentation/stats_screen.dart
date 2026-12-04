import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/theme.dart';
import '../../../app/widgets/section_header.dart';
import '../../../app/widgets/stat_card.dart';
import '../../../core/providers.dart';

/// Placeholder: last 7 days as simple bars.
/// TODO(Airidas): StatsService + fl_chart screens (plan A4/A5).
class StatsScreen extends ConsumerWidget {
  const StatsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final drinks = ref.watch(last7DaysDrinksProvider).valueOrNull ?? const [];
    final goal = ref.watch(dailyGoalProvider);
    final today = startOfDay(DateTime.now());
    final days = [for (var i = 6; i >= 0; i--) today.subtract(Duration(days: i))];
    final totals = {for (final d in days) d: 0};
    for (final e in drinks) {
      final day = startOfDay(e.timestamp);
      if (totals.containsKey(day)) totals[day] = totals[day]! + e.amountMl;
    }
    final sum = totals.values.fold<int>(0, (a, b) => a + b);
    final met = totals.values.where((v) => v >= goal).length;
    final c = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Stats')),
      body: ListView(
        padding: const EdgeInsets.all(Gap.l),
        children: [
          Row(children: [
            Expanded(child: StatCard(title: 'Avg / day', value: (sum / 7).round().toString(), unit: 'ml')),
            Expanded(child: StatCard(title: 'Goal met', value: '$met', unit: 'of 7 days')),
          ]),
          const SectionHeader('Last 7 days'),
          SizedBox(
            height: 180,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final d in days)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: Gap.xs),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Flexible(
                            child: FractionallySizedBox(
                              heightFactor: goal == 0 ? 0 : (totals[d]! / goal).clamp(0.02, 1.0).toDouble(),
                              child: Container(
                                decoration: BoxDecoration(
                                  color: totals[d]! >= goal ? c.primary : c.primaryContainer,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: Gap.xs),
                          Text(DateFormat.E().format(d), style: Theme.of(context).textTheme.labelSmall),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
