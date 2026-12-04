enum DrinkSource { bottle, manual }

/// One sip / drink (contract 3a).
class DrinkEvent {
  const DrinkEvent({
    this.id,
    required this.timestamp,
    required this.amountMl,
    this.waterTempC,
    required this.source,
    this.deviceEventKey,
  });

  /// Null until saved.
  final int? id;
  final DateTime timestamp;
  final int amountMl;
  final double? waterTempC;
  final DrinkSource source;

  /// '<deviceId>-<eventId>' for drinks from the bottle. Used to ignore
  /// duplicates when the bottle re-sends events that were not acked yet.
  final String? deviceEventKey;

  /// The bottle's own event number, parsed back out of [deviceEventKey].
  int? get deviceEventId {
    final key = deviceEventKey;
    if (key == null) return null;
    final dash = key.lastIndexOf('-');
    return int.tryParse(dash < 0 ? key : key.substring(dash + 1));
  }

  DrinkEvent copyWith({int? id, DateTime? timestamp, int? amountMl}) =>
      DrinkEvent(
        id: id ?? this.id,
        timestamp: timestamp ?? this.timestamp,
        amountMl: amountMl ?? this.amountMl,
        waterTempC: waterTempC,
        source: source,
        deviceEventKey: deviceEventKey,
      );

  @override
  String toString() =>
      'DrinkEvent(id: $id, $timestamp, $amountMl ml, $source, key: $deviceEventKey)';
}
