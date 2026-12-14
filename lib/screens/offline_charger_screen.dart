import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../services/ble/flosa_ble_client.dart';
import '../services/ble/flosa_protocol.dart';
import '../services/ble/offline_setup_code.dart';
import '../ui/bluetooth_search_pulse.dart';
import '../ui/brand.dart';

typedef OnlineWallboxResult = ({String? error, String? reference});

/// Local BLE access, with an explicit entry point into the online dashboard.
class OfflineChargerScreen extends StatefulWidget {
  const OfflineChargerScreen({super.key, this.client, this.onOpenOnline});
  final FlosaBleClient? client;
  final Future<OnlineWallboxResult> Function(String serial)? onOpenOnline;

  @override
  State<OfflineChargerScreen> createState() => _OfflineChargerScreenState();
}

class _OfflineChargerScreenState extends State<OfflineChargerScreen> {
  late final FlosaBleClient _client = widget.client ?? FlosaBleClient();
  final OfflineSetupCredentials _credentials = OfflineSetupCredentials();
  final TextEditingController _ssid = TextEditingController();
  final TextEditingController _wifiPassword = TextEditingController();
  OfflineSetupCode? _code;
  List<DiscoveredDevice> _nearby = [];
  DiscoveredDevice? _localDevice;
  BleNetworkStatus? _network;
  Map<String, String>? _ocpp;
  bool _busy = false, _showScanner = false, _qrInProgress = false;
  bool _scanning = false;
  bool _verifiedBle = false;
  String _message = 'Bereit für eine lokale Bluetooth-Verbindung.';
  String? _accessReference;
  bool _error = false;

  @override
  void initState() {
    super.initState();
    _client.link.addListener(_refresh);
    unawaited(_restoreCode());
  }

