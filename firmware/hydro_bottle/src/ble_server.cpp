#include "ble_server.h"

#include <Arduino.h>
#include <NimBLEDevice.h>
#include <freertos/FreeRTOS.h>
#include <freertos/queue.h>

static NimBLEServer* server = nullptr;
static NimBLECharacteristic* readingChar = nullptr;
static NimBLECharacteristic* drinkLogChar = nullptr;
static QueueHandle_t commandQueue = nullptr;
static char name[24];

class ServerCallbacks : public NimBLEServerCallbacks {
  void onConnect(NimBLEServer*, NimBLEConnInfo& info) override {
    Serial.printf("[ble] connected %s\n", info.getAddress().toString().c_str());
  }
  void onDisconnect(NimBLEServer*, NimBLEConnInfo&, int reason) override {
    Serial.printf("[ble] disconnected (reason %d), advertising again\n", reason);
    // Without this the bottle disappears after the first disconnect.
    NimBLEDevice::startAdvertising();
  }
};

class CommandCallbacks : public NimBLECharacteristicCallbacks {
  void onWrite(NimBLECharacteristic* c, NimBLEConnInfo&) override {
    NimBLEAttValue v = c->getValue();
    Command cmd{};
    cmd.len = v.size() > sizeof(cmd.data) ? sizeof(cmd.data) : v.size();
    memcpy(cmd.data, v.data(), cmd.len);
    if (cmd.len > 0) xQueueSend(commandQueue, &cmd, 0);
  }
};

static ServerCallbacks serverCallbacks;
static CommandCallbacks commandCallbacks;

void bleBegin() {
  commandQueue = xQueueCreate(8, sizeof(Command));

  // HydroBottle-XXXX, XXXX = last 4 hex digits of the MAC.
  uint64_t mac = ESP.getEfuseMac();
  uint8_t b4 = (mac >> 32) & 0xff, b5 = (mac >> 40) & 0xff;
  snprintf(name, sizeof(name), "%s-%02X%02X", DEVICE_NAME_PREFIX, b4, b5);

  NimBLEDevice::init(name);
  server = NimBLEDevice::createServer();
  server->setCallbacks(&serverCallbacks, false);

  NimBLEService* svc = server->createService(SVC_UUID);
  readingChar = svc->createCharacteristic(READING_UUID, NIMBLE_PROPERTY::READ | NIMBLE_PROPERTY::NOTIFY);
  drinkLogChar = svc->createCharacteristic(DRINKLOG_UUID, NIMBLE_PROPERTY::NOTIFY);
  NimBLECharacteristic* cmd = svc->createCharacteristic(COMMAND_UUID, NIMBLE_PROPERTY::WRITE);
  cmd->setCallbacks(&commandCallbacks);
  NimBLECharacteristic* fw = svc->createCharacteristic(FWINFO_UUID, NIMBLE_PROPERTY::READ);
  fw->setValue(FIRMWARE_VERSION);

  ReadingPacket empty{};
  empty.battery = BATTERY_UNKNOWN;
  readingChar->setValue((uint8_t*)&empty, sizeof(empty));
  svc->start();

  // Service UUID in the advertisement (so iPhones and Chrome can filter on it),
  // name in the scan response (both don't fit in 31 bytes).
  NimBLEAdvertising* adv = NimBLEDevice::getAdvertising();
  adv->addServiceUUID(SVC_UUID);
  adv->setName(name);
  adv->enableScanResponse(true);
  adv->start();
  Serial.printf("[ble] advertising as %s\n", name);
}

bool bleConnected() { return server && server->getConnectedCount() > 0; }

const char* bleName() { return name; }

void bleSetReading(const ReadingPacket& p, bool notify) {
  readingChar->setValue((uint8_t*)&p, sizeof(p));
  if (notify && bleConnected()) readingChar->notify();
}

void bleNotifyDrink(const DrinkLogPacket& p) {
  if (!bleConnected()) return;
  drinkLogChar->setValue((uint8_t*)&p, sizeof(p));
  drinkLogChar->notify();
}

bool blePopCommand(Command& out) {
  return commandQueue && xQueueReceive(commandQueue, &out, 0) == pdTRUE;
}
