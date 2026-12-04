import 'dart:async';
import 'dart:math';

import '../../../core/models/bottle_reading.dart';
import '../../../core/models/drink_event.dart';
import 'device_service.dart';

/// Fake bottle for the simulator, Safari, and anyone without the hardware.
/// Run with: flutter run --dart-define=MOCK=true
///
/// Emits a reading every [readingInterval], a drink of 80–250 ml roughly
/// every [drinkInterval], temperature drifting 8–24 °C, battery slowly
/// dropping. Pretends to connect after 1 s.
class MockDeviceService implements DeviceService {
  MockDeviceService({
    this.readingInterval = const Duration(seconds: 2),
    this.drinkInterval = const Duration(minutes: 2),
    Random? random,
  }) : _rng = random ?? Random();

  final Duration readingInterval;
  final Duration drinkInterval;
  final Random _rng;

  static const mockId = 'MOCK-0001';
  static const _capacity = 750;

  final _stateCtrl = StreamController<DeviceConnState>.broadcast();
  final _readingCtrl = StreamController<BottleReading>.broadcast();
  final _drinkCtrl = StreamController<DrinkEvent>.broadcast();

  DeviceConnState _state = DeviceConnState.disconnected;
  BottleReading? _last;
  Timer? _readingTimer;
  Timer? _drinkTimer;

  double _temp = 16;
  int _volume = _capacity;
  double _battery = 100;
  int _nextEventId = 1;
  final List<DrinkEvent> _unacked = [];

  /// Bytes the app "wrote" to the bottle, for tests.
  final List<List<int>> commandsWritten = [];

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
  BottleReading? get lastReading => _last;

  @override
  Stream<DrinkEvent> get drinkEvents => _drinkCtrl.stream;

  @override
  String? get connectedName => _state == DeviceConnState.connected ? 'HydroBottle-MOCK' : null;

  @override
  String? get firmwareVersion => _state == DeviceConnState.connected ? 'mock-1.0.0' : null;

  void _setState(DeviceConnState s) {
    _state = s;
    if (!_stateCtrl.isClosed) _stateCtrl.add(s);
  }

  @override
  Future<List<FoundDevice>> scan({Duration timeout = const Duration(seconds: 10)}) async {
    _setState(DeviceConnState.scanning);
    await Future<void>.delayed(const Duration(milliseconds: 500));
    _setState(DeviceConnState.disconnected);
    return const [FoundDevice(id: mockId, name: 'HydroBottle-MOCK', rssi: -50)];
  }

  @override
  Future<void> connect(String deviceId) async {
    _setState(DeviceConnState.connecting);
    await Future<void>.delayed(const Duration(seconds: 1));
    _setState(DeviceConnState.connected);
    _emitReading();
    _readingTimer?.cancel();
    _readingTimer = Timer.periodic(readingInterval, (_) => _emitReading());
    _scheduleDrink();
  }

  @override
  Future<bool> reconnectLast() async {
    await connect(mockId);
    return true;
  }

  void _scheduleDrink() {
    _drinkTimer?.cancel();
    final ms = drinkInterval.inMilliseconds;
    final jitter = (ms * (0.6 + _rng.nextDouble() * 0.8)).round();
    _drinkTimer = Timer(Duration(milliseconds: jitter), () {
      _drink();
      _scheduleDrink();
    });
  }

  void _drink() {
    if (_state != DeviceConnState.connected) return;
    var amount = 80 + _rng.nextInt(171);
    if (_volume < amount) {
      _volume = _capacity; // refill
      amount = 80 + _rng.nextInt(171);
    }
    _volume -= amount;
    final e = DrinkEvent(
      timestamp: DateTime.now(),
      amountMl: amount,
      waterTempC: double.parse(_temp.toStringAsFixed(2)),
      source: DrinkSource.bottle,
      deviceEventKey: '$mockId-${_nextEventId++}',
    );
    _unacked.add(e);
    _drinkCtrl.add(e);
    _emitReading();
  }

  void _emitReading() {
    if (_state != DeviceConnState.connected) return;
    _temp = (_temp + (_rng.nextDouble() - 0.5) * 0.4).clamp(8.0, 24.0).toDouble();
    _battery = max(0.0, _battery - 0.01);
    final r = BottleReading(
      timestamp: DateTime.now(),
      temperatureC: double.parse(_temp.toStringAsFixed(2)),
      volumeMl: _volume,
      batteryPercent: _battery.round(),
    );
    _last = r;
    _readingCtrl.add(r);
  }

  @override
  Future<void> disconnect() async {
    _readingTimer?.cancel();
    _drinkTimer?.cancel();
    _setState(DeviceConnState.disconnected);
  }

  @override
  Future<void> calibrateEmpty() async {
    commandsWritten.add([0x01]);
    _volume = 0;
    _emitReading();
  }

  @override
  Future<void> calibrateFull(int capacityMl) async {
    commandsWritten.add([0x02, capacityMl & 0xff, capacityMl >> 8]);
    _volume = capacityMl;
    _emitReading();
  }

  @override
  Future<void> requestDrinkLog() async {
    commandsWritten.add([0x10]);
    for (final e in List.of(_unacked)) {
      _drinkCtrl.add(e);
    }
  }

  @override
  Future<void> acknowledgeDrinks(int eventId) async {
    commandsWritten.add([0x11, eventId]);
    _unacked.removeWhere((e) => (e.deviceEventId ?? 0) <= eventId);
  }

  /// Test helper: make the bottle report a drink right now.
  void simulateDrink() => _drink();

  @override
  void dispose() {
    _readingTimer?.cancel();
    _drinkTimer?.cancel();
    _stateCtrl.close();
    _readingCtrl.close();
    _drinkCtrl.close();
  }
}
