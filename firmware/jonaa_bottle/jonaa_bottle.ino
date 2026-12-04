// JONAA smart bottle - ESP32-C3 Super Mini
// OLED SDA -> GPIO8, SCL -> GPIO9 | Amp OUT -> GPIO3 | LM35 Vout -> GPIO0
//
// Your original sensor + OLED code, plus a Bluetooth (BLE) link to the JONAA app.
//
// Arduino IDE setup (once):
//   Board: "ESP32C3 Dev Module" (or "Nologo ESP32C3 Super Mini"), USB CDC On Boot: Enabled
//   Tools > Manage Libraries: install "NimBLE-Arduino" (by h2zero), plus the
//   Adafruit SSD1306 + Adafruit GFX libraries you already have.
//
// What's new:
//   - The app gets volume + temperature live, and can tare / calibrate from its Device tab.
//   - The bottle detects drinks itself and keeps up to 100 of them until the app collects them,
//     so nothing is lost while the phone/laptop is away.
//   - Calibration (zeroMv, mlPerMv) is saved in flash and survives power-off.
//   - "BT" shows in the top-right of the OLED while the app is connected.
//   Serial commands still work: 't' = tare, 'c500' = calibrate with 500 ml in the bottle.

#include <Wire.h>
#include <Adafruit_GFX.h>
#include <Adafruit_SSD1306.h>
#include <NimBLEDevice.h>
#include <Preferences.h>
#include <freertos/FreeRTOS.h>
#include <freertos/queue.h>

#define SCREEN_W 128
#define SCREEN_H 64
#define OLED_ADDR 0x3C          // some modules use 0x3D
Adafruit_SSD1306 display(SCREEN_W, SCREEN_H, &Wire, -1);

const int SDA_PIN  = 8;
const int SCL_PIN  = 9;
const int cellPin  = 3;         // amp board OUT
const int tempPin  = 0;         // LM35 middle pin

// Calibration (in millivolts, so it doesn't depend on ADC resolution)
// 1. Put the empty bottle on, tare ('t' on Serial, or "It is empty" in the app).
// 2. Add a known amount of water (e.g. 500 ml), then 'c500' on Serial, or "It is full" in the app.
//    mlPerMv = 500 / (newMv - zeroMv). It's negative if the reading falls with weight - that's fine.
// Both values are saved in flash, so you only need to do this once.
float zeroMv  = 1650.0;         // placeholder until tared
float mlPerMv = 1.0;            // placeholder until calibrated

const bool TARE_AT_BOOT = true; // as before: the empty bottle must be on the sleeve at power-up.
                                // Set to false to keep the saved zero instead.

const int N_SAMPLES = 128;

// ---------------------------------------------------------------- drink detection settings
const float    LIFTED_ML         = -20;    // this far below zero = bottle lifted off the sleeve
const uint32_t STABLE_FOR_MS     = 3000;   // reading must be steady this long to be trusted
const int      STABLE_BAND_ML    = 10;     // "steady" = all readings within this band
const int      DRINK_MIN_ML      = 15;     // steady drop of at least this = a drink
const int      REFILL_MIN_ML     = 50;     // steady rise of at least this = a refill (not logged)
const uint32_t READING_NOTIFY_MS = 1000;   // send live values to the app at least this often...
const uint32_t SERIAL_PRINT_MS   = 1000;   // status line on Serial this often
const int      NOTIFY_ON_ML      = 2;      // ...or sooner if volume changes this much
const int      NOTIFY_ON_TEMPX100 = 10;    // ...or temperature changes 0.1 C

// ---------------------------------------------------------------- BLE protocol
// MUST match lib/features/device/data/ble_constants.dart in the app
#define DEVICE_NAME_PREFIX "HydroBottle"
#define SVC_UUID      "a1b20000-7c3d-4e5f-9a1b-2c3d4e5f6a70"
#define READING_UUID  "a1b20001-7c3d-4e5f-9a1b-2c3d4e5f6a70"
#define DRINKLOG_UUID "a1b20002-7c3d-4e5f-9a1b-2c3d4e5f6a70"
#define COMMAND_UUID  "a1b20003-7c3d-4e5f-9a1b-2c3d4e5f6a70"
#define FWINFO_UUID   "a1b20004-7c3d-4e5f-9a1b-2c3d4e5f6a70"
#define FIRMWARE_VERSION "1.1.0"

#define CMD_CALIBRATE_EMPTY 0x01  // tare
#define CMD_CALIBRATE_FULL  0x02  // + uint16 ml currently in the bottle
#define CMD_SEND_DRINK_LOG  0x10
#define CMD_ACK_DRINKS      0x11  // + uint32 eventId (forget drinks up to and including it)
#define BATTERY_UNKNOWN     0xFF

