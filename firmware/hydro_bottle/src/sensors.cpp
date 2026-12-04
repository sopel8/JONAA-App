#include "sensors.h"

#include <Arduino.h>
#include <Preferences.h>
#include <math.h>

#include "config.h"

#if !FAKE_SENSORS
#include <DallasTemperature.h>
#include <OneWire.h>
static OneWire oneWire(TEMP_ONEWIRE_PIN);
static DallasTemperature ds18b20(&oneWire);
#endif

static Preferences prefs;
static int32_t rawEmpty = 0, rawFull = 0;
static uint16_t capacityMl = 0;

static int32_t samples[5] = {0};
static uint8_t sampleIdx = 0, sampleCount = 0;
static uint32_t lastSampleMs = 0, lastTempMs = 0;
static int16_t tempX100 = 2000;

// ------------------------------------------------------------ raw sources

#if FAKE_SENSORS
// Fake bottle: 750 ml, someone takes a 60–200 ml sip about every 90 s,
// refills when nearly empty. Temperature drifts 18–22 °C.
static int32_t fakeMl = 750;
static uint32_t nextSipMs = 20000;

static int32_t readRawLevel(uint32_t now) {
  if (now >= nextSipMs) {
    int32_t sip = random(60, 201);
    fakeMl = (fakeMl - sip < 50) ? 750 : fakeMl - sip;
    nextSipMs = now + random(60000, 120000);
  }
  return fakeMl + random(-2, 3);  // a little noise
}

static int16_t readTempX100(uint32_t now) {
  return (int16_t)(2000 + 200 * sin(now / 600000.0 * 2 * PI));
}
#else
// Average 32 readings of the amplifier output, in millivolts.
// TODO(Julien): if you use a distance sensor instead, return its reading
// here – calibration maps any linear value to ml.
static int32_t readRawLevel(uint32_t) {
  int32_t sum = 0;
  for (int i = 0; i < 32; i++) sum += analogReadMilliVolts(LEVEL_ADC_PIN);
  return sum / 32;
}

static int16_t readTempX100(uint32_t) {
  float c = ds18b20.getTempCByIndex(0);
  ds18b20.requestTemperatures();  // non-blocking; result ready next call
  if (c == DEVICE_DISCONNECTED_C || c < -40 || c > 100) return tempX100;  // keep last
  return (int16_t)lroundf(c * 100);
}
#endif

// ------------------------------------------------------------ public

void sensorsBegin() {
  prefs.begin("hydro", false);
  rawEmpty = prefs.getInt("rawEmpty", 0);
  rawFull = prefs.getInt("rawFull", 0);
  capacityMl = prefs.getUShort("capacity", 0);

#if FAKE_SENSORS
  if (!sensorsIsCalibrated()) {  // fake raw is already in ml
    rawEmpty = 0;
    rawFull = 750;
    capacityMl = 750;
  }
#else
  analogReadResolution(12);
  analogSetPinAttenuation(LEVEL_ADC_PIN, ADC_11db);
  ds18b20.begin();
  ds18b20.setWaitForConversion(false);
  ds18b20.requestTemperatures();
#endif
}

static int32_t median5() {
  int32_t v[5];
  uint8_t n = sampleCount;
  for (uint8_t i = 0; i < n; i++) v[i] = samples[i];
  for (uint8_t i = 1; i < n; i++)  // insertion sort, n ≤ 5
    for (uint8_t j = i; j > 0 && v[j - 1] > v[j]; j--) {
      int32_t t = v[j];
      v[j] = v[j - 1];
      v[j - 1] = t;
    }
  return n ? v[n / 2] : 0;
}

bool sensorsUpdate(uint32_t now) {
  if (now - lastTempMs >= TEMP_EVERY_MS) {
    lastTempMs = now;
    tempX100 = readTempX100(now);
  }
  if (now - lastSampleMs < SAMPLE_EVERY_MS) return false;
  lastSampleMs = now;
  samples[sampleIdx] = readRawLevel(now);
  sampleIdx = (sampleIdx + 1) % 5;
  if (sampleCount < 5) sampleCount++;
  return true;
}

int32_t sensorsRawLevel() { return median5(); }

bool sensorsIsCalibrated() { return capacityMl > 0 && rawFull != rawEmpty; }

uint16_t sensorsVolumeMl() {
  if (!sensorsIsCalibrated()) return 0;
  float frac = (float)(median5() - rawEmpty) / (float)(rawFull - rawEmpty);
  if (frac < 0) frac = 0;
  if (frac > 1.05f) frac = 1.05f;  // allow slight overfill
  return (uint16_t)lroundf(frac * capacityMl);
}

int16_t sensorsTempX100() { return tempX100; }

void sensorsCalibrateEmpty() {
  rawEmpty = median5();
  prefs.putInt("rawEmpty", rawEmpty);
  Serial.printf("[cal] empty raw=%ld\n", (long)rawEmpty);
}

void sensorsCalibrateFull(uint16_t capacity) {
  rawFull = median5();
  capacityMl = capacity;
  prefs.putInt("rawFull", rawFull);
  prefs.putUShort("capacity", capacityMl);
  Serial.printf("[cal] full raw=%ld capacity=%u ml\n", (long)rawFull, capacityMl);
}
