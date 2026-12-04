/// One live sample from the bottle (contract 3a).
class BottleReading {
  const BottleReading({
    required this.timestamp,
    required this.temperatureC,
    required this.volumeMl,
    this.batteryPercent,
  });

  final DateTime timestamp;
  final double temperatureC;

  /// Water currently in the bottle.
  final int volumeMl;
  final int? batteryPercent;

  @override
  String toString() =>
      'BottleReading($timestamp, ${temperatureC.toStringAsFixed(2)} °C, $volumeMl ml, $batteryPercent %)';

  @override
  bool operator ==(Object other) =>
      other is BottleReading &&
      other.timestamp == timestamp &&
      other.temperatureC == temperatureC &&
      other.volumeMl == volumeMl &&
      other.batteryPercent == batteryPercent;

  @override
  int get hashCode =>
      Object.hash(timestamp, temperatureC, volumeMl, batteryPercent);
}
