import 'package:flutter_blue_plus/flutter_blue_plus.dart';

/// BLE protocol (plan section 3b). MUST stay identical to
/// firmware/jonaa_bottle/jonaa_bottle.ino (BLE protocol section).
abstract final class BleIds {
  static const deviceNamePrefix = 'HydroBottle';

  static const serviceUuid = 'a1b20000-7c3d-4e5f-9a1b-2c3d4e5f6a70';
  static const readingUuid = 'a1b20001-7c3d-4e5f-9a1b-2c3d4e5f6a70';
  static const drinkLogUuid = 'a1b20002-7c3d-4e5f-9a1b-2c3d4e5f6a70';
  static const commandUuid = 'a1b20003-7c3d-4e5f-9a1b-2c3d4e5f6a70';
  static const firmwareInfoUuid = 'a1b20004-7c3d-4e5f-9a1b-2c3d4e5f6a70';

  static final service = Guid(serviceUuid);
  static final reading = Guid(readingUuid);
  static final drinkLog = Guid(drinkLogUuid);
  static final command = Guid(commandUuid);
  static final firmwareInfo = Guid(firmwareInfoUuid);
}

/// Bytes written to the Command characteristic.
abstract final class BleCommand {
  static const calibrateEmpty = 0x01;
  static const calibrateFull = 0x02; // + uint16 capacity ml
  static const sendDrinkLog = 0x10;
  static const ackDrinks = 0x11; // + uint32 eventId

  static List<int> full(int capacityMl) =>
      [calibrateFull, capacityMl & 0xff, (capacityMl >> 8) & 0xff];

  static List<int> ack(int upToEventId) => [
        ackDrinks,
        upToEventId & 0xff,
        (upToEventId >> 8) & 0xff,
        (upToEventId >> 16) & 0xff,
        (upToEventId >> 24) & 0xff,
      ];
}

/// shared_preferences key for the last bottle (iOS/Android auto-reconnect).
const pairedDeviceIdKey = 'paired_device_id';
