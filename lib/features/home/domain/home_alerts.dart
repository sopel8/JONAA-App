import '../../../core/models/bottle_reading.dart';
import '../../../core/models/drink_event.dart';

enum AlertKind { goalReached, behindPace, drinkReminder, bottleLow, waterWarm, batteryLow }

enum AlertLevel { warning, info, success }

/// One in-app notification on the Today screen.
class HomeAlert {
  const HomeAlert(this.kind, this.level, this.title, this.message);

  final AlertKind kind;
  final AlertLevel level;
  final String title;
  final String message;

  @override
  String toString() => 'HomeAlert($kind, $title: $message)';
}

/// Rules for the Today screen's notifications. Pure, so it's easy to test.
///
/// TODO(Nathan): read the thresholds and waking hours from reminder settings,
/// and send the drink reminder as a real (push) notification too.
abstract final class AlertRules {
  /// Reminders only between these hours (24 h clock).
  static const dayStartHour = 8;
  static const dayEndHour = 22;

  static const remindAfter = Duration(minutes: 60);
  static const behindPaceMl = 250;
  static const lowBottleMl = 100;
  static const warmWaterC = 25.0;
  static const lowBatteryPercent = 20;
}

/// Works out which notifications to show right now, most important first.
List<HomeAlert> buildHomeAlerts({
  required DateTime now,
  required int goalMl,
  required List<DrinkEvent> todayDrinks,
  required bool connected,
  BottleReading? reading,
}) {
  final alerts = <HomeAlert>[];
  final total = todayDrinks.fold<int>(0, (sum, d) => sum + d.amountMl);
  final dayStart = DateTime(now.year, now.month, now.day, AlertRules.dayStartHour);
  final awake = now.hour >= AlertRules.dayStartHour && now.hour < AlertRules.dayEndHour;
  final goalMet = goalMl > 0 && total >= goalMl;

  if (goalMet) {
    alerts.add(HomeAlert(AlertKind.goalReached, AlertLevel.success, 'Daily goal reached',
        '${formatVolume(total)} today. Nice work!'));
  } else if (awake && goalMl > 0) {
    // Where you'd be if you spread the goal evenly over the waking day.
    const dayMinutes = (AlertRules.dayEndHour - AlertRules.dayStartHour) * 60;
    final expected = goalMl * now.difference(dayStart).inMinutes / dayMinutes;
    final behind = expected - total;
    if (behind >= AlertRules.behindPaceMl) {
      final rounded = (behind / 50).round() * 50;
      alerts.add(HomeAlert(AlertKind.behindPace, AlertLevel.warning, 'Behind pace',
          "You're about $rounded ml behind for this time of day."));
    }
  }

  if (awake && !goalMet) {
    if (todayDrinks.isEmpty) {
      if (now.difference(dayStart) >= AlertRules.remindAfter) {
        alerts.add(const HomeAlert(AlertKind.drinkReminder, AlertLevel.info, 'Time for a drink',
            'Nothing logged yet today.'));
      }
    } else {
      final last = todayDrinks.map((d) => d.timestamp).reduce((a, b) => a.isAfter(b) ? a : b);
      final since = now.difference(last);
      if (since >= AlertRules.remindAfter) {
        alerts.add(HomeAlert(AlertKind.drinkReminder, AlertLevel.info, 'Time for a drink',
            'Your last drink was ${formatDuration(since)} ago.'));
      }
    }
  }

  if (connected && reading != null) {
    // 0 ml is what the bottle reports while it's lifted off the sleeve, so
    // don't nag in the middle of a sip.
    if (reading.volumeMl > 0 && reading.volumeMl <= AlertRules.lowBottleMl) {
      alerts.add(HomeAlert(AlertKind.bottleLow, AlertLevel.warning, 'Bottle almost empty',
          'Only ${reading.volumeMl} ml left. Time to refill.'));
    }
    if (reading.temperatureC >= AlertRules.warmWaterC) {
      alerts.add(HomeAlert(AlertKind.waterWarm, AlertLevel.info, 'Water is getting warm',
          "It's ${reading.temperatureC.toStringAsFixed(1)} °C. Add ice or refill with cold water."));
    }
    final battery = reading.batteryPercent;
    if (battery != null && battery <= AlertRules.lowBatteryPercent) {
      alerts.add(HomeAlert(AlertKind.batteryLow, AlertLevel.warning, 'Bottle battery low',
          '$battery % left. Charge it soon.'));
    }
  }

  // Warnings first, then info, then good news (keeping the order within each).
  return [for (final level in AlertLevel.values) ...alerts.where((a) => a.level == level)];
}

/// 850 → "850 ml", 1250 → "1.25 L".
String formatVolume(int ml) =>
    ml < 1000 ? '$ml ml' : '${(ml / 1000).toStringAsFixed(ml % 100 == 0 ? 1 : 2)} L';

/// 45 min → "45 min", 95 min → "1 h 35 min".
String formatDuration(Duration d) {
  final m = d.inMinutes;
  if (m < 60) return '$m min';
  return m % 60 == 0 ? '${m ~/ 60} h' : '${m ~/ 60} h ${m % 60} min';
}