struct __attribute__((packed)) ReadingPacket {   // 8 bytes, little-endian
  int16_t  tempX100;
  uint16_t volumeMl;
  uint8_t  battery;
  uint8_t  pad[3];
};
struct __attribute__((packed)) DrinkLogPacket {  // 12 bytes, little-endian
  uint32_t eventId;
  uint32_t secondsAgo;
  uint16_t amountMl;
  int16_t  tempX100;
};
struct Command { uint8_t len; uint8_t data[8]; };

Preferences prefs;
NimBLEServer* server = nullptr;
NimBLECharacteristic* readingChar = nullptr;
NimBLECharacteristic* drinkLogChar = nullptr;
QueueHandle_t commandQueue = nullptr;
char bleName[24];

// ================================================================ your sensor code

float cellMvAvg() {
  long total = 0;
  for (int i = 0; i < N_SAMPLES; i++) {
    total += analogReadMilliVolts(cellPin);
    delay(1);
  }
  return total / (float)N_SAMPLES;
}

float tempC() {
  long total = 0;
  for (int i = 0; i < 32; i++) total += analogReadMilliVolts(tempPin);
  return (total / 32.0) / 10.0;  // LM35: 10 mV per degree C
}

void resetDrinkBaseline();

void tare() {
  zeroMv = cellMvAvg();
  prefs.putFloat("zeroMv", zeroMv);
  resetDrinkBaseline();
  Serial.print("tared, zeroMv = "); Serial.println(zeroMv, 1);
}

void calibrate(float knownMl) {
  float diff = cellMvAvg() - zeroMv;
  if (knownMl > 0 && fabs(diff) > 2) {
    mlPerMv = knownMl / diff;
    prefs.putFloat("mlPerMv", mlPerMv);
    resetDrinkBaseline();
    Serial.print("mlPerMv = "); Serial.println(mlPerMv, 4);
  } else {
    Serial.println("calibration ignored: add water first (reading barely changed)");
  }
}

// ================================================================ drink detection

struct Drink { uint32_t eventId; uint32_t atMs; uint16_t amountMl; int16_t tempX100; };
const int DRINK_BUFFER_SIZE = 100;
Drink drinks[DRINK_BUFFER_SIZE];
int drinkHead = 0, drinkCount = 0;     // ring buffer, oldest at drinkHead
uint32_t nextEventId = 1;              // kept in flash so ids never repeat after a reboot

float bandMin = 0, bandMax = 0;
bool bandActive = false;
uint32_t bandSinceMs = 0;
float baselineMl = -1;                 // last trusted steady volume

void resetDrinkBaseline() { baselineMl = -1; bandActive = false; }

void logDrink(uint32_t now, uint16_t amount, int16_t tX100) {
  if (drinkCount == DRINK_BUFFER_SIZE) {           // full: drop the oldest
    drinkHead = (drinkHead + 1) % DRINK_BUFFER_SIZE;
    drinkCount--;
  }
  drinks[(drinkHead + drinkCount) % DRINK_BUFFER_SIZE] = {nextEventId, now, amount, tX100};
  drinkCount++;
  Serial.printf("[drink] #%lu %u ml\n", (unsigned long)nextEventId, amount);
  nextEventId++;
  prefs.putUInt("nextId", nextEventId);
}

// Returns true when a new drink was logged.
bool updateDrinkDetector(uint32_t now, float mlRaw, int16_t tX100) {
  if (mlRaw < LIFTED_ML) {          // bottle is in someone's hand: wait until it's back
    bandActive = false;
    return false;
  }
  float ml = mlRaw < 0 ? 0 : mlRaw;
  if (!bandActive || ml < bandMax - STABLE_BAND_ML || ml > bandMin + STABLE_BAND_ML) {
    bandActive = true;              // moved / being put down: start timing again
    bandMin = bandMax = ml;
    bandSinceMs = now;
    return false;
  }
  if (ml < bandMin) bandMin = ml;
  if (ml > bandMax) bandMax = ml;
  if (now - bandSinceMs < STABLE_FOR_MS) return false;

  float steady = (bandMin + bandMax) / 2;
  if (baselineMl < 0) { baselineMl = steady; return false; }
  float diff = steady - baselineMl;
  if (diff <= -DRINK_MIN_ML) {
    logDrink(now, (uint16_t)lroundf(-diff), tX100);
    baselineMl = steady;
    return true;
  }
  if (diff >= REFILL_MIN_ML) {
    Serial.printf("[drink] refill to %.0f ml\n", steady);
    baselineMl = steady;
  }
  return false;
}

