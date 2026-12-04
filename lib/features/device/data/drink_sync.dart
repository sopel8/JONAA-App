import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/models/bottle_reading.dart';
import '../../../core/models/drink_event.dart';
import '../../hydration/data/drink_repository.dart';
import 'device_service.dart';

/// Saves drinks from the bottle into the repository, then acks them (J7).
///
/// Duplicates are harmless: the repository ignores an existing
/// deviceEventKey, and we only ack after the save succeeded. Also stores one
/// temperature sample every [tempSampleEvery] for the temperature charts.
class DrinkSync {
  DrinkSync(
    this._device,
    this._repo, {
    this.tempSampleEvery = const Duration(minutes: 10),
  });

  final DeviceService _device;
  final DrinkRepository _repo;
  final Duration tempSampleEvery;

  StreamSubscription<DrinkEvent>? _drinkSub;
  StreamSubscription<BottleReading>? _readingSub;
  DateTime? _lastTempSample;
  Future<void> _queue = Future.value();

  void start() {
    _drinkSub ??= _device.drinkEvents.listen((e) {
      // Serialise saves so acks go out in order.
      _queue = _queue.then((_) => _save(e));
    });
    _readingSub ??= _device.readings.listen(_onReading);
  }

  /// Completes when every drink received so far has been saved and acked.
  Future<void> get idle => _queue;

  Future<void> _save(DrinkEvent e) async {
    try {
      await _repo.addDrink(e);
      final eventId = e.deviceEventId;
      if (eventId != null) await _device.acknowledgeDrinks(eventId);
    } catch (err) {
      // Not acked, so the bottle keeps it and re-sends on the next sync.
      debugPrint('[DrinkSync] could not save $e: $err');
    }
  }

  void _onReading(BottleReading r) {
    final last = _lastTempSample;
    if (last == null || r.timestamp.difference(last) >= tempSampleEvery) {
      _lastTempSample = r.timestamp;
      _repo.saveTemperatureSample(r.timestamp, r.temperatureC);
    }
  }

  Future<void> stop() async {
    await _drinkSub?.cancel();
    await _readingSub?.cancel();
    _drinkSub = null;
    _readingSub = null;
  }
}
