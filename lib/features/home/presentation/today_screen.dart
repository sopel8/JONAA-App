import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/theme.dart';
import '../../../app/widgets/progress_ring.dart';
import '../../../app/widgets/section_header.dart';
import '../../../app/widgets/stat_card.dart';
import '../../../app/widgets/week_bars.dart';
import '../../../core/models/bottle_reading.dart';
import '../../../core/models/drink_event.dart';
import '../../../core/providers.dart';
import '../../device/data/device_service.dart';
import '../../stats/domain/week_summary.dart';
import '../domain/home_alerts.dart';

/// Main screen, top to bottom:
///  1. live water volume + temperature from the bottle
///  2. stats (last 7 days) and notifications, side by side on wide screens
///  3. how much you've drunk today: goal ring, numbers, timeline
class TodayScreen extends ConsumerStatefulWidget {
  const TodayScreen({super.key});

  @override
  ConsumerState<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends ConsumerState<TodayScreen> {
  /// Redraws every minute so "last drink 5 min ago" and reminders stay fresh
  /// even when no new readings arrive.
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final drinks = ref.watch(todayDrinksProvider).valueOrNull ?? const <DrinkEvent>[];
    final goal = ref.watch(dailyGoalProvider);
    final reading = ref.watch(bottleReadingProvider).valueOrNull;
    final state = ref.watch(connectionStateProvider).valueOrNull ?? DeviceConnState.disconnected;
    final bottleName = ref.watch(deviceServiceProvider).connectedName;
    final week = ref.watch(weekSummaryProvider);
    final connected = state == DeviceConnState.connected;

    final alerts = buildHomeAlerts(
      now: DateTime.now(),
      goalMl: goal,
      todayDrinks: drinks,
      connected: connected,
      reading: reading,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Today')),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Add a drink by hand',
        onPressed: _quickAdd,
        child: const Icon(Icons.add),
      ),
      body: LayoutBuilder(builder: (context, box) {
        final wide = box.maxWidth >= 720;
        final stats = _StatsPanel(week: week);
        final notifications = _NotificationsPanel(alerts: alerts, onDrinkReminder: _quickAdd);
        return SingleChildScrollView(
          // Bottom padding keeps the last drink clear of the + button.
          padding: const EdgeInsets.fromLTRB(Gap.l, Gap.l, Gap.l, 96),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _BottlePanel(state: state, reading: connected ? reading : null, name: bottleName),
                  if (wide)
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(child: stats),
                      const SizedBox(width: Gap.l),
                      Expanded(child: notifications),
                    ])
                  else ...[
                    stats,
                    notifications,
                  ],
                  _DrankTodayPanel(drinks: drinks, goal: goal),
                ],
              ),
            ),
          ),
        );
      }),
    );
  }

  /// TODO(Nathan): replace with showQuickAddSheet(context).
  Future<void> _quickAdd() async {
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

// ── 1. Bottle: volume + temperature ─────────────────────────────────────────

class _BottlePanel extends StatelessWidget {
  const _BottlePanel({required this.state, required this.reading, required this.name});

  final DeviceConnState state;

  /// Null unless connected and a reading has arrived.
  final BottleReading? reading;
  final String? name;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final r = reading;
    final connected = state == DeviceConnState.connected;
    final (statusText, statusIcon) = switch (state) {
      DeviceConnState.connected => ('Bottle connected', Icons.bluetooth_connected),
      DeviceConnState.connecting || DeviceConnState.scanning => ('Connecting to bottle…', Icons.bluetooth_searching),
      DeviceConnState.disconnected => ('Bottle not connected', Icons.bluetooth_disabled),
    };

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: _ReadingTile(
            icon: Icons.water_drop,
            label: 'Water in bottle',
            value: r == null ? '–' : '${r.volumeMl}',
            unit: r == null ? null : 'ml',
            caption: r == null ? 'No live data' : 'Live',
            background: c.primaryContainer,
            foreground: c.onPrimaryContainer,
          ),
        ),
        const SizedBox(width: Gap.s),
        Expanded(
          child: _ReadingTile(
            icon: Icons.thermostat,
            label: 'Temperature',
            value: r == null ? '–' : r.temperatureC.toStringAsFixed(1),
            unit: r == null ? null : '°C',
            caption: r == null ? 'No live data' : _describeTemp(r.temperatureC),
            background: c.secondaryContainer,
            foreground: c.onSecondaryContainer,
          ),
        ),
      ]),
      const SizedBox(height: Gap.xs),
      Card(
        child: ListTile(
          leading: Icon(statusIcon, color: connected ? Colors.green : null),
          title: Text(statusText),
          subtitle: Text(connected ? (name ?? 'Live values update every second') : 'Tap to pair'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.go('/device'),
        ),
      ),
    ]);
  }

  static String _describeTemp(double c) {
    if (c < 10) return 'Cold';
    if (c < 18) return 'Cool';
    if (c < AlertRules.warmWaterC) return 'Room temperature';
    return 'Warm';
  }
}

class _ReadingTile extends StatelessWidget {
  const _ReadingTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.unit,
    required this.caption,
    required this.background,
    required this.foreground,
  });

  final IconData icon;
  final String label;
  final String value;
  final String? unit;
  final String caption;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Card(
      color: background,
      child: Padding(
        padding: const EdgeInsets.all(Gap.l),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(icon, size: 20, color: foreground),
            const SizedBox(width: Gap.xs),
            Flexible(
              child: Text(label,
                  style: t.labelLarge?.copyWith(color: foreground), overflow: TextOverflow.ellipsis),
            ),
          ]),
          const SizedBox(height: Gap.m),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text.rich(TextSpan(children: [
              TextSpan(
                text: value,
                style: t.displaySmall?.copyWith(color: foreground, fontWeight: FontWeight.w600),
              ),
              if (unit != null) TextSpan(text: ' $unit', style: t.titleMedium?.copyWith(color: foreground)),
            ])),
          ),
          const SizedBox(height: Gap.xs),
          Text(caption, style: t.bodySmall?.copyWith(color: foreground)),
        ]),
      ),
    );
  }
}

