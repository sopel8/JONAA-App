import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../app/widgets/section_header.dart';
import '../../../app/widgets/stat_card.dart';
import '../../../app/widgets/week_bars.dart';
import '../../../core/providers.dart';

/// Placeholder: last 7 days as simple bars.
/// TODO(Airidas): StatsService + fl_chart screens (plan A4/A5).
class StatsScreen extends ConsumerWidget {
  const StatsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final week = ref.watch(weekSummaryProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Stats')),
      body: ListView(
        padding: const EdgeInsets.all(Gap.l),
        children: [
          Row(children: [
            Expanded(child: StatCard(title: 'Avg / day', value: '${week.averageMl}', unit: 'ml')),
            Expanded(child: StatCard(title: 'Goal met', value: '${week.daysGoalMet}', unit: 'of 7 days')),
          ]),
          const SectionHeader('Last 7 days'),
          WeekBars(week: week),
        ],
      ),
    );
  }
}
