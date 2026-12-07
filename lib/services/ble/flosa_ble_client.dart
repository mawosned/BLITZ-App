import 'dart:async';
import 'dart:convert';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';
import 'package:permission_handler/permission_handler.dart';
import 'flosa_protocol.dart';

class BlePilotException implements Exception {
  const BlePilotException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// One selected peripheral, one in-flight request. No guessed write splitting.
class FlosaBleClient {
  final FlutterReactiveBle _ble = FlutterReactiveBle();
  StreamSubscription<DiscoveredDevice>? _scan;
  StreamSubscription<ConnectionStateUpdate>? _connection;
  StreamSubscription<List<int>>? _notifications;
  QualifiedCharacteristic? _characteristic;
  Completer<Map<String, dynamic>>? _pending;
  int? _expected;
  int _mtu = 23, _generation = 0;
  bool _connected = false;
  final _buffer = BleJsonResponse();
  final ValueNotifier<bool> link = ValueNotifier(false);
  static bool get supported => !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
       defaultTargetPlatform == TargetPlatform.iOS);
  bool get connected => _connected && _characteristic != null;
  static bool deviceName(String name) =>
      RegExp(r'^ble_ks[0-9]{13}$', caseSensitive: false).hasMatch(name);
  static bool uuidMatches(String uuid, String prefix) {
    final value = uuid.toLowerCase();
    return value == prefix || value.startsWith(prefix) ||
        value == '0000' + prefix + '-0000-1000-8000-00805f9b34fb';
  }
  Future<void> _permissions() async {
    if (!supported) throw const BlePilotException('BLE benötigt iOS oder Android.');
    if (defaultTargetPlatform == TargetPlatform.android) {
      final sdk = (await DeviceInfoPlugin().androidInfo).version.sdkInt;
      final permissions = sdk >= 31
          ? [Permission.bluetoothScan, Permission.bluetoothConnect]
          : [Permission.locationWhenInUse];
      final results = await permissions.request();
      if (results.values.any((status) => !status.isGranted)) {
        throw const BlePilotException('Bluetooth-Berechtigung in den Einstellungen erlauben.');
      }
    }
    await _ble.statusStream.firstWhere((s) => s != BleStatus.unknown)
        .timeout(const Duration(seconds: 15), onTimeout: () => _ble.status);
    if (_ble.status != BleStatus.ready) {
      throw const BlePilotException('Bluetooth einschalten und Berechtigungen prüfen.');
    }
  }
  Future<List<DiscoveredDevice>> scan() async {
    await disconnect();
    final gen = _generation;
    await _permissions();
    if (gen != _generation) return [];
    final found = <String, DiscoveredDevice>{};
    final done = Completer<void>();
    final timer = Timer(const Duration(seconds: 6), () {
      if (!done.isCompleted) done.complete();
    });
    try {
      _scan = _ble.scanForDevices(withServices: [],
        scanMode: ScanMode.lowLatency).listen((device) {
          if (gen == _generation && deviceName(device.name)) found[device.id] = device;
        }, onError: (Object _) {
          if (!done.isCompleted) done.completeError(
            const BlePilotException('Bluetooth-Suche fehlgeschlagen.'));
        });
      await done.future;
      return found.values.toList()..sort((a, b) => b.rssi.compareTo(a.rssi));
    } finally {
      timer.cancel();
      await _scan?.cancel();
      _scan = null;
    }
  }
  Future<void> connect(DiscoveredDevice device) async {
    if (!deviceName(device.name)) throw const BlePilotException('Nicht unterstütztes Gerät.');
    await disconnect();
    final gen = _generation;
    await _permissions();
    if (gen != _generation) throw const BlePilotException('Verbindung abgebrochen.');
    final ready = Completer<void>();
    void failed() {
      _connected = false;
      _characteristic = null;
      link.value = false;
      _failPending('Bluetooth-Verbindung unterbrochen.');
      if (!ready.isCompleted) ready.completeError(
        const BlePilotException('Bluetooth-Verbindung fehlgeschlagen.'));
    }
    try {
      _connection = _ble.connectToDevice(id: device.id,
        connectionTimeout: const Duration(seconds: 15)).listen((update) {
          if (gen != _generation) return;
          if (update.connectionState == DeviceConnectionState.connected) {
            _connected = true;
            if (!ready.isCompleted) ready.complete();
          } else if (update.connectionState == DeviceConnectionState.disconnected) {
            failed();
          }
        }, onError: (Object _) { if (gen == _generation) failed(); });
      await ready.future.timeout(const Duration(seconds: 18));
      final services = await _ble.discoverServices(device.id)
          .timeout(const Duration(seconds: 12));
      final matches = <QualifiedCharacteristic>[];
      for (final service in services) {
        if (!uuidMatches(service.serviceId.toString(), 'ffe0')) continue;
        for (final characteristic in service.characteristics) {
          if (uuidMatches(characteristic.characteristicId.toString(), 'ffe1') &&
              characteristic.isWritableWithResponse &&
              (characteristic.isNotifiable || characteristic.isIndicatable)) {
            matches.add(QualifiedCharacteristic(deviceId: device.id,
              serviceId: service.serviceId, characteristicId: characteristic.characteristicId));
          }
        }
      }
      if (matches.length != 1) {
        throw const BlePilotException('BLE-Dienst oder Schreib-/Antwortkanal nicht eindeutig verfügbar.');
      }
      try {
        _mtu = await _ble.requestMtu(deviceId: device.id, mtu: 512)
            .timeout(const Duration(seconds: 6));
      } catch (_) { _mtu = 23; }
      if (gen != _generation || !_connected) {
        throw const BlePilotException('Bluetooth-Verbindung unterbrochen.');
      }
      _characteristic = matches.single;
      _notifications = _ble.subscribeToCharacteristic(matches.single).listen(
        (data) { if (gen == _generation) _receive(data); },
        onError: (Object _) {
          if (gen == _generation) {
            _characteristic = null; link.value = false;
            _failPending('BLE-Antwortkanal nicht verfügbar.');
          }
        });
      await Future<void>.delayed(const Duration(milliseconds: 350));
      if (gen != _generation || !connected) {
        throw const BlePilotException('BLE-Antwortkanal nicht verfügbar.');
      }
      link.value = true;
    } catch (error) {
      await disconnect();
      if (error is BlePilotException) rethrow;
      throw const BlePilotException('BLE-Verbindung oder Dienstsuche fehlgeschlagen.');
    }
  }
  void _receive(List<int> data) {
    final pending = _pending;
    if (pending == null || pending.isCompleted) return;
    try {
      final message = _buffer.add(data);
      if (message == null) return;
      if (message['cmd'] == _expected) {
        pending.complete(message);
      } else {
        pending.completeError(const BlePilotException('Unerwartete BLE-Antwort.'));
      }
    } catch (_) { _failPending('Ungültige BLE-Antwort.'); }
  }
  void _failPending(String message) {
    final pending = _pending;
    if (pending != null && !pending.isCompleted) {
      pending.completeError(BlePilotException(message));
    }
    _buffer.clear();
  }
  Future<Map<String, dynamic>> _exchange(Map<String, Object> request, int expected) async {
    final characteristic = _characteristic;
    if (!connected || characteristic == null) {
      throw const BlePilotException('Zuerst Bluetooth verbinden.');
    }
    if (_pending != null) throw const BlePilotException('Ein BLE-Befehl läuft bereits.');
    final bytes = utf8.encode(jsonEncode(request));
    if (bytes.length > _mtu - 3) {
      throw const BlePilotException('BLE-Paket zu groß für die ausgehandelte MTU. '
          'Flosa muss das Verfahren für lange Nachrichten bestätigen.');
    }
    final pending = Completer<Map<String, dynamic>>();
    _pending = pending; _expected = expected; _buffer.clear();
    try {
      final response = pending.future.timeout(const Duration(seconds: 12));
      final write = Future<void>.sync(() => _ble.writeCharacteristicWithResponse(
        characteristic, value: bytes)).timeout(const Duration(seconds: 10));
      final result = await Future.wait<dynamic>([response, write], eagerError: true);
      return result.first as Map<String, dynamic>;
    } catch (_) {
      await disconnect();
      throw const BlePilotException('Keine bestätigte BLE-Antwort. Verbindung getrennt; '
        'Konfiguration vor Wiederholung auslesen.');
    } finally {
      _pending = null; _expected = null; _buffer.clear();
    }
  }
  Future<BleNetworkStatus> network(FlosaProtocol p) async =>
      BleNetworkStatus.fromResponse(await _exchange(p.read(57, DateTime.now()), 58));
  Future<void> writeWifi(FlosaProtocol p, String ssid, String password) async {
    await _exchange(p.wifi(ssid, password, DateTime.now()), 8);
  }
  Future<void> writeOcpp(FlosaProtocol p, OcppBleConfig config) async {
    if (!config.wss) throw const BlePilotException('Nur WSS zulässig.');
    await _exchange(p.ocpp(config, DateTime.now()), 35);
  }
  Future<bool> verifyOcpp(FlosaProtocol p, OcppBleConfig config) async =>
      config.matches(await _exchange(p.read(36, DateTime.now()), 37));
  Future<Map<String, String>> readOcpp(FlosaProtocol p) async {
    final response = await _exchange(p.read(36, DateTime.now()), 37);
    return {for (final key in ['server', 'server_port', 'server_path', 'server_wss', 'server_user'])
      key: response[key]?.toString() ?? ''};
  }
  Future<void> disconnect() async {
    _generation++; _connected = false; _characteristic = null; link.value = false;
    _failPending('Bluetooth getrennt.');
    final scan = _scan, notifications = _notifications, connection = _connection;
    _scan = null; _notifications = null; _connection = null;
    try { await scan?.cancel(); } catch (_) {}
    try { await notifications?.cancel(); } catch (_) {}
    try { await connection?.cancel(); } catch (_) {}
  }
}
