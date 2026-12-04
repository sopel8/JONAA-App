#include "drink_detector.h"

#include <Arduino.h>
#include <Preferences.h>

#include "config.h"

struct Drink {
  uint32_t eventId;
  uint32_t atMs;
  uint16_t amountMl;
  int16_t tempX100;
};

static Drink buf[DRINK_BUFFER_SIZE];
static uint8_t head = 0, count = 0;  // ring buffer: oldest at head
static uint32_t nextEventId = 1;
static Preferences prefs;

// Stability tracking
static int32_t bandMin = -1, bandMax = -1;
static uint32_t bandSinceMs = 0;
static int32_t baseline = -1;  // last trusted stable volume

void drinkDetectorBegin() {
  // Event ids must keep growing across reboots, otherwise the app would
  // treat new drinks as duplicates of old ones ('<device>-<eventId>' keys).
  prefs.begin("drinks", false);
  nextEventId = prefs.getUInt("nextId", 1);
}

static void push(uint32_t now, uint16_t amount, int16_t temp) {
  if (count == DRINK_BUFFER_SIZE) {  // full: drop the oldest
    head = (head + 1) % DRINK_BUFFER_SIZE;
    count--;
  }
  uint8_t idx = (head + count) % DRINK_BUFFER_SIZE;
  buf[idx] = {nextEventId, now, amount, temp};
  count++;
  Serial.printf("[drink] #%lu %u ml\n", (unsigned long)nextEventId, amount);
  nextEventId++;
  prefs.putUInt("nextId", nextEventId);
}

bool drinkDetectorUpdate(uint32_t now, uint16_t volumeMl, int16_t tempX100) {
  int32_t v = volumeMl;

  // Track how long the value has stayed within STABLE_BAND_ML.
  if (bandMin < 0 || v < bandMax - STABLE_BAND_ML || v > bandMin + STABLE_BAND_ML) {
    bandMin = bandMax = v;  // moved (picked up / tilted / pouring): restart
    bandSinceMs = now;
    return false;
  }
  if (v < bandMin) bandMin = v;
  if (v > bandMax) bandMax = v;
  if (now - bandSinceMs < STABLE_FOR_MS) return false;

  int32_t stable = (bandMin + bandMax) / 2;
  if (baseline < 0) {
    baseline = stable;
    return false;
  }
  int32_t diff = stable - baseline;
  if (diff <= -DRINK_MIN_ML) {
    push(now, (uint16_t)(-diff), tempX100);
    baseline = stable;
    return true;
  }
  if (diff >= REFILL_MIN_ML) {
    Serial.printf("[drink] refill to %ld ml\n", (long)stable);
    baseline = stable;
  }
  return false;
}

uint8_t drinkDetectorCount() { return count; }

bool drinkDetectorGet(uint8_t i, uint32_t now, DrinkLogPacket& out) {
  if (i >= count) return false;
  const Drink& d = buf[(head + i) % DRINK_BUFFER_SIZE];
  out.eventId = d.eventId;
  out.secondsAgo = (now - d.atMs) / 1000;
  out.amountMl = d.amountMl;
  out.tempX100 = d.tempX100;
  return true;
}

void drinkDetectorAck(uint32_t upTo) {
  while (count > 0 && buf[head].eventId <= upTo) {
    head = (head + 1) % DRINK_BUFFER_SIZE;
    count--;
  }
}