// ── 2a. Stats ────────────────────────────────────────────────────────────────

class _StatsPanel extends StatelessWidget {
  const _StatsPanel({required this.week});

  final WeekSummary week;

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionHeader(
        'Stats',
        trailing: TextButton(onPressed: () => context.go('/stats'), child: const Text('See all')),
      ),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: StatCard(title: 'Avg / day', value: '${week.averageMl}', unit: 'ml')),
        Expanded(child: StatCard(title: 'Goal met', value: '${week.daysGoalMet}', unit: 'of 7')),
        Expanded(
          child: StatCard(title: 'Streak', value: '${week.streak}', unit: week.streak == 1 ? 'day' : 'days'),
        ),
      ]),
      Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Gap.m, Gap.l, Gap.m, Gap.m),
          child: WeekBars(week: week, height: 96),
        ),
      ),
    ]);
  }
}

// ── 2b. Notifications ────────────────────────────────────────────────────────

class _NotificationsPanel extends StatelessWidget {
  const _NotificationsPanel({required this.alerts, required this.onDrinkReminder});

  final List<HomeAlert> alerts;
  final VoidCallback onDrinkReminder;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionHeader(
        'Notifications',
        trailing: alerts.isEmpty ? null : Badge.count(count: alerts.length),
      ),
      Card(
        child: alerts.isEmpty
            ? const ListTile(
                leading: Icon(Icons.check_circle_outline, color: Colors.green),
                title: Text('All good'),
                subtitle: Text('Nothing needs your attention right now.'),
              )
            : Column(children: [
                for (final (i, a) in alerts.indexed) ...[
                  if (i > 0) const Divider(height: 1, indent: Gap.l, endIndent: Gap.l),
                  ListTile(
                    leading: Icon(_icon(a.kind), color: _colour(a.level, c)),
                    title: Text(a.title),
                    subtitle: Text(a.message),
                    trailing: a.kind == AlertKind.drinkReminder ? const Icon(Icons.add) : null,
                    onTap: a.kind == AlertKind.drinkReminder ? onDrinkReminder : null,
                  ),
                ],
              ]),
      ),
    ]);
  }

  static IconData _icon(AlertKind k) => switch (k) {
        AlertKind.goalReached => Icons.emoji_events_outlined,
        AlertKind.behindPace => Icons.trending_down,
        AlertKind.drinkReminder => Icons.local_drink_outlined,
        AlertKind.bottleLow => Icons.water_drop_outlined,
        AlertKind.waterWarm => Icons.thermostat,
        AlertKind.batteryLow => Icons.battery_alert,
      };

  static Color _colour(AlertLevel l, ColorScheme c) => switch (l) {
        AlertLevel.warning => c.error,
        AlertLevel.info => c.primary,
        AlertLevel.success => Colors.green,
      };
}

// ── 3. Drank today ───────────────────────────────────────────────────────────

class _DrankTodayPanel extends StatelessWidget {
  const _DrankTodayPanel({required this.drinks, required this.goal});

  final List<DrinkEvent> drinks;
  final int goal;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final total = drinks.fold<int>(0, (sum, d) => sum + d.amountMl);
    final percent = goal <= 0 ? 0 : (total * 100 / goal).round();
    final last = drinks.isEmpty
        ? null
        : drinks.map((d) => d.timestamp).reduce((a, b) => a.isAfter(b) ? a : b);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SectionHeader('Drank today'),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(Gap.l),
          child: Row(children: [
            ProgressRing(
              size: 150,
              progress: goal <= 0 ? 0 : total / goal,
              center: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(formatVolume(total), style: t.headlineSmall),
                Text('of ${formatVolume(goal)}', style: t.bodySmall),
                Text('$percent %', style: t.labelLarge),
              ]),
            ),
            const SizedBox(width: Gap.xl),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _Fact(label: 'Drinks', value: '${drinks.length}'),
                _Fact(label: 'Last drink', value: last == null ? '–' : _ago(last)),
                _Fact(label: 'Left to goal', value: formatVolume(math.max(0, goal - total))),
              ]),
            ),
          ]),
        ),
      ),
      if (drinks.isEmpty)
        const EmptyState(icon: Icons.water_drop_outlined, message: 'No drinks yet today.')
      else
        Card(
          child: Column(children: [
            for (final d in drinks.reversed)
              ListTile(
                leading: Icon(d.source == DrinkSource.bottle ? Icons.water_drop : Icons.edit_note),
                title: Text('${d.amountMl} ml'),
                subtitle: Text([
                  d.source == DrinkSource.bottle ? 'From bottle' : 'Added by hand',
                  if (d.waterTempC != null) '${d.waterTempC!.toStringAsFixed(1)} °C',
                ].join(' · ')),
                trailing: Text(DateFormat.Hm().format(d.timestamp)),
              ),
          ]),
        ),
    ]);
  }

  static String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    return d.inMinutes < 1 ? 'Just now' : '${formatDuration(d)} ago';
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Gap.xs),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: t.labelMedium?.copyWith(color: Theme.of(context).colorScheme.outline)),
        Text(value, style: t.titleLarge),
      ]),
    );
  }
}
