import '../../../core/models/bottle_reading.dart';
import '../../../core/models/drink_event.dart';

enum DeviceConnState { disconnected, scanning, connecting, connected }

/// A bottle found by [DeviceService.scan].
class FoundDevice {
  const FoundDevice({required this.id, required this.name, this.rssi});
  final String id;
  final String name;

  /// Null on the web (the browser's picker doesn't report signal strength).
  final int? rssi;
}

/// Contract 3a. Julien implements; the rest of the app only talks to this.
///
/// Two additions to the original contract, needed for drink sync (J7):
/// [requestDrinkLog] and [acknowledgeDrinks].
abstract class DeviceService {
  Stream<DeviceConnState> get connectionState;
  DeviceConnState get connectionStateNow;

  Stream<BottleReading> get readings;
  BottleReading? get lastReading;

  /// Drinks detected by the bottle (not yet saved).
  Stream<DrinkEvent> get drinkEvents;

  /// Name of the connected bottle, e.g. HydroBottle-3F2A.
  String? get connectedName;
  String? get firmwareVersion;

  /// On iOS/Android: scans for [timeout] and returns every bottle found.
  /// On the web: opens the browser's device picker (must be called from a
  /// button tap) and returns the one bottle the user picked, or an empty list
  /// if they cancelled.
  Future<List<FoundDevice>> scan({Duration timeout = const Duration(seconds: 10)});
  Future<void> connect(String deviceId);
  Future<void> disconnect();

  /// Reconnects to the last bottle without scanning. Returns false if there
  /// is none or the platform can't (the web always needs the picker).
  Future<bool> reconnectLast();

  Future<void> calibrateEmpty();
  /// Sets the scale from the water now in the bottle (load cell: any known amount).
  Future<void> calibrateFull(int capacityMl);

  /// Asks the bottle to send every drink it hasn't had acknowledged (0x10).
  Future<void> requestDrinkLog();

  /// Tells the bottle it can forget drinks up to and including [eventId] (0x11).
  Future<void> acknowledgeDrinks(int eventId);

  void dispose();
}