  Future<void> _restoreCode() async {
    try {
      final code = await _credentials.read();
      if (!mounted) return;
      if (code != null) {
        setState(() {
          _code = code;
          _message = 'Gespeicherte Wallbox erkannt. Verbindung wird gesucht …';
        });
        await _scan(autoConnect: true);
      }
    } catch (_) {
      if (mounted) setState(() => _message =
          'Gespeicherter Gerätezugang nicht verfügbar. Bitte Einrichtungskarte erneut scannen.');
    }
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _client.link.removeListener(_refresh);
    unawaited(_client.disconnect());
    _ssid.dispose();
    _wifiPassword.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() operation) async {
    if (_busy) return;
    setState(() { _busy = true; _error = false; });
    try {
      await operation();
    } on BlePilotException catch (e) {
      if (mounted) setState(() { _message = e.message; _error = true; });
    } catch (_) {
      if (mounted) setState(() {
        _message = 'Verbindung oder Gerätezugriff fehlgeschlagen. Prüfe den Gerätezugang und versuche es erneut.';
        _error = true;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool _matchesSaved(DiscoveredDevice device) =>
      device.name.trim().toLowerCase() == 'ble_${_code?.serial}';

  Future<void> _scan({bool autoConnect = false}) => _run(() async {
    final code = _code;
    _network = null;
    _ocpp = null;
    _localDevice = null;
    _verifiedBle = false;
    _nearby = [];
    setState(() {
      _scanning = true;
      _accessReference = null;
      _message = 'Suche deine Wallbox über Bluetooth …';
    });
    try {
      final result = await _client.scan();
      if (!mounted) return;
      setState(() => _nearby = result.candidates);
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
    if (!mounted) return;
    if (!autoConnect && widget.onOpenOnline != null) {
      setState(() => _message = _nearby.isEmpty
          ? 'Keine kompatible Wallbox gefunden.'
          : 'Wähle deine Wallbox aus.');
      return;
    }
    if (code == null) {
      setState(() => _message = _nearby.isEmpty
          ? 'Keine kompatible Wallbox gefunden.'
          : 'Wallbox erkannt. Bitte den Einrichtungs-QR-Code scannen.');
      return;
    }
    final matching = _nearby.where(_matchesSaved).toList();
    if (matching.length != 1) {
      setState(() => _message = matching.isEmpty
          ? 'Die Wallbox vom QR-Code wurde nicht gefunden. Prüfe die Stromversorgung und den Abstand.'
          : 'Mehrere Geräte mit gleicher Kennung erkannt. Verbindung aus Sicherheitsgründen nicht hergestellt.');
      return;
    }
    await _connectLocal(matching.single);
  });

  Future<void> _openOnline(DiscoveredDevice device) => _run(() async {
    final open = widget.onOpenOnline;
    final advertisedName = device.name.trim().toLowerCase();
    if (open == null || !FlosaBleClient.deviceName(advertisedName)) return;
    setState(() { _message = 'Online-Zugriff wird geprüft …'; _accessReference = null; });
    final result = await open(advertisedName.substring(4));
    if (mounted && result.error != null) {
      setState(() {
        _message = result.error!;
        _accessReference = result.reference;
        _error = true;
      });
    }
  });

  Future<void> _connectLocal(DiscoveredDevice device) async {
    _network = null;
    _ocpp = null;
    _localDevice = null;
    _accessReference = null;
    _verifiedBle = false;
    await _client.connect(device);
    if (!mounted) return;
    _localDevice = device;
    final code = _code;
    if (code != null && _matchesSaved(device)) {
      setState(() => _message = 'Bluetooth verbunden. Überprüfe lokalen Zugriff …');
      final network = await _client.network(FlosaProtocol(key: code.bleKey));
      if (mounted) setState(() {
        _network = network;
        _verifiedBle = true;
        _message = 'Lokale Bluetooth-Kommunikation bestätigt.';
      });
    } else {
      setState(() => _message = 'Scanne den Einrichtungscode für den lokalen Zugriff.');
    }
  }

  Future<void> _readNetwork() => _run(() async {
    final code = _code;
    if (code == null) return;
    final network = await _client.network(FlosaProtocol(key: code.bleKey));
    if (mounted) setState(() {
      _network = network;
      _verifiedBle = true;
      _message = 'Aktueller Netzwerkstatus lokal gelesen.';
    });
  });

  Future<void> _setWifi() => _run(() async {
    final code = _code;
    final name = _ssid.text.trim();
    if (code == null || name.isEmpty) return;
    if (!_client.connected || !_verifiedBle) {
      throw const BlePilotException('Zuerst den lokalen Gerätezugriff bestätigen.');
    }
    final allowed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('WLAN an der Wallbox ändern?'),
        content: const Text('Die Netzwerkverbindung kann kurz unterbrochen werden.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Abbrechen')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Übertragen')),
        ],
      ),
    );
    if (allowed != true || !mounted) return;
    try {
      await _client.writeWifi(FlosaProtocol(key: code.bleKey),
          name, _wifiPassword.text);
    } on BleUnexpectedReplyException catch (reply) {
      // Flosa sample firmware replies cmd=0 instead of the documented cmd=8.
      // Keep the BLE session and verify stored network settings with cmd=57.
      BleNetworkStatus? observed;
      try {
        observed = await _client.network(FlosaProtocol(key: code.bleKey));
      } on BlePilotException {
        // Do not retry the Wi-Fi write: its outcome may already have applied.
      }
      _wifiPassword.clear();
      if (mounted) setState(() {
        _network = observed;
        _error = true;
        _message = 'Wallbox antwortete mit CMD ${reply.received} '
          'statt CMD ${reply.expected}. WLAN-Änderung nicht bestätigt. '
          + (observed != null
            ? 'Netzwerkstatus erneut ausgelesen; tatsächliche Verbindung '
              'im Router prüfen.'
            : 'Netzwerkstatus nicht lesbar; nach Verbindung erneut prüfen.');
      });
      return;
    }
    _wifiPassword.clear();
    if (mounted) setState(() {
      _network = null;
      _message = 'WLAN-Befehl laut Geräteantwort bestätigt. '
        'Bitte Netzwerkstatus erneut auslesen und Verbindung im Router prüfen.';
    });
  });

  Future<void> _readOcpp() => _run(() async {
    final code = _code;
    if (code == null) return;
    final ocpp = await _client.readOcpp(FlosaProtocol(key: code.bleKey));
    if (mounted) setState(() {
      _ocpp = ocpp;
      _message = 'Gerätekonfiguration lokal ausgelesen.';
    });
  });

  Future<void> _receiveQr(BarcodeCapture capture) async {
    if (_qrInProgress) return;
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue;
      if (raw == null) continue;
      final parsed = OfflineSetupCode.tryParse(raw);
      if (parsed == null) {
        _qrInProgress = true;
        setState(() {
          _showScanner = false;
          _message = 'Dieser QR-Code wird nicht unterstützt.';
          _error = true;
        });
        return;
      }
      _qrInProgress = true;
      try {
        await _credentials.save(parsed);
        if (!mounted) return;
        setState(() {
          _code = parsed;
          _showScanner = false;
          _nearby = [];
          _network = null;
          _ocpp = null;
          _verifiedBle = false;
          _message = 'Einrichtungscode sicher gespeichert. Verbinde Wallbox …';
        });
        await _scan(autoConnect: true);
      } catch (_) {
        if (mounted) setState(() {
          _message = 'Gerätezugang konnte nicht sicher gespeichert werden.';
          _error = true;
        });
      }
      return;
    }
  }

  Future<void> _forget() => _run(() async {
    await _client.disconnect();
    await _credentials.clear();
    if (!mounted) return;
    setState(() {
      _code = null; _network = null; _ocpp = null; _nearby = []; _localDevice = null;
      _accessReference = null;
      _verifiedBle = false;
      _message = 'Gerätezugang auf diesem Smartphone gelöscht.';
    });
  });

  Widget _control(String label, Future<void> Function() action,
      {bool enabled = true, IconData icon = Icons.arrow_forward}) =>
    Padding(padding: const EdgeInsets.only(top: 9),
      child: SizedBox(width: double.infinity,
        child: BButton(label: label, icon: icon,
          onPressed: !_busy && enabled ? action : null)));

  @override
  Widget build(BuildContext context) {
    final connected = _client.connected;
    final verified = connected && _verifiedBle && _code != null;
    final local = _localDevice;
    return ListView(padding: const EdgeInsets.fromLTRB(13, 16, 13, 32),
      children: [
        const BHeading('Offline per Bluetooth',
          subtitle: 'Direkter Zugriff auf die Wallbox – ohne Internet und ohne Cloud.'),
        const SizedBox(height: 13),
        BCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(verified ? Icons.verified_outlined :
                connected ? Icons.bluetooth_connected : Icons.bluetooth_searching,
              color: verified ? BlitzStyle.mint : BlitzStyle.muted(context)),
            const SizedBox(width: 10),
            Expanded(child: Text(verified ? 'Gerätezugriff bestätigt'
                : connected ? 'Bluetooth verbunden · Zugang noch nicht bestätigt'
                : 'Keine aktive Bluetooth-Verbindung',
              style: const TextStyle(fontWeight: FontWeight.w700))),
          ]),
          if (_code != null) ...[
            const SizedBox(height: 8),
            Text('Seriennummer: ${_code!.serial}',
              style: TextStyle(color: BlitzStyle.muted(context), fontSize: 11)),
          ],
          if (local != null && verified && widget.onOpenOnline != null)
            _control('Wallbox öffnen', () => _openOnline(local),
              icon: Icons.cloud_outlined),
          _control(_code == null ? 'Einrichtungs-QR-Code scannen' : 'Anderen QR-Code scannen',
            () async => setState(() { _qrInProgress = false; _showScanner = true; }),
            icon: Icons.qr_code_scanner),
          _control('Wallbox in der Nähe suchen', () => _scan(),
            icon: Icons.bluetooth_searching),
        ])),
        if (_showScanner) ...[
          const SizedBox(height: 12),
          SizedBox(height: 290, child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: MobileScanner(onDetect: _receiveQr))),
          TextButton(onPressed: () => setState(() => _showScanner = false),
            child: const Text('Scanner schließen')),
        ],
        if (_scanning) ...[
          const Center(child: BluetoothSearchPulse()),
          const Center(child: Text('Wallbox wird gesucht …')),
        ],
        if (!_scanning && (_code == null || widget.onOpenOnline != null) && _nearby.isNotEmpty) ...[
          const SizedBox(height: 12),
          const BHeading('Gefundene Wallboxen'),
          for (final device in _nearby) _result(device),
        ],
        const SizedBox(height: 13),
        BNotice(_message, warning: _error),
        if (_accessReference case final reference?) ...[
          _control('Freigabe-Referenz kopieren', () async {
            await Clipboard.setData(ClipboardData(text: reference));
            if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('Freigabe-Referenz kopiert.'),
            ));
          }, icon: Icons.copy_outlined),
        ],
        if (_busy && !_scanning) const LinearProgressIndicator(),
        const SizedBox(height: 13),
        BCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Lokale Gerätedaten',
            style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 9),
          if (_network == null)
            const Text('Noch keine authentifizierten Mess- oder Konfigurationsdaten gelesen.')
          else ...[
            Text('Verbindungsart: ${switch (_network!.type) {
              0 => 'Ethernet', 1 => 'WLAN', 2 => '4G', _ => 'Nicht bekannt'
            }}'),
            if (_network!.ssid.isNotEmpty) Text('WLAN: ${_network!.ssid}'),
            if (_network!.lanIp.isNotEmpty && _network!.lanIp != '0.0.0.0')
              Text('LAN-IP: ${_network!.lanIp}'),
          ],
          _control('Netzwerkstatus aktualisieren', _readNetwork,
            enabled: verified, icon: Icons.refresh),
          _control('Gerätekonfiguration auslesen', _readOcpp,
            enabled: verified, icon: Icons.settings_ethernet),
          if (_ocpp != null)
            Padding(padding: const EdgeInsets.only(top: 10),
              child: Text('OCPP-Server: ${_ocpp!['server'] ?? 'unbekannt'}\n'
                  'Geräte-ID: ${_ocpp!['server_user'] ?? 'unbekannt'}',
                style: const TextStyle(fontSize: 11))),
        ])),
        const SizedBox(height: 13),
        if (verified) BCard(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('WLAN verbinden (optional)',
            style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          const Text('Bei Ethernet ist keine WLAN-Konfiguration nötig. '
            'Für WLAN die Zugangsdaten des lokalen Netzwerks eingeben.'),
          const SizedBox(height: 10),
          TextField(controller: _ssid,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(labelText: 'WLAN-Name (SSID)')),
          const SizedBox(height: 9),
          TextField(controller: _wifiPassword, obscureText: true,
            autocorrect: false, enableSuggestions: false,
            decoration: const InputDecoration(labelText: 'WLAN-Passwort')),
          _control('WLAN an Wallbox übertragen', _setWifi,
            enabled: _ssid.text.trim().isNotEmpty,
            icon: Icons.wifi),
        ])),
        const SizedBox(height: 13),
        const BNotice('Synchronisierte Ladevorgänge findest du unter Verlauf.'),
        if (_code != null)
          TextButton.icon(onPressed: _busy ? null : _forget,
            icon: const Icon(Icons.delete_outline),
            label: const Text('Gespeicherten Gerätezugang entfernen')),
      ]);
  }

  Widget _result(DiscoveredDevice device) {
    final name = device.name.trim().replaceFirst(RegExp('^ble_', caseSensitive: false), '');
    final canOpenOnline = widget.onOpenOnline != null &&
        FlosaBleClient.deviceName(device.name.trim());
    return ListTile(
      leading: const Icon(Icons.ev_station_outlined, color: BlitzStyle.mint),
      title: Text(name.isEmpty ? 'Wallbox' : name),
      subtitle: Text(canOpenOnline ? 'Online öffnen' : 'Per Bluetooth verbinden'),
      trailing: canOpenOnline && _matchesSaved(device) ? IconButton(
        tooltip: 'Nur per Bluetooth verbinden',
        icon: const Icon(Icons.bluetooth),
        onPressed: _busy ? null : () => _run(() => _connectLocal(device)),
      ) : const Icon(Icons.chevron_right),
      onTap: _busy ? null : () => canOpenOnline
          ? _openOnline(device)
          : _run(() => _connectLocal(device)),
    );
  }
}
