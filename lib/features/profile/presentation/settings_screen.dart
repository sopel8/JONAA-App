import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';

/// Placeholder. TODO(Nathan): profile, goal, reminder settings (plan N-tasks).
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goal = ref.watch(dailyGoalProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(children: [
        ListTile(
          leading: const Icon(Icons.flag_outlined),
          title: const Text('Daily goal'),
          trailing: Text('$goal ml'),
        ),
        const ListTile(
          leading: Icon(Icons.notifications_outlined),
          title: Text('Reminders'),
          subtitle: Text('Coming soon'),
        ),
        const AboutListTile(
          icon: Icon(Icons.info_outline),
          applicationName: 'JONAA',
          applicationVersion: '0.1.0',
        ),
      ]),
    );
  }
}
