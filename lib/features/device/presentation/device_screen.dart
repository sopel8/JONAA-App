import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../app/widgets/section_header.dart';
import '../../../app/widgets/stat_card.dart';
import '../../../core/providers.dart';
import '../data/device_service.dart';

/// Device tab: pair, live values, sync, calibrate, disconnect.
class DeviceScreen extends ConsumerStatefulWidget {
  const DeviceScreen({super.key});

  @override
  ConsumerState<DeviceScreen> createState() => _DeviceScreenState();
}

class _DeviceScreenState extends ConsumerState<DeviceScreen> {
  bool _busy = false;
  List<FoundDevice> _found = const [];

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Must run straight from the button tap: on the web this opens
  /// Chrome's Bluetooth picker, which browsers only allow after a user gesture.
  Future<void> _pair() => _run(() async {
        final device = ref.read(deviceServiceProvider);
        final found = await device.scan();
        if (!mounted) return;
        if (found.isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('No bottle selected.')),
          );
          return;
        }
        if (found.length == 1) {
          await device.connect(found.single.id);
        } else {
          setState(() => _found = found); // let the user tap one
        }
      });

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(connectionStateProvider).valueOrNull ?? DeviceConnState.disconnected;
    final reading = ref.watch(bottleReadingProvider).valueOrNull;
    final device = ref.watch(deviceServiceProvider);
    final connected = state == DeviceConnState.connected;

    return Scaffold(
      appBar: AppBar(title: const Text('Bottle')),
      body: ListView(
        padding: const EdgeInsets.all(Gap.l),
        children: [
          _StatusCard(state: state, name: device.connectedName, firmware: device.firmwareVersion),
          const SizedBox(height: Gap.m),
          if (!connected) ...[
            FilledButton.icon(
              onPressed: _busy || state == DeviceConnState.connecting ? null : _pair,
              icon: const Icon(Icons.bluetooth_searching),
              label: Text(state == DeviceConnState.connecting ? 'Connecting…' : 'Pair bottle'),
            ),
            if (kIsWeb) ...[
              const SizedBox(height: Gap.s),
              Text(
                'Chrome will show a list of nearby bottles. Pick HydroBottle-XXXX and press Pair. '
                'Works in Chrome or Edge on a laptop or Android phone, not on iPhone.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            for (final d in _found)
              ListTile(
                leading: const Icon(Icons.water_drop_outlined),
                title: Text(d.name),
                subtitle: d.rssi == null ? null : Text('Signal ${d.rssi} dBm'),
                onTap: () => _run(() async {
                  await device.connect(d.id);
                  if (mounted) setState(() => _found = const []);
                }),
              ),
          ],
          if (connected) ...[
            const SectionHeader('Live'),
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              childAspectRatio: 1.1,
              children: [
                StatCard(
                  title: 'Water',
                  icon: Icons.local_drink_outlined,
                  value: reading == null ? '–' : '${reading.volumeMl}',
                  unit: 'ml',
                ),
                StatCard(
                  title: 'Temp',
                  icon: Icons.thermostat,
                  value: reading == null ? '–' : reading.temperatureC.toStringAsFixed(1),
                  unit: '°C',
                ),
                StatCard(
                  title: 'Battery',
                  icon: Icons.battery_std,
                  value: reading?.batteryPercent?.toString() ?? '–',
                  unit: '%',
                ),
              ],
            ),
            const SectionHeader('Actions'),
            ListTile(
              leading: const Icon(Icons.sync),
              title: const Text('Sync drinks now'),
              subtitle: const Text('Fetches drinks the bottle logged while offline'),
              onTap: _busy ? null : () => _run(device.requestDrinkLog),
            ),
            ListTile(
              leading: const Icon(Icons.tune),
              title: const Text('Calibrate'),
              subtitle: const Text('Empty → full, so volume readings are right'),
              onTap: () => context.go('/device/calibrate'),
            ),
            ListTile(
              leading: const Icon(Icons.link_off),
              title: const Text('Disconnect'),
              onTap: _busy ? null : () => _run(device.disconnect),
            ),
          ],
          if (_busy) const Padding(padding: EdgeInsets.all(Gap.l), child: Center(child: CircularProgressIndicator())),
          if (useMockDevice)
            const Padding(
              padding: EdgeInsets.only(top: Gap.l),
              child: Text('Running with the MOCK bottle (--dart-define=MOCK=true).', textAlign: TextAlign.center),
            ),
        ],
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.state, this.name, this.firmware});

  final DeviceConnState state;
  final String? name;
  final String? firmware;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final (label, color, icon) = switch (state) {
      DeviceConnState.connected => ('Connected', Colors.green, Icons.bluetooth_connected),
      DeviceConnState.connecting => ('Connecting…', c.tertiary, Icons.bluetooth_searching),
      DeviceConnState.scanning => ('Looking for bottles…', c.tertiary, Icons.bluetooth_searching),
      DeviceConnState.disconnected => ('Not connected', c.outline, Icons.bluetooth_disabled),
    };
    return Card(
      child: ListTile(
        leading: Icon(icon, color: color, size: 32),
        title: Text(name ?? 'HydroBottle'),
        subtitle: Text([label, if (firmware != null && state == DeviceConnState.connected) 'firmware $firmware'].join(' · ')),
      ),
    );
  }
}
