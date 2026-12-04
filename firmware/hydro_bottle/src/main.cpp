// HydroBottle firmware – ESP32-C3 Super Mini
// Reads water level + temperature, detects drinks, serves them over BLE.
#include <Arduino.h>

#include "ble_server.h"
#include "config.h"
#include "drink_detector.h"
#include "protocol.h"
#include "sensors.h"

static uint32_t lastNotifyMs = 0;
static ReadingPacket lastSent{};
static bool sendingLog = false;
static uint32_t logSentUpTo = 0;  // highest eventId sent in the current log send
static uint32_t lastLogSendMs = 0;

static uint32_t readLE32(const uint8_t* p) {
  return p[0] | (p[1] << 8) | (p[2] << 16) | ((uint32_t)p[3] << 24);
}

static void handleCommand(const Command& c) {
  switch (c.data[0]) {
    case CMD_CALIBRATE_EMPTY:
      sensorsCalibrateEmpty();
      break;
    case CMD_CALIBRATE_FULL:
      if (c.len >= 3) sensorsCalibrateFull(c.data[1] | (c.data[2] << 8));
      break;
    case CMD_SEND_DRINK_LOG:
      Serial.printf("[cmd] send drink log (%u unacked)\n", drinkDetectorCount());
      sendingLog = true;
      logSentUpTo = 0;
      break;
    case CMD_ACK_DRINKS:
      if (c.len >= 5) {
        uint32_t upTo = readLE32(&c.data[1]);
        drinkDetectorAck(upTo);
        Serial.printf("[cmd] ack up to #%lu, %u left\n", (unsigned long)upTo, drinkDetectorCount());
      }
      break;
    default:
      Serial.printf("[cmd] unknown 0x%02X\n", c.data[0]);
  }
}

void setup() {
  Serial.begin(115200);
  delay(500);
  Serial.printf("HydroBottle firmware %s (%s sensors)\n", FIRMWARE_VERSION, FAKE_SENSORS ? "FAKE" : "real");
  sensorsBegin();
  drinkDetectorBegin();
  bleBegin();
}

void loop() {
  uint32_t now = millis();

  if (sensorsUpdate(now)) {
    uint16_t vol = sensorsVolumeMl();
    int16_t temp = sensorsTempX100();
    bool drank = drinkDetectorUpdate(now, vol, temp);

    ReadingPacket p{};
    p.tempX100 = temp;
    p.volumeMl = vol;
    p.battery = BATTERY_UNKNOWN;  // the Super Mini has no battery sensing

    bool due = now - lastNotifyMs >= READING_NOTIFY_MS ||
               abs((int)vol - (int)lastSent.volumeMl) >= NOTIFY_ON_VOLUME_ML ||
               abs((int)temp - (int)lastSent.tempX100) >= NOTIFY_ON_TEMP_X100;
    bleSetReading(p, due);
    if (due) {
      lastNotifyMs = now;
      lastSent = p;
    }

    // Push a new drink straight away if the app is connected.
    if (drank && bleConnected()) {
      DrinkLogPacket d;
      if (drinkDetectorGet(drinkDetectorCount() - 1, now, d)) bleNotifyDrink(d);
    }
  }

  Command c;
  while (blePopCommand(c)) handleCommand(c);

  // Send the drink log one packet at a time so the BLE stack keeps up.
  if (sendingLog && now - lastLogSendMs >= 30) {
    lastLogSendMs = now;
    // Next unacked drink newer than the last one sent (acks may shrink the
    // buffer meanwhile, so track by eventId, not by index).
    bool sent = false;
    DrinkLogPacket d;
    for (uint8_t i = 0; bleConnected() && drinkDetectorGet(i, now, d); i++) {
      if (d.eventId > logSentUpTo) {
        bleNotifyDrink(d);
        logSentUpTo = d.eventId;
        sent = true;
        break;
      }
    }
    if (!sent) sendingLog = false;
  }

  static uint32_t lastPrint = 0;
  if (now - lastPrint >= 1000) {
    lastPrint = now;
    Serial.printf("temp=%.2fC raw=%ld vol=%uml drinks=%u %s\n", sensorsTempX100() / 100.0,
                  (long)sensorsRawLevel(), sensorsVolumeMl(), drinkDetectorCount(),
                  bleConnected() ? "connected" : "advertising");
  }
  delay(5);
}
