import 'dart:async';

import '../../../core/models/drink_event.dart';

/// Contract 3a. Nathan implements the real (Drift) version; until then the app
/// uses [InMemoryDrinkRepository], which keeps everything in memory only.
abstract class DrinkRepository {
  /// Returns the new id. Ignores a duplicate deviceEventKey and returns the
  /// existing id instead.
  Future<int> addDrink(DrinkEvent e);
  Future<void> deleteDrink(int id);
  Future<void> updateDrink(DrinkEvent e);
  Stream<List<DrinkEvent>> watchDrinks(DateTime from, DateTime to);
  Future<List<DrinkEvent>> getDrinks(DateTime from, DateTime to);

  /// Goal history, for correct stats.
  Future<int> goalForDay(DateTime day);
  Future<void> saveTemperatureSample(DateTime t, double c);
  Future<List<(DateTime, double)>> getTemperatureSamples(DateTime from, DateTime to);
}

class InMemoryDrinkRepository implements DrinkRepository {
  InMemoryDrinkRepository({this.defaultGoalMl = 2500});

  final int defaultGoalMl;
  final List<DrinkEvent> _drinks = [];
  final List<(DateTime, double)> _temps = [];
  final _changes = StreamController<void>.broadcast();
  int _nextId = 1;

  @override
  Future<int> addDrink(DrinkEvent e) async {
    final key = e.deviceEventKey;
    if (key != null) {
      for (final d in _drinks) {
        if (d.deviceEventKey == key) return d.id!;
      }
    }
    final id = _nextId++;
    _drinks.add(e.copyWith(id: id));
    _drinks.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    _changes.add(null);
    return id;
  }

  @override
  Future<void> deleteDrink(int id) async {
    _drinks.removeWhere((d) => d.id == id);
    _changes.add(null);
  }

  @override
  Future<void> updateDrink(DrinkEvent e) async {
    final i = _drinks.indexWhere((d) => d.id == e.id);
    if (i >= 0) {
      _drinks[i] = e;
      _changes.add(null);
    }
  }

  List<DrinkEvent> _range(DateTime from, DateTime to) => _drinks
      .where((d) => !d.timestamp.isBefore(from) && d.timestamp.isBefore(to))
      .toList(growable: false);

  @override
  Future<List<DrinkEvent>> getDrinks(DateTime from, DateTime to) async => _range(from, to);

  @override
  Stream<List<DrinkEvent>> watchDrinks(DateTime from, DateTime to) async* {
    yield _range(from, to);
    yield* _changes.stream.map((_) => _range(from, to));
  }

  @override
  Future<int> goalForDay(DateTime day) async => defaultGoalMl;

  @override
  Future<void> saveTemperatureSample(DateTime t, double c) async => _temps.add((t, c));

  @override
  Future<List<(DateTime, double)>> getTemperatureSamples(DateTime from, DateTime to) async =>
      _temps.where((s) => !s.$1.isBefore(from) && s.$1.isBefore(to)).toList();
}
