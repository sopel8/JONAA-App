import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:hydrobottle/features/device/data/drink_sync.dart';
import 'package:hydrobottle/features/device/data/mock_device_service.dart';
import 'package:hydrobottle/features/hydration/data/drink_repository.dart';

void main() {
  late MockDeviceService device;
  late InMemoryDrinkRepository repo;
  late DrinkSync sync;

  setUp(() async {
    device = MockDeviceService(
      readingInterval: const Duration(hours: 1),
      drinkInterval: const Duration(hours: 1),
      random: Random(1),
    );
    repo = InMemoryDrinkRepository();
    sync = DrinkSync(device, repo)..start();
    await device.connect(MockDeviceService.mockId);
  });

  tearDown(() async {
    await sync.stop();
    device.dispose();
  });

  test('saves a drink from the bottle and acks it', () async {
    device.simulateDrink();
    await Future<void>.delayed(Duration.zero);
    await sync.idle;

    final all = await repo.getDrinks(DateTime(2000), DateTime(3000));
    expect(all, hasLength(1));
    expect(device.commandsWritten.last.first, 0x11);
  });

  test('re-sent drinks are not saved twice', () async {
    device.simulateDrink();
    device.simulateDrink();
    await Future<void>.delayed(Duration.zero);
    await sync.idle;

    // Bottle re-sends everything not acked (all acked here, so nothing),
    // then we force a duplicate by re-adding the same events.
    final first = await repo.getDrinks(DateTime(2000), DateTime(3000));
    for (final e in first) {
      await repo.addDrink(e.copyWith(id: null));
    }
    final after = await repo.getDrinks(DateTime(2000), DateTime(3000));
    expect(after, hasLength(2));
  });

  test('saves a temperature sample from readings', () async {
    await Future<void>.delayed(Duration.zero);
    final samples = await repo.getTemperatureSamples(DateTime(2000), DateTime(3000));
    expect(samples, isNotEmpty);
  });
}
