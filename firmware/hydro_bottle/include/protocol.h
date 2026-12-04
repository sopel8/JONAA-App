// BLE protocol (plan section 3b).
// MUST stay identical to lib/features/device/data/ble_constants.dart
#pragma once
#include <stdint.h>

#define DEVICE_NAME_PREFIX "HydroBottle"

#define SVC_UUID      "a1b20000-7c3d-4e5f-9a1b-2c3d4e5f6a70"
#define READING_UUID  "a1b20001-7c3d-4e5f-9a1b-2c3d4e5f6a70"
#define DRINKLOG_UUID "a1b20002-7c3d-4e5f-9a1b-2c3d4e5f6a70"
#define COMMAND_UUID  "a1b20003-7c3d-4e5f-9a1b-2c3d4e5f6a70"
#define FWINFO_UUID   "a1b20004-7c3d-4e5f-9a1b-2c3d4e5f6a70"

#define FIRMWARE_VERSION "1.0.0"

// Commands written to COMMAND_UUID
#define CMD_CALIBRATE_EMPTY 0x01  // no payload
#define CMD_CALIBRATE_FULL  0x02  // + uint16 capacity ml
#define CMD_SEND_DRINK_LOG  0x10  // no payload
#define CMD_ACK_DRINKS      0x11  // + uint32 eventId (ack up to and including)

#define BATTERY_UNKNOWN 0xFF

// All fields little-endian (the C3 is little-endian, so packed structs work as-is).
struct __attribute__((packed)) ReadingPacket {
  int16_t  tempX100;   // °C × 100
  uint16_t volumeMl;   // water in the bottle
  uint8_t  battery;    // %, or BATTERY_UNKNOWN
  uint8_t  pad[3];
};
static_assert(sizeof(ReadingPacket) == 8, "ReadingPacket must be 8 bytes");

struct __attribute__((packed)) DrinkLogPacket {
  uint32_t eventId;
  uint32_t secondsAgo;
  uint16_t amountMl;
  int16_t  tempX100;
};
static_assert(sizeof(DrinkLogPacket) == 12, "DrinkLogPacket must be 12 bytes");
