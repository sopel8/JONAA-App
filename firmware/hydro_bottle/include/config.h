#pragma once

// 1 = fake values so the app can be developed with no wiring.
// Set in platformio.ini (build_flags) so CI can build both.
#ifndef FAKE_SENSORS
#define FAKE_SENSORS 1
#endif

// ---- Pins (ESP32-C3 Super Mini) ----
// Level sensor analog output (e.g. the LM324N amplifier output).
// MUST be an ADC1 pin (GPIO0–GPIO4) and must never exceed 3.3 V;
// keep it within ~0.1–2.4 V for accurate readings.
#define LEVEL_ADC_PIN 3
// DS18B20 data pin, with a 4.7 kΩ pull-up to 3.3 V.
#define TEMP_ONEWIRE_PIN 10

// ---- Timing ----
#define SAMPLE_EVERY_MS 200       // level sampling
#define TEMP_EVERY_MS 1000        // DS18B20 conversion
#define READING_NOTIFY_MS 5000    // live reading at least this often
#define NOTIFY_ON_VOLUME_ML 5     // ...or sooner if volume changes this much
#define NOTIFY_ON_TEMP_X100 20    // ...or temperature changes 0.2 °C

// ---- Drink detection (plan J3) ----
#define STABLE_FOR_MS 3000        // value must be steady this long to trust it
#define STABLE_BAND_ML 8          // "steady" = all recent samples within this band
#define DRINK_MIN_ML 15           // stable drop ≥ this = a drink
#define REFILL_MIN_ML 50          // stable rise ≥ this = a refill (not logged)
#define DRINK_BUFFER_SIZE 100     // unacked drinks kept in RAM
