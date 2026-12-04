#pragma once
#include <stdint.h>

#include "protocol.h"

struct Command {
  uint8_t len;
  uint8_t data[8];
};

void bleBegin();
bool bleConnected();
const char* bleName();

void bleSetReading(const ReadingPacket& p, bool notify);
void bleNotifyDrink(const DrinkLogPacket& p);

// Commands are queued from the BLE task and handled in loop().
bool blePopCommand(Command& out);
