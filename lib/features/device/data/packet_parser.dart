import 'dart:typed_data';

import '../../../core/models/bottle_reading.dart';
import '../../../core/models/drink_event.dart';

/// Live reading: int16 temp °C×100 | uint16 volume ml | uint8 battery %
/// (+3 padding bytes, 8 total). Little-endian.
BottleReading parseReading(List<int> bytes, {DateTime? now}) {
  if (bytes.length < 5) {
    throw FormatException('Reading packet too short: ${bytes.length} bytes');
  }
  final b = ByteData.sublistView(Uint8List.fromList(bytes));
  final battery = b.getUint8(4);
  return BottleReading(
    timestamp: now ?? DateTime.now(),
    temperatureC: b.getInt16(0, Endian.little) / 100.0,
    volumeMl: b.getUint16(2, Endian.little),
    batteryPercent: battery > 100 ? null : battery, // 0xFF = unknown
  );
}

/// The raw fields of one Drink-log notification.
class DrinkLogPacket {
  const DrinkLogPacket({
    required this.eventId,
    required this.secondsAgo,
    required this.amountMl,
    required this.temperatureC,
  });
  final int eventId;
  final int secondsAgo;
  final int amountMl;
  final double temperatureC;
}

/// Drink log: uint32 eventId | uint32 secondsAgo | uint16 amount ml |
/// int16 temp×100 (12 bytes). Little-endian.
DrinkLogPacket parseDrinkLogPacket(List<int> bytes) {
  if (bytes.length < 12) {
    throw FormatException('Drink-log packet too short: ${bytes.length} bytes');
  }
  final b = ByteData.sublistView(Uint8List.fromList(bytes));
  return DrinkLogPacket(
    eventId: b.getUint32(0, Endian.little),
    secondsAgo: b.getUint32(4, Endian.little),
    amountMl: b.getUint16(8, Endian.little),
    temperatureC: b.getInt16(10, Endian.little) / 100.0,
  );
}

/// Turns a Drink-log notification into a [DrinkEvent].
/// timestamp = now − secondsAgo; deviceEventKey = '<deviceId>-<eventId>'.
DrinkEvent parseDrinkLog(List<int> bytes, DateTime now, String deviceId) {
  final p = parseDrinkLogPacket(bytes);
  return DrinkEvent(
    timestamp: now.subtract(Duration(seconds: p.secondsAgo)),
    amountMl: p.amountMl,
    waterTempC: p.temperatureC,
    source: DrinkSource.bottle,
    deviceEventKey: '$deviceId-${p.eventId}',
  );
}
