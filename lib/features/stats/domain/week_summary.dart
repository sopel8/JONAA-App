import '../../../core/models/drink_event.dart';

/// Total drunk on one calendar day.
class DayTotal {
  const DayTotal(this.day, this.ml);

  /// Midnight (local time) of the day.
  final DateTime day;
  final int ml;
}

/// The last 7 days (oldest first, today last) plus the numbers the Today and
/// Stats screens show about them.
class WeekSummary {
  const WeekSummary({required this.days, required this.goalMl});

  /// Builds the summary for the 7 days ending on [today] from [drinks].
  /// Drinks outside those days are ignored.
  factory WeekSummary.fromDrinks(
    List<DrinkEvent> drinks, {
    required DateTime today,
    required int goalMl,
  }) {
    final start = DateTime(today.year, today.month, today.day);
    final days = [for (var i = 6; i >= 0; i--) DateTime(start.year, start.month, start.day - i)];
    final totals = {for (final d in days) d: 0};
    for (final e in drinks) {
      final day = DateTime(e.timestamp.year, e.timestamp.month, e.timestamp.day);
      if (totals.containsKey(day)) totals[day] = totals[day]! + e.amountMl;
    }
    return WeekSummary(days: [for (final d in days) DayTotal(d, totals[d]!)], goalMl: goalMl);
  }

  final List<DayTotal> days;
  final int goalMl;

  int get totalMl => days.fold(0, (sum, d) => sum + d.ml);

  /// Average over all 7 days, including days with nothing logged.
  int get averageMl => days.isEmpty ? 0 : (totalMl / days.length).round();

  int get daysGoalMet => goalMl <= 0 ? 0 : days.where((d) => d.ml >= goalMl).length;

  /// Days in a row the goal was met, counting back from today. Today only
  /// breaks the streak once it's over, so an unfinished today is skipped.
  int get streak {
    if (goalMl <= 0 || days.isEmpty) return 0;
    var i = days.length - 1;
    if (days[i].ml < goalMl) i--;
    var n = 0;
    while (i >= 0 && days[i].ml >= goalMl) {
      n++;
      i--;
    }
    return n;
  }
}
