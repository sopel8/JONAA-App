import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/widgets/section_header.dart';
import '../../../core/models/drink_event.dart';
import '../../../core/providers.dart';

/// Placeholder: every drink of the last 7 days, newest first.
/// TODO(Airidas): calendar, filters, edit/delete (plan A6).
class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final drinks = ref.watch(last7DaysDrinksProvider).valueOrNull ?? const <DrinkEvent>[];
    final fmt = DateFormat('EEE d MMM, HH:mm');
    return Scaffold(
      appBar: AppBar(title: const Text('History')),
      body: drinks.isEmpty
          ? const EmptyState(icon: Icons.history, message: 'Drinks from the last 7 days show up here.')
          : ListView(children: [
              for (final d in drinks.reversed)
                ListTile(
                  leading: Icon(d.source == DrinkSource.bottle ? Icons.water_drop : Icons.edit_note),
                  title: Text('${d.amountMl} ml'),
                  subtitle: Text(fmt.format(d.timestamp)),
                ),
            ]),
    );
  }
}
