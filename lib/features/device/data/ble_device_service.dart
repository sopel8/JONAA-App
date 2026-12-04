import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/models/bottle_reading.dart';
import '../../../core/models/drink_event.dart';
import 'ble_constants.dart';
import 'device_service.dart';
import 'packet_parser.dart';

/// Real bottle over Bluetooth Low Energy (flutter_blue_plus).
///
/// Works on iOS, Android and the web (Chrome/Edge via Web Bluetooth).
/// Web differences handled here:
///  * scanning opens the browser's picker, so [scan] must be called from a tap,
///    and the service has to be listed in `webOptionalServices`;
///  * `adapterState` and `stopScan` don't exist on the web, so we skip them;
///  * there is no saved-device reconnect after a page reload (the browser
///    requires the picker again), but reconnecting within the same page works.
class BleDeviceService implements DeviceService {
  BleDeviceService() {
    _setState(DeviceConnState.disconnected);
  }

  /// FlutterBluePlus license. This is a student / educational project, which
  /// the FlutterBluePlus License covers as non-profit use.
  static const _license = License.nonprofit;

  static const _backoff = [2, 5, 10, 30];

  final _stateCtrl = StreamController<DeviceConnState>.broadcast();
  final _readingCtrl = StreamController<BottleReading>.broadcast();
  final _drinkCtrl = StreamController<DrinkEvent>.broadcast();

  DeviceConnState _state = DeviceConnState.disconnected;
  BottleReading? _lastReading;
  String? _connectedName;
  String? _firmwareVersion;

  BluetoothDevice? _device;
  BluetoothCharacteristic? _commandChar;
  final List<StreamSubscription<dynamic>> _linkSubs = [];
  StreamSubscription<BluetoothConnectionState>? _connSub;
  bool _userDisconnected = false;
  bool _disposed = false;
  int _retry = 0;
  Timer? _retryTimer;

  @override
  Stream<DeviceConnState> get connectionState async* {
    yield _state;
    yield* _stateCtrl.stream;
  }

  @override
  DeviceConnState get connectionStateNow => _state;

  @override
  Stream<BottleReading> get readings => _readingCtrl.stream;

  @override
  BottleReading? get lastReading => _lastReading;

  @override
  Stream<DrinkEvent> get drinkEvents => _drinkCtrl.stream;

  @override
  String? get connectedName => _connectedName;

  @override
  String? get firmwareVersion => _firmwareVersion;

  void _setState(DeviceConnState s) {
    _state = s;
    if (!_stateCtrl.isClosed) _stateCtrl.add(s);
  }

  void _log(String msg) => debugPrint('[BLE] $msg');

  // ---------------------------------------------------------------- scanning

