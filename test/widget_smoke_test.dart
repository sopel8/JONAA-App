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

    expect(find.text('Today'), findsWidgets);
    for (final tab in ['Stats', 'History', 'Device', 'Settings']) {
      expect(find.text(tab), findsOneWidget);
    }
    expect(find.text('Bottle not connected'), findsOneWidget);

    await tester.tap(find.text('Device'));
    await tester.pumpAndSettle();
    expect(find.text('Pair bottle'), findsOneWidget);

    mock.dispose();
  });
}