bool getDrink(int i, uint32_t now, DrinkLogPacket& out) {
  if (i >= drinkCount) return false;
  const Drink& d = drinks[(drinkHead + i) % DRINK_BUFFER_SIZE];
  out = {d.eventId, (now - d.atMs) / 1000, d.amountMl, d.tempX100};
  return true;
}

void ackDrinks(uint32_t upTo) {
  while (drinkCount > 0 && drinks[drinkHead].eventId <= upTo) {
    drinkHead = (drinkHead + 1) % DRINK_BUFFER_SIZE;
    drinkCount--;
  }
}

// ================================================================ Bluetooth

class ServerCallbacks : public NimBLEServerCallbacks {
  void onConnect(NimBLEServer*, NimBLEConnInfo& info) override {
    Serial.printf("[ble] connected %s\n", info.getAddress().toString().c_str());
  }
  void onDisconnect(NimBLEServer*, NimBLEConnInfo&, int reason) override {
    Serial.printf("[ble] disconnected (%d), advertising again\n", reason);
    NimBLEDevice::startAdvertising();   // otherwise the bottle vanishes after one disconnect
  }
};

class CommandCallbacks : public NimBLECharacteristicCallbacks {
  void onWrite(NimBLECharacteristic* c, NimBLEConnInfo&) override {
    NimBLEAttValue v = c->getValue();
    Command cmd{};
    cmd.len = v.size() > sizeof(cmd.data) ? sizeof(cmd.data) : v.size();
    memcpy(cmd.data, v.data(), cmd.len);
    if (cmd.len > 0) xQueueSend(commandQueue, &cmd, 0);  // handled in loop()
  }
};

ServerCallbacks serverCallbacks;
CommandCallbacks commandCallbacks;

bool bleConnected() { return server && server->getConnectedCount() > 0; }

void bleBegin() {
  commandQueue = xQueueCreate(8, sizeof(Command));

  uint64_t mac = ESP.getEfuseMac();   // name = HydroBottle-XXXX (from the chip's MAC)
  snprintf(bleName, sizeof(bleName), "%s-%02X%02X", DEVICE_NAME_PREFIX,
           (uint8_t)(mac >> 32), (uint8_t)(mac >> 40));

  NimBLEDevice::init(bleName);
  server = NimBLEDevice::createServer();
  server->setCallbacks(&serverCallbacks, false);

  NimBLEService* svc = server->createService(SVC_UUID);
  readingChar  = svc->createCharacteristic(READING_UUID, NIMBLE_PROPERTY::READ | NIMBLE_PROPERTY::NOTIFY);
  drinkLogChar = svc->createCharacteristic(DRINKLOG_UUID, NIMBLE_PROPERTY::NOTIFY);
  NimBLECharacteristic* cmd = svc->createCharacteristic(COMMAND_UUID, NIMBLE_PROPERTY::WRITE);
  cmd->setCallbacks(&commandCallbacks);
  NimBLECharacteristic* fw = svc->createCharacteristic(FWINFO_UUID, NIMBLE_PROPERTY::READ);
  fw->setValue(FIRMWARE_VERSION);

  ReadingPacket empty{};
  empty.battery = BATTERY_UNKNOWN;
  readingChar->setValue((uint8_t*)&empty, sizeof(empty));
  // (services start automatically with NimBLE 2.x)

  NimBLEAdvertising* adv = NimBLEDevice::getAdvertising();
  adv->addServiceUUID(SVC_UUID);   // lets Chrome / iPhone find the bottle by its service
  adv->setName(bleName);
  adv->enableScanResponse(true);
  adv->start();
  Serial.printf("[ble] advertising as %s\n", bleName);
}

void sendDrink(const DrinkLogPacket& p) {
  if (!bleConnected()) return;
  drinkLogChar->setValue((uint8_t*)&p, sizeof(p));
  drinkLogChar->notify();
}

bool sendingLog = false;
uint32_t logSentUpTo = 0;

void handleCommand(const Command& c) {
  switch (c.data[0]) {
    case CMD_CALIBRATE_EMPTY:
      tare();
      break;
    case CMD_CALIBRATE_FULL:
      if (c.len >= 3) calibrate(c.data[1] | (c.data[2] << 8));
      break;
    case CMD_SEND_DRINK_LOG:
      Serial.printf("[ble] app asked for drinks (%d waiting)\n", drinkCount);
      sendingLog = true;
      logSentUpTo = 0;
      break;
    case CMD_ACK_DRINKS:
      if (c.len >= 5) {
        uint32_t upTo = c.data[1] | (c.data[2] << 8) | (c.data[3] << 16) | ((uint32_t)c.data[4] << 24);
        ackDrinks(upTo);
      }
      break;
  }
}

