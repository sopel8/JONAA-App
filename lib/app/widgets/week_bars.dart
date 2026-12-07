import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../features/stats/domain/week_summary.dart';
import '../theme.dart';

/// Simple bar per day; full height = daily goal, solid colour = goal met.
/// TODO(Airidas): swap for fl_chart when the Stats screens land (plan A4/A5).
class WeekBars extends StatelessWidget {
  const WeekBars({super.key, required this.week, this.height = 180});

  final WeekSummary week;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final goal = week.goalMl;
    return SizedBox(
      height: height,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final d in week.days)
            Expanded(
              child: Tooltip(
                message: '${DateFormat.MMMEd().format(d.day)}: ${d.ml} ml',
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Gap.xs),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Flexible(
                        child: FractionallySizedBox(
                          heightFactor: goal <= 0 ? 0.02 : (d.ml / goal).clamp(0.02, 1.0).toDouble(),
                          child: Container(
                            decoration: BoxDecoration(
                              color: goal > 0 && d.ml >= goal ? c.primary : c.primaryContainer,
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: Gap.xs),
                      Text(DateFormat.E().format(d.day), style: Theme.of(context).textTheme.labelSmall),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
