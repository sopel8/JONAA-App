import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/device/data/ble_device_service.dart';
import '../features/device/data/device_service.dart';
import '../features/device/data/drink_sync.dart';
import '../features/device/data/mock_device_service.dart';
import '../features/hydration/data/drink_repository.dart';
import '../features/stats/domain/week_summary.dart';
import 'models/bottle_reading.dart';
import 'models/drink_event.dart';

/// `flutter run --dart-define=MOCK=true` uses the fake bottle.
const useMockDevice = bool.fromEnvironment('MOCK');

final deviceServiceProvider = Provider<DeviceService>((ref) {
  final DeviceService service = useMockDevice ? MockDeviceService() : BleDeviceService();
  ref.onDispose(service.dispose);
  return service;
});

/// TODO(Nathan): swap for the Drift repository when it lands.
final drinkRepositoryProvider = Provider<DrinkRepository>((ref) => InMemoryDrinkRepository());

final drinkSyncProvider = Provider<DrinkSync>((ref) {
  final sync = DrinkSync(ref.watch(deviceServiceProvider), ref.watch(drinkRepositoryProvider))
    ..start();
  ref.onDispose(sync.stop);
  return sync;
});

final connectionStateProvider = StreamProvider<DeviceConnState>(
  (ref) => ref.watch(deviceServiceProvider).connectionState,
);

final bottleReadingProvider = StreamProvider<BottleReading?>((ref) async* {
  final device = ref.watch(deviceServiceProvider);
  yield device.lastReading;
  yield* device.readings;
});

/// TODO(Nathan): comes from UserProfile once onboarding exists.
final dailyGoalProvider = Provider<int>((ref) => 2500);

DateTime startOfDay(DateTime t) => DateTime(t.year, t.month, t.day);

final todayDrinksProvider = StreamProvider<List<DrinkEvent>>((ref) {
  final start = startOfDay(DateTime.now());
  return ref
      .watch(drinkRepositoryProvider)
      .watchDrinks(start, start.add(const Duration(days: 1)));
});

final last7DaysDrinksProvider = StreamProvider<List<DrinkEvent>>((ref) {
  final tomorrow = startOfDay(DateTime.now()).add(const Duration(days: 1));
  return ref
      .watch(drinkRepositoryProvider)
      .watchDrinks(tomorrow.subtract(const Duration(days: 7)), tomorrow);
});

/// Last 7 days totalled per day, for the Today and Stats screens.
final weekSummaryProvider = Provider<WeekSummary>((ref) {
  final drinks = ref.watch(last7DaysDrinksProvider).valueOrNull ?? const <DrinkEvent>[];
  return WeekSummary.fromDrinks(drinks, today: DateTime.now(), goalMl: ref.watch(dailyGoalProvider));
});
