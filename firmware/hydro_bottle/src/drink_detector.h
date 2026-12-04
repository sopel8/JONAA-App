#pragma once
#include <stdint.h>

#include "protocol.h"

void drinkDetectorBegin();

// Feed every new volume sample. Returns true if a drink was just logged.
bool drinkDetectorUpdate(uint32_t nowMs, uint16_t volumeMl, int16_t tempX100);

// Unacked drinks, oldest first. Fills `out` with secondsAgo computed at nowMs.
uint8_t drinkDetectorCount();
bool drinkDetectorGet(uint8_t index, uint32_t nowMs, DrinkLogPacket& out);

// Forget drinks with eventId ≤ upTo.
void drinkDetectorAck(uint32_t upTo);