  @override
  Future<List<FoundDevice>> scan({Duration timeout = const Duration(seconds: 10)}) async {
    if (!await FlutterBluePlus.isSupported) {
      throw const BleUnavailableException(
          'Bluetooth is not available here. On the web use Chrome or Edge on a '
          'laptop or Android phone (Safari and iPhone browsers are not supported).');
    }
    if (!kIsWeb) {
      // Not available on the web; on iOS the first read triggers the permission prompt.
      final on = await FlutterBluePlus.adapterState
          .where((s) => s == BluetoothAdapterState.on)
          .first
          .timeout(const Duration(seconds: 5), onTimeout: () => BluetoothAdapterState.off);
      if (on != BluetoothAdapterState.on) {
        throw const BleUnavailableException('Bluetooth is off or permission was denied.');
      }
    }

    final found = <String, FoundDevice>{};
    Object? scanError;
    final sub = FlutterBluePlus.onScanResults.listen(
      (results) {
        for (final r in results) {
          final name = r.device.platformName.isNotEmpty
              ? r.device.platformName
              : r.advertisementData.advName;
          found[r.device.remoteId.str] = FoundDevice(
            id: r.device.remoteId.str,
            name: name.isEmpty ? BleIds.deviceNamePrefix : name,
            rssi: kIsWeb ? null : r.rssi,
          );
        }
      },
      onError: (Object e) => scanError = e,
    );

    final previous = _state;
    _setState(DeviceConnState.scanning);
    try {
      // On the web this call opens the picker and returns once the user chose.
      await FlutterBluePlus.startScan(
        withServices: [BleIds.service],
        webOptionalServices: [BleIds.service],
        timeout: kIsWeb ? null : timeout,
      );
      if (kIsWeb) {
        // The picked device arrives on the stream right after; give it a moment.
        for (var i = 0; i < 20 && found.isEmpty && scanError == null; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
      } else {
        await FlutterBluePlus.isScanning.where((s) => !s).first;
      }
    } finally {
      await sub.cancel();
      if (!kIsWeb) {
        try {
          await FlutterBluePlus.stopScan();
        } catch (_) {}
      }
      if (_state == DeviceConnState.scanning) _setState(previous);
    }

    if (found.isEmpty && scanError != null) {
      final text = scanError.toString();
      // Closing the browser picker is not an error worth shouting about.
      if (text.contains('NotFoundError') || text.contains('cancel')) return [];
      _log('scan error: $text');
      throw BleUnavailableException(text);
    }
    final list = found.values.toList()
      ..sort((a, b) => (b.rssi ?? 0).compareTo(a.rssi ?? 0));
    return list;
  }

  // -------------------------------------------------------------- connecting

  @override
  Future<void> connect(String deviceId) async {
    _userDisconnected = false;
    _retry = 0;
    _retryTimer?.cancel();
    await _connect(BluetoothDevice.fromId(deviceId));
  }

  Future<void> _connect(BluetoothDevice device) async {
    if (_disposed) return;
    await _tearDownLink();
    _device = device;
    _setState(DeviceConnState.connecting);
    try {
      await device.connect(
        license: _license,
        mtu: null, // our packets are ≤ 12 bytes; default MTU is enough
        timeout: const Duration(seconds: 15),
      );
      _connectedName = device.platformName.isNotEmpty ? device.platformName : BleIds.deviceNamePrefix;

      _connSub?.cancel();
      _connSub = device.connectionState.listen(_onConnectionChanged);

      await _setUpGatt(device);
      _retry = 0;
      _setState(DeviceConnState.connected);
      _log('connected to $_connectedName (${device.remoteId.str})');

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(pairedDeviceIdKey, device.remoteId.str);

      // Pull any drinks the bottle logged while we were away.
      await requestDrinkLog();
    } catch (e) {
      _log('connect failed: $e');
      _setState(DeviceConnState.disconnected);
      _scheduleReconnect();
      rethrow;
    }
  }

  Future<void> _setUpGatt(BluetoothDevice device) async {
    final services = await device.discoverServices();
    final svc = services.where((s) => s.uuid == BleIds.service).firstOrNull;
    if (svc == null) {
      throw const BleUnavailableException(
          'Connected, but the HydroBottle service was not found. Check the firmware UUIDs.');
    }
    BluetoothCharacteristic? find(Guid id) =>
        svc.characteristics.where((c) => c.uuid == id).firstOrNull;

    final reading = find(BleIds.reading);
    final drinkLog = find(BleIds.drinkLog);
    _commandChar = find(BleIds.command);
    final fwInfo = find(BleIds.firmwareInfo);

    if (reading != null) {
      _linkSubs.add(reading.onValueReceived.listen(_onReading));
      await reading.setNotifyValue(true);
      try {
        await reading.read(); // first value straight away (also lands in _onReading)
      } catch (e) {
        _log('initial read failed: $e');
      }
    }
    if (drinkLog != null) {
      final id = device.remoteId.str;
      _linkSubs.add(drinkLog.onValueReceived.listen((v) => _onDrinkLog(v, id)));
      await drinkLog.setNotifyValue(true);
    }
    if (fwInfo != null) {
      try {
        _firmwareVersion = utf8.decode(await fwInfo.read(), allowMalformed: true);
      } catch (_) {}
    }
  }

  void _onReading(List<int> value) {
    if (value.isEmpty) return;
    try {
      final r = parseReading(value);
      _lastReading = r;
      _readingCtrl.add(r);
    } catch (e) {
      _log('bad reading packet $value: $e');
    }
  }

  void _onDrinkLog(List<int> value, String deviceId) {
    if (value.isEmpty) return;
    try {
      _drinkCtrl.add(parseDrinkLog(value, DateTime.now(), deviceId));
    } catch (e) {
      _log('bad drink-log packet $value: $e');
    }
  }

  void _onConnectionChanged(BluetoothConnectionState s) {
    if (s == BluetoothConnectionState.disconnected && _state == DeviceConnState.connected) {
      _log('link lost');
      _setState(DeviceConnState.disconnected);
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    final device = _device;
    if (_userDisconnected || _disposed || device == null) return;
    final wait = _backoff[_retry.clamp(0, _backoff.length - 1)];
    _retry++;
    _retryTimer?.cancel();
    _retryTimer = Timer(Duration(seconds: wait), () {
      if (_state == DeviceConnState.disconnected && !_userDisconnected) {
        _connect(device).catchError((_) {}); // failures reschedule themselves
      }
    });
  }

  Future<void> _tearDownLink() async {
    for (final s in _linkSubs) {
      await s.cancel();
    }
    _linkSubs.clear();
    _commandChar = null;
  }

  @override
  Future<void> disconnect() async {
    _userDisconnected = true;
    _retryTimer?.cancel();
    await _connSub?.cancel();
    _connSub = null;
    await _tearDownLink();
    try {
      await _device?.disconnect();
    } catch (_) {}
    _connectedName = null;
    _setState(DeviceConnState.disconnected);
  }

  @override
  Future<bool> reconnectLast() async {
    if (kIsWeb) return false;
    final prefs = await SharedPreferences.getInstance();
    final id = prefs.getString(pairedDeviceIdKey);
    if (id == null) return false;
    try {
      await connect(id);
      return true;
    } catch (_) {
      return false;
    }
  }

  // ---------------------------------------------------------------- commands

  Future<void> _write(List<int> bytes) async {
    final c = _commandChar;
    if (c == null || _state != DeviceConnState.connected) {
      throw const BleUnavailableException('The bottle is not connected.');
    }
    await c.write(bytes, withoutResponse: false);
  }

  @override
  Future<void> calibrateEmpty() => _write([BleCommand.calibrateEmpty]);

  @override
  Future<void> calibrateFull(int capacityMl) => _write(BleCommand.full(capacityMl));

  @override
  Future<void> requestDrinkLog() => _write([BleCommand.sendDrinkLog]);

  @override
  Future<void> acknowledgeDrinks(int eventId) => _write(BleCommand.ack(eventId));

  @override
  void dispose() {
    _disposed = true;
    disconnect();
    _stateCtrl.close();
    _readingCtrl.close();
    _drinkCtrl.close();
  }
}

class BleUnavailableException implements Exception {
  const BleUnavailableException(this.message);
  final String message;
  @override
  String toString() => message;
}