// Sends the next unacked drink newer than the last one sent (one per call).
void sendNextLoggedDrink(uint32_t now) {
  DrinkLogPacket d;
  for (int i = 0; bleConnected() && getDrink(i, now, d); i++) {
    if (d.eventId > logSentUpTo) {
      sendDrink(d);
      logSentUpTo = d.eventId;
      return;
    }
  }
  sendingLog = false;   // nothing left
}

// ================================================================ setup / loop

void setup() {
  Serial.begin(115200);
#if ARDUINO_USB_CDC_ON_BOOT
  // USB serial waits up to 100 ms per print when no Serial Monitor is open,
  // which made the OLED update slowly. Don't wait: drop the text instead.
  Serial.setTxTimeoutMs(0);
#endif
  analogSetAttenuation(ADC_11db);  // lets the ADC read up to about 2.5-3.1 V

  prefs.begin("jonaa", false);
  zeroMv      = prefs.getFloat("zeroMv", zeroMv);
  mlPerMv     = prefs.getFloat("mlPerMv", mlPerMv);
  nextEventId = prefs.getUInt("nextId", 1);

  Wire.begin(SDA_PIN, SCL_PIN);
  if (!display.begin(SSD1306_SWITCHCAPVCC, OLED_ADDR)) {
    Serial.println("SSD1306 not found - check wiring/address");
    while (true) delay(1000);
  }
  display.setRotation(2);
  display.setTextColor(SSD1306_WHITE);
  display.clearDisplay();
  display.setTextSize(1);
  display.setCursor(0, 0);
  display.println("JONAA");
  display.println("Taring...");
  display.display();

  delay(500);
  if (TARE_AT_BOOT) tare();        // empty bottle must be on the sleeve at power-up

  bleBegin();
}

uint32_t lastNotifyMs = 0;
uint32_t lastPrintMs = 0;
ReadingPacket lastSent{};

void loop() {
  uint32_t now = millis();

  // Serial commands: 't' = tare, 'c500' = calibrate with 500 ml in the bottle
  if (Serial.available()) {
    char cmd = Serial.read();
    if (cmd == 't') tare();
    else if (cmd == 'c') calibrate(Serial.parseFloat());
  }

  // Commands from the app
  Command c;
  while (xQueueReceive(commandQueue, &c, 0) == pdTRUE) handleCommand(c);

  float mv = cellMvAvg();          // read once, reuse
  float mlRaw = (mv - zeroMv) * mlPerMv;
  float ml = mlRaw < 0 ? 0 : mlRaw;
  float t  = tempC();
  int16_t tX100 = (int16_t)lroundf(t * 100);
  uint16_t mlInt = (uint16_t)lroundf(ml > 65000 ? 65000 : ml);

  // Drinks
  if (updateDrinkDetector(now, mlRaw, tX100) && bleConnected()) {
    DrinkLogPacket d;
    if (getDrink(drinkCount - 1, now, d)) sendDrink(d);   // send the new drink straight away
  }
  if (sendingLog) sendNextLoggedDrink(now);

  // Live values to the app
  ReadingPacket p{};
  p.tempX100 = tX100;
  p.volumeMl = mlInt;
  p.battery  = BATTERY_UNKNOWN;
  bool due = now - lastNotifyMs >= READING_NOTIFY_MS ||
             abs((int)mlInt - (int)lastSent.volumeMl) >= NOTIFY_ON_ML ||
             abs((int)tX100 - (int)lastSent.tempX100) >= NOTIFY_ON_TEMPX100;
  readingChar->setValue((uint8_t*)&p, sizeof(p));
  if (due && bleConnected()) {
    readingChar->notify();
    lastNotifyMs = now;
    lastSent = p;
  }

  if (now - lastPrintMs >= SERIAL_PRINT_MS) {   // once a second is plenty
    lastPrintMs = now;
    Serial.printf("mV: %.1f  |  ml: %.0f  |  C: %.1f  |  %s  |  drinks waiting: %d\n", mv, ml, t,
                  bleConnected() ? "app connected" : "advertising", drinkCount);
  }

  display.clearDisplay();
  display.setTextSize(1);
  display.setCursor(0, 0);
  display.print("Temp: "); display.print(t, 1); display.print(" C");
  if (bleConnected()) { display.setCursor(SCREEN_W - 12, 0); display.print("BT"); }
  display.setTextSize(2);
  display.setCursor(0, 28);
  display.print(ml, 0);
  display.print(" ml");
  display.display();

  delay(50);
}
