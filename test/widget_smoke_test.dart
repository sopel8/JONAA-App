import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hydrobottle/app/router.dart';
import 'package:hydrobottle/core/providers.dart';
import 'package:hydrobottle/features/device/data/mock_device_service.dart';

void main() {
  testWidgets('app starts on Today with 5 tabs (mock bottle)', (tester) async {
    final mock = MockDeviceService(
      readingInterval: const Duration(hours: 1),
      drinkInterval: const Duration(hours: 1),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [deviceServiceProvider.overrideWithValue(mock)],
        child: MaterialApp.router(routerConfig: appRouter),
      ),
    );
    await tester.pumpAndSettle();

    final nav = find.byType(NavigationBar);
    for (final tab in ['Today', 'Stats', 'History', 'Device', 'Settings']) {
      expect(find.descendant(of: nav, matching: find.text(tab)), findsOneWidget);
    }

    // Main screen, top to bottom: bottle readings, stats + notifications, drank today.
    expect(find.text('Water in bottle'), findsOneWidget);
    expect(find.text('Temperature'), findsOneWidget);
    expect(find.text('Bottle not connected'), findsOneWidget);
    expect(find.text('Notifications'), findsOneWidget);
    expect(find.text('See all'), findsOneWidget);
    expect(find.text('Drank today'), findsOneWidget);
    expect(find.text('No drinks yet today.'), findsOneWidget);
    final y = [
      for (final label in ['Water in bottle', 'Notifications', 'Drank today'])
        tester.getTopLeft(find.text(label)).dy,
    ];
    expect(y[0] < y[1] && y[1] < y[2], isTrue);

    await tester.tap(find.descendant(of: nav, matching: find.text('Device')));
    await tester.pumpAndSettle();
    expect(find.text('Pair bottle'), findsOneWidget);

    mock.dispose();
  });
}
