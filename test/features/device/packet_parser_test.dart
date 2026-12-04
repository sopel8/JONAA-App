import 'package:flutter_test/flutter_test.dart';
import 'package:hydrobottle/core/models/drink_event.dart';
import 'package:hydrobottle/features/device/data/ble_constants.dart';
import 'package:hydrobottle/features/device/data/packet_parser.dart';

void main() {
  group('parseReading', () {
    test('decodes temp, volume and battery (little-endian)', () {
      // 21.37 °C = 2137 = 0x0859, 512 ml = 0x0200, 87 %
      final r = parseReading([0x59, 0x08, 0x00, 0x02, 87, 0, 0, 0], now: DateTime(2026, 12, 4));
      expect(r.temperatureC, closeTo(21.37, 1e-9));
      expect(r.volumeMl, 512);
      expect(r.batteryPercent, 87);
      expect(r.timestamp, DateTime(2026, 12, 4));
    });

    test('handles negative temperature', () {
      // -1.50 °C = -150 = 0xFF6A
      final r = parseReading([0x6A, 0xFF, 0x00, 0x00, 50, 0, 0, 0]);
      expect(r.temperatureC, closeTo(-1.5, 1e-9));
    });

    test('battery 0xFF means unknown', () {
      expect(parseReading([0, 0, 0, 0, 0xFF, 0, 0, 0]).batteryPercent, isNull);
    });

    test('rejects short packets', () {
      expect(() => parseReading([1, 2, 3]), throwsFormatException);
    });
  });

  group('parseDrinkLog', () {
    test('decodes all fields and back-dates the timestamp', () {
      final bytes = [
        0x2A, 0x00, 0x00, 0x00, // eventId 42
        0x3C, 0x00, 0x00, 0x00, // 60 s ago
        0xC8, 0x00, // 200 ml
        0x34, 0x06, // 1588 -> 15.88 °C
      ];
      final now = DateTime(2026, 12, 4, 16, 0);
      final e = parseDrinkLog(bytes, now, 'AA:BB');
      expect(e.amountMl, 200);
      expect(e.waterTempC, closeTo(15.88, 1e-9));
      expect(e.timestamp, DateTime(2026, 12, 4, 15, 59));
      expect(e.source, DrinkSource.bottle);
      expect(e.deviceEventKey, 'AA:BB-42');
      expect(e.deviceEventId, 42);
    });

    test('rejects short packets', () {
      expect(() => parseDrinkLog(List.filled(11, 0), DateTime.now(), 'x'), throwsFormatException);
    });
  });

  group('BleCommand', () {
    test('calibrate full packs capacity little-endian', () {
      expect(BleCommand.full(750), [0x02, 0xEE, 0x02]);
    });

    test('ack packs a uint32 little-endian', () {
      expect(BleCommand.ack(0x01020304), [0x11, 0x04, 0x03, 0x02, 0x01]);
    });
  });
}
