# JONAA-App

Smart water bottle: an **ESP32-C3 Super Mini** measures water level and temperature, detects drinks, and sends them over **Bluetooth Low Energy** to a **Flutter** app (web, iOS, Android).

```
firmware/jonaa_bottle/   ESP32-C3 sketch (Arduino IDE): sensors, OLED, Bluetooth
lib/                     Flutter app                              – everyone (see plan)
tools/ble_test.html      Plain Web Bluetooth tester, no Flutter needed
```

## 1. Flash the bottle (Arduino IDE)

Wiring: OLED SDA → GPIO8, SCL → GPIO9 · load-cell amp OUT → GPIO3 · LM35 Vout → GPIO0.

1. Open `firmware/jonaa_bottle/jonaa_bottle.ino` in Arduino IDE.
2. Board **ESP32C3 Dev Module** (or Nologo ESP32C3 Super Mini), **USB CDC On Boot: Enabled**.
3. Library Manager: install **NimBLE-Arduino** (plus Adafruit SSD1306 + Adafruit GFX).
4. Put the **empty bottle on the sleeve**, then Upload. It tares at power-up, like before.
5. Serial Monitor (115200) shows `[ble] advertising as HydroBottle-XXXX` and a line per reading.

Calibrate once (saved in flash): empty bottle → `t` on Serial or **Device → Calibrate → It is empty** in the app; then add a known amount (e.g. 500 ml) → `c500` on Serial or enter 500 → **Add**. Drinks are only counted with the bottle back on the sleeve and steady for 3 s; lifting it off is ignored.

## 2. Check the bottle on its own

Open `tools/ble_test.html` in **Chrome or Edge** (laptop or Android) → **Connect** → pick `HydroBottle-XXXX`. Values should update about once a second. If this doesn't work, the app won't either — fix the firmware first. (nRF Connect on a phone works too.)

## 3. Run the app in the browser

```bash
flutter pub get
flutter run -d chrome                       # real bottle over Web Bluetooth
flutter run -d chrome --dart-define=MOCK=true   # fake bottle, no hardware
```

Go to the **Device** tab → **Pair bottle** → Chrome shows its device list → pick `HydroBottle-XXXX` → **Pair**. Live water / temperature appear, and drinks show up on **Today**.

Web Bluetooth rules:
- Chrome or Edge on a laptop or Android phone. **Not Safari, not any iPhone browser.**
- The page must be `https://` or `localhost`.
- Pairing must start from a button tap (the browser blocks it otherwise).
- After reloading the page you have to pair again (browser rule). Lost connections within the same page reconnect automatically.
- No reminders while the tab is closed; drinks made meanwhile are stored on the bottle (up to 100) and synced on the next connect.

## 4. Put it online

Push to `main` and the **Deploy web app** workflow publishes it to GitHub Pages at `https://<owner>.github.io/JONAA-App/` (the BLE tester is at `/ble_test.html`). One-time setup: repo **Settings → Pages → Source: GitHub Actions**.

## 5. iOS (later, on a Mac)

```bash
flutter create --org com.hydrobottle --platforms ios .   # adds ios/ without touching lib/
```
Then add to `ios/Runner/Info.plist`: `NSBluetoothAlwaysUsageDescription` and `UIBackgroundModes` → `bluetooth-central`. Bluetooth doesn't work in the iOS Simulator — use `--dart-define=MOCK=true` there.

## How the pieces talk (BLE protocol)

Service `a1b20000-7c3d-4e5f-9a1b-2c3d4e5f6a70`, all numbers little-endian. Defined in **both** `firmware/jonaa_bottle/jonaa_bottle.ino` (BLE protocol section) and `lib/features/device/data/ble_constants.dart` — change them together.

| Characteristic | UUID | Props | Payload |
|---|---|---|---|
| Live reading | `a1b20001-…` | read, notify | int16 temp °C×100, uint16 volume ml, uint8 battery % (0xFF = unknown), 3 pad bytes |
| Drink log | `a1b20002-…` | notify | uint32 eventId, uint32 secondsAgo, uint16 ml, int16 temp×100 |
| Command | `a1b20003-…` | write | `01` calibrate empty · `02`+uint16 calibrate (ml now in the bottle) · `10` send drink log · `11`+uint32 ack up to eventId |
| Firmware info | `a1b20004-…` | read | UTF-8, e.g. `1.0.0` |

Flow on every connect: app subscribes → reads the live value → writes `10` → bottle sends unacked drinks → app saves each one, then writes `11` + its eventId. Event ids are kept in flash, so they never repeat after a reboot (the app uses `<deviceId>-<eventId>` to ignore duplicates).

## Status / who takes over what

| Area | State | Owner |
|---|---|---|
| BLE protocol, Bluetooth in the sketch, `BleDeviceService` (web + iOS), mock bottle, drink sync, Device + calibration screens | working first version | Julien |
| `DrinkRepository` | in-memory only (lost on reload) — replace with Drift | Nathan |
| Goal, profile, onboarding, reminders | placeholders (`dailyGoalProvider` = 2500 ml) | Nathan |
| Theme/widgets, Today, Stats, History | basic versions to build on | Airidas |

`flutter_blue_plus` is used under its free non-profit/educational license (`License.nonprofit` in `ble_device_service.dart`).
