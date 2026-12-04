#pragma once
#include <stdint.h>

void sensorsBegin();

// Call every loop. Returns true when a new level sample was taken.
bool sensorsUpdate(uint32_t nowMs);

// Median of the last 5 raw level samples (mV in real mode, ml in fake mode).
int32_t sensorsRawLevel();

// Water volume in ml from the calibration (0 if not calibrated yet).
uint16_t sensorsVolumeMl();

// Last water temperature, °C × 100.
int16_t sensorsTempX100();

// Calibration (stored in flash, survives power loss).
void sensorsCalibrateEmpty();
void sensorsCalibrateFull(uint16_t capacityMl);
bool sensorsIsCalibrated();
