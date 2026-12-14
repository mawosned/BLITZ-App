import 'dart:async';
import 'dart:convert';
import 'dart:math' show min;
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

/// A parsed device reply with a different command number is NOT a lost BLE link.
/// In particular, Flosa firmware replies cmd=0 to Wi-Fi cmd=7 on the test box;
/// the vendor PDF only documents cmd=8 as success. Do not silently accept cmd=0.
class BleUnexpectedReplyException extends BlePilotException {
  BleUnexpectedReplyException({
    required this.command,
    required this.expected,
    required this.received,
  }) : super('Befehl $command: Geräteantwort $received statt $expected. '
         'Die Bedeutung der Antwort ist nicht bestätigt. '
         'Bluetooth bleibt verbunden; bitte Konfiguration auslesen.');
  final int command, expected, received;
}

/// Local-only discovery data for a private hardware diagnostic.
class FlosaScanResult {
  const FlosaScanResult({required this.candidates, required this.otherDevices,
    required this.totalSeen, required this.unnamedCount});
  final List<DiscoveredDevice> candidates, otherDevices;
  final int totalSeen, unnamedCount;
}
enum OcppStep {
  assigned('Vorhandene Wallbox geöffnet'),
  recovered('Zugang wiederhergestellt'),
  status('Verbindungsstatus abrufen'),
  start('Zugangsdaten anfordern'),
  ready('Ziel geprüft, Basispfad ohne ID'),
  skip('Einstellungen stimmen überein, kein CMD 34 nötig'),
  readback('Einstellungen nach Schreibversuch erneut lesen'),
  waiting('Warte auf BootNotification'),
  pending('Keine bestätigte Anmeldung'),
  boot('ChargeVisor hat die OCPP-Anmeldung bestätigt'),
  complete('Aktivierung abgeschlossen'),
  failed('Einrichtung unterbrochen');

  const OcppStep(this.label);
  final String label;
}

class FlosaBleClient {
  // The Android app uses 20-byte writes when a larger packet is unavailable.
  static const _ocppBlockSize = 20;

  @visibleForTesting
  static Future<int> writeOcppBlocks(
    List<int> bytes, {
    required bool Function() canSend,
    required Future<void> Function(List<int>) write,
  }) async {
    var sent = 0;
    while (sent < bytes.length && canSend()) {
      final end = min(sent + _ocppBlockSize, bytes.length);
      await write(bytes.sublist(sent, end));
      sent = end;
      if (sent < bytes.length) {
        // Give notifications queued with the write acknowledgement a turn.
        await Future<void>.delayed(Duration.zero);
      }
    }
    return sent;
  }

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
  // Only metadata is kept in memory; no payloads, names, credentials or keys.
  final ValueNotifier<List<String>> diagnostics = ValueNotifier(const []);
  static String _lastSupportLog = '';
  static String get lastSupportLog => _lastSupportLog;
  static String supportLog(List<String> events) =>
      'BLiTZ Bluetooth-Diagnose (ohne Nutzdaten)\n${events.join('\n')}';

