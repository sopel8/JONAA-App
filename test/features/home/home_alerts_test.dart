import 'package:flutter_test/flutter_test.dart';
import 'package:hydrobottle/core/models/bottle_reading.dart';
import 'package:hydrobottle/core/models/drink_event.dart';
import 'package:hydrobottle/features/home/domain/home_alerts.dart';
import 'package:hydrobottle/features/stats/domain/week_summary.dart';

DrinkEvent drink(DateTime t, int ml) =>
    DrinkEvent(timestamp: t, amountMl: ml, source: DrinkSource.manual);

BottleReading reading({int ml = 500, double c = 15, int? battery}) =>
    BottleReading(timestamp: DateTime(2026, 12, 7, 12), temperatureC: c, volumeMl: ml, batteryPercent: battery);

List<AlertKind> kinds(List<HomeAlert> a) => [for (final x in a) x.kind];

void main() {
  group('buildHomeAlerts', () {
    test('quiet early in the morning with nothing logged', () {
      final a = buildHomeAlerts(
          now: DateTime(2026, 12, 7, 8, 30), goalMl: 2500, todayDrinks: const [], connected: false);
      expect(a, isEmpty);
    });

    test('reminds and warns about pace at midday with nothing logged', () {
      final a = buildHomeAlerts(
          now: DateTime(2026, 12, 7, 12), goalMl: 2500, todayDrinks: const [], connected: false);
      // Warnings come before info.
      expect(kinds(a), [AlertKind.behindPace, AlertKind.drinkReminder]);
      expect(a.first.message, contains('700 ml')); // 2500 * 4h/14h ≈ 714 → 700
    });

    test('no reminder when the last drink was recent', () {
      final now = DateTime(2026, 12, 7, 12);
      final a = buildHomeAlerts(
        now: now,
        goalMl: 2500,
        todayDrinks: [drink(now.subtract(const Duration(minutes: 20)), 700)],
        connected: false,
      );
      expect(a, isEmpty);
    });

    test('reminder says how long ago the last drink was', () {
      final now = DateTime(2026, 12, 7, 12);
      final a = buildHomeAlerts(
        now: now,
        goalMl: 2500,
        todayDrinks: [drink(now.subtract(const Duration(minutes: 95)), 700)],
        connected: false,
      );
      expect(kinds(a), [AlertKind.drinkReminder]);
      expect(a.single.message, contains('1 h 35 min'));
    });

    test('goal reached replaces reminders', () {
      final now = DateTime(2026, 12, 7, 20);
      final a = buildHomeAlerts(
        now: now,
        goalMl: 2500,
        todayDrinks: [drink(DateTime(2026, 12, 7, 9), 1500), drink(DateTime(2026, 12, 7, 14), 1000)],
        connected: false,
      );
      expect(kinds(a), [AlertKind.goalReached]);
    });

    test('nothing at night', () {
      final a = buildHomeAlerts(
          now: DateTime(2026, 12, 7, 23), goalMl: 2500, todayDrinks: const [], connected: false);
      expect(a, isEmpty);
    });

    test('bottle alerts only when connected', () {
      final r = reading(ml: 60, c: 27.5, battery: 10);
      final night = DateTime(2026, 12, 7, 23);
      expect(
        buildHomeAlerts(now: night, goalMl: 2500, todayDrinks: const [], connected: false, reading: r),
        isEmpty,
      );
      final a = buildHomeAlerts(now: night, goalMl: 2500, todayDrinks: const [], connected: true, reading: r);
      expect(kinds(a), [AlertKind.bottleLow, AlertKind.batteryLow, AlertKind.waterWarm]);
      expect(a.last.message, contains('27.5 °C'));
    });

    test('0 ml (bottle lifted) is not "almost empty"', () {
      final a = buildHomeAlerts(
          now: DateTime(2026, 12, 7, 23),
          goalMl: 2500,
          todayDrinks: const [],
          connected: true,
          reading: reading(ml: 0));
      expect(a, isEmpty);
    });
  });

  group('WeekSummary', () {
    final today = DateTime(2026, 12, 7, 15);

    test('totals per day, average, goal met and streak', () {
      final w = WeekSummary.fromDrinks([
        drink(DateTime(2026, 11, 30, 10), 3000), // 8 days ago: ignored
        drink(DateTime(2026, 12, 3, 10), 2500),
        drink(DateTime(2026, 12, 4, 10), 1000),
        drink(DateTime(2026, 12, 5, 10), 2600),
        drink(DateTime(2026, 12, 6, 10), 1500),
        drink(DateTime(2026, 12, 6, 18), 1200),
        drink(DateTime(2026, 12, 7, 9), 500),
      ], today: today, goalMl: 2500);

      expect(w.days.length, 7);
      expect(w.days.first.day, DateTime(2026, 12, 1));
      expect(w.days.last.day, DateTime(2026, 12, 7));
      expect(w.days.last.ml, 500);
      expect(w.totalMl, 2500 + 1000 + 2600 + 2700 + 500);
      expect(w.averageMl, (9300 / 7).round());
      expect(w.daysGoalMet, 3);
      // Today isn't done yet, so the streak counts the 6th and 5th; the 4th breaks it.
      expect(w.streak, 2);
    });

    test('formatters', () {
      expect(formatVolume(850), '850 ml');
      expect(formatVolume(1250), '1.25 L');
      expect(formatVolume(2500), '2.5 L');
      expect(formatDuration(const Duration(minutes: 45)), '45 min');
      expect(formatDuration(const Duration(minutes: 120)), '2 h');
    });
  });
}