  void _trace(String event) {
    final time = DateTime.now().toIso8601String().substring(11, 19);
    final items = [...diagnostics.value, time + ' · ' + event];
    diagnostics.value = items.length > 50
        ? items.sublist(items.length - 50) : items;
    _lastSupportLog = supportLog(diagnostics.value);
  }
  void traceOcpp(OcppStep step, {int? httpStatus}) {
    _trace('OCPP · ${step.label}${httpStatus == null ? "" : " (HTTP $httpStatus)"}');
  }
  void traceSetupReference(String reference) {
    if (RegExp(r'^[a-f0-9]{64}$').hasMatch(reference)) {
      _trace('Einrichtungskennung: $reference');
    }
  }
  void clearDiagnostics() => diagnostics.value = const [];
  static bool get supported => !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
       defaultTargetPlatform == TargetPlatform.iOS);
  bool get connected => _connected && _characteristic != null;
  static bool deviceName(String name) =>
      RegExp(r'^ble_(?:ks|yt)[0-9]{13}$', caseSensitive: false).hasMatch(name);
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
  static bool candidate(DiscoveredDevice device) {
    final name = device.name.trim().toLowerCase();
    return deviceName(name) || name.startsWith('ble_ks') ||
        name.startsWith('ble_yt') ||
        device.serviceUuids.any((id) => uuidMatches(id.toString(), 'ffe0'));
  }

  Future<FlosaScanResult> scan() async {
    await disconnect();
    _trace('BLE: Suche gestartet');
    final gen = _generation;
    await _permissions();
    if (gen != _generation) return const FlosaScanResult(candidates: [], otherDevices: [], totalSeen: 0, unnamedCount: 0);
    final found = <String, DiscoveredDevice>{};
    final done = Completer<void>();
    final timer = Timer(const Duration(seconds: 12), () {
      if (!done.isCompleted) done.complete();
    });
    try {
      _scan = _ble.scanForDevices(withServices: [],
        scanMode: ScanMode.lowLatency).listen((device) {
          if (gen == _generation) {
            final previous = found[device.id];
            // The local name can become available on a later advertisement.
            if (previous == null || device.name.isNotEmpty || previous.name.isEmpty) {
              found[device.id] = device;
            }
          }
        }, onError: (Object _) {
          if (!done.isCompleted) done.completeError(
            const BlePilotException('Bluetooth-Suche fehlgeschlagen.'));
        });
      await done.future;
      final all = found.values.toList()..sort((a, b) => b.rssi.compareTo(a.rssi));
      final candidates = all.where(candidate).toList();
      _trace('BLE: ${all.length} Geräte erkannt, ${candidates.length} Wallbox-Kandidaten');
      return FlosaScanResult(
        candidates: candidates,
        otherDevices: all.where((device) => !candidate(device)).toList(),
        totalSeen: all.length,
        unnamedCount: all.where((device) => device.name.trim().isEmpty).length,
      );
    } finally {
      timer.cancel();
      await _scan?.cancel();
      _scan = null;
    }
  }
  Future<void> connect(DiscoveredDevice device, {bool allowDiagnosticCandidate = false}) async {
    if (!candidate(device) && !allowDiagnosticCandidate) {
      throw const BlePilotException('Nicht unterstütztes Gerät.');
    }
    // Before allowing any read/write, FFE0/FFE1 is validated below.
    await disconnect();
    final gen = _generation;
    await _permissions();
    if (gen != _generation) throw const BlePilotException('Verbindung abgebrochen.');
    final ready = Completer<void>();
    _trace('BLE: Verbindung wird aufgebaut');
    void failed() {
      _trace('BLE: unerwartet getrennt / Verbindungsfehler');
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
      _trace('BLE: FFE0/FFE1 bereit; MTU ' + _mtu.toString());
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
      _trace('BLE: bereit');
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
      final code = message['cmd'];
      // Only numeric command/status metadata, NEVER response JSON.
      final status = message['status'];
      _trace('BLE: Antwort cmd=' + (code is int ? code.toString() : '?') +
          (status is int ? ', status=' + status.toString() : '') +
          ', erwartet=' + _expected.toString());
      if (code is int) {
        // Wait for the GATT write to finish, even if the notification arrives
        // first. The caller validates the command; an unexpected device reply
        // must not force a local Bluetooth disconnect.
        pending.complete(message);
      } else {
        pending.completeError(const BlePilotException('BLE-Antwort ohne Befehlsnummer.'));
      }
    } catch (_) {
      _trace('BLE: Antwortformat ungültig');
      _failPending('Ungültige BLE-Antwort.');
    }
  }
  void _failPending(String message) {
    final pending = _pending;
    if (pending != null && !pending.isCompleted) {
      pending.completeError(BlePilotException(message));
    }
    _buffer.clear();
  }
  Future<Map<String, dynamic>> _exchange(
    Map<String, Object> request, int expected, {bool ocppBlocks = false}
  ) async {
    final characteristic = _characteristic;
    if (!connected || characteristic == null) {
      throw const BlePilotException('Zuerst Bluetooth verbinden.');
    }
    if (_pending != null) throw const BlePilotException('Ein BLE-Befehl läuft bereits.');
    final bytes = utf8.encode(jsonEncode(request));
    final writeSize = ocppBlocks ? _ocppBlockSize : bytes.length;
    if (writeSize > _mtu - 3) {
      _trace('BLE: cmd=' + request['cmd'].toString() +
          ' Paket zu groß (' + bytes.length.toString() + ' Bytes; MTU ' + _mtu.toString() + ')');
      throw const BlePilotException(
          'Die Wallbox kann diese Einstellungen nicht per Bluetooth empfangen.');
    }
    final pending = Completer<Map<String, dynamic>>();
    final generation = _generation;
    _pending = pending; _expected = expected; _buffer.clear();
    final cmd = request['cmd'].toString();
    final started = DateTime.now();
    var writeOk = false;
    _trace('BLE: cmd=' + cmd + ' senden (' + bytes.length.toString() +
        ' Bytes), Antwort ' + expected.toString() + ' erwartet');
    try {
      final response = pending.future.timeout(const Duration(seconds: 12));
      Future<void> writeBytes(List<int> part) =>
          _ble.writeCharacteristicWithResponse(characteristic, value: part);
      final Future<int> transfer;
      if (ocppBlocks) {
        transfer = writeOcppBlocks(bytes,
          canSend: () => connected && generation == _generation && !pending.isCompleted,
          write: writeBytes);
      } else {
        transfer = Future<void>.sync(() => writeBytes(bytes)).then((_) => bytes.length);
      }
      final write = transfer.timeout(const Duration(seconds: 10)).then((sent) {
        writeOk = sent == bytes.length;
        if (writeOk) _trace('BLE: cmd=' + cmd + ' GATT-Schreiben bestätigt');
        return sent;
      });
      final result = await Future.wait<dynamic>([response, write], eagerError: true);
      final reply = result.first as Map<String, dynamic>;
      if (!writeOk) {
        _trace('OCPP · Antwort CMD ${reply['cmd']} nach ${result[1]}/${bytes.length} Bytes. '
            'Keine weiteren Blöcke.');
        // The device might still be holding an incomplete JSON message.
        throw const BlePilotException('Die Wallbox hat vor dem letzten Block geantwortet.');
      }
      if (reply['cmd'] != expected) {
        _trace('BLE: cmd=' + cmd + ' unerwartete Geräteantwort=' +
            reply['cmd'].toString() + ', erwartet=' + expected.toString() +
            '; Bluetooth bleibt verbunden');
        throw BleUnexpectedReplyException(
          command: request['cmd'] as int, expected: expected,
          received: reply['cmd'] as int);
      }
      _trace('BLE: cmd=' + cmd + ' bestätigt, nach ' +
          DateTime.now().difference(started).inMilliseconds.toString() + ' ms');
      return reply;
    } on BleUnexpectedReplyException {
      // A valid but undocumented response is not a transport failure.
      // Let the UI perform an independent read-back on the same connection.
      rethrow;
    } catch (e) {
      final reason = e is TimeoutException ? 'Zeitüberschreitung'
          : e is BlePilotException ? 'BLE-Antwortfehler' : 'GATT-/Plattformfehler';
      _trace('BLE: cmd=' + cmd + ' Fehler=' + reason +
          ', Schreibbestätigung=' + (writeOk ? 'JA' : 'NEIN') +
          ', nach ' + DateTime.now().difference(started).inMilliseconds.toString() + ' ms');
      await disconnect();
      throw BlePilotException('Befehl ' + cmd + ': ' + reason +
        '. Schreibbestätigung: ' + (writeOk ? 'ja' : 'nein') +
        '. Konfiguration vor Wiederholung auslesen.');
    } finally {
      _pending = null; _expected = null; _buffer.clear();
    }
  }
  Future<BleNetworkStatus> network(FlosaProtocol p) async =>
      BleNetworkStatus.fromResponse(await _exchange(p.read(57, DateTime.now()), 58));
  Future<void> writeWifi(FlosaProtocol p, String ssid, String password) async {
    await _exchange(p.wifi(ssid, password, DateTime.now()), 8);
  }
  Future<void> writeOcpp(
    FlosaProtocol p, OcppBleConfig config, {bool sendInBlocks = false}
  ) async {
    if (!config.wss) throw const BlePilotException('Nur WSS zulässig.');
    final request = p.ocpp(config, DateTime.now());
    final portFormat = request['server_port'] is int ? 'Zahl' : 'Text';
    final versionField = request.containsKey('ocpp_ver') ? 'ja' : 'nein';
    final signatureSpace = p.ocppWriteFormat.signatureSpace ? 'ja' : 'nein';
    _trace('OCPP · CMD 34 vorbereitet, Port als $portFormat, '
        'Versionsfeld $versionField, Signatur-Leerzeichen $signatureSpace, '
        '${sendInBlocks ? "20-Byte-Blöcke" : "einzelner GATT-Schreibvorgang"}');
    await _exchange(request, 35, ocppBlocks: sendInBlocks);
  }
  Future<bool> verifyOcpp(FlosaProtocol p, OcppBleConfig config) async {
    final reply = await _exchange(p.read(36, DateTime.now()), 37);
    final differences = config.differences(reply);
    _trace(differences.isEmpty
        ? 'OCPP · CMD 37 stimmt vollständig überein'
        : 'OCPP · CMD 37 Abweichungen: ${differences.join(", ")}');
    return differences.isEmpty;
  }
  Future<Map<String, String>> readOcpp(FlosaProtocol p) async {
    final response = await _exchange(p.read(36, DateTime.now()), 37);
    return {for (final key in ['server', 'server_port', 'server_path', 'server_wss', 'server_user'])
      key: response[key]?.toString() ?? ''};
  }
  Future<void> disconnect() async {
    if (_connected || _characteristic != null) {
      _trace('BLE: lokale Trennung angefordert');
    }
    _generation++; _connected = false; _characteristic = null; link.value = false;
    _failPending('Bluetooth getrennt.');
    final scan = _scan, notifications = _notifications, connection = _connection;
    _scan = null; _notifications = null; _connection = null;
    try { await scan?.cancel(); } catch (_) {}
    try { await notifications?.cancel(); } catch (_) {}
    try { await connection?.cancel(); } catch (_) {}
  }
}
