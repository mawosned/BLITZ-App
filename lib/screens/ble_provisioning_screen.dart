import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';
import '../services/ble/flosa_ble_client.dart';
import '../services/ble/flosa_protocol.dart';
import '../services/ble/offline_setup_code.dart';
import '../ui/brand.dart';

/// Local commissioning only. No fake cloud registration or dashboard success.
class BleProvisioningScreen extends StatefulWidget {
  const BleProvisioningScreen({super.key, this.setupCode});
  final OfflineSetupCode? setupCode;
  @override
  State<BleProvisioningScreen> createState() => _BleProvisioningScreenState();
}
class _BleProvisioningScreenState extends State<BleProvisioningScreen> {
  FlosaBleClient? _client;
  FlosaBleClient get client {
    if (_client == null) {
      _client = FlosaBleClient();
      _client!.link.addListener(_linkChanged);
    }
    return _client!;
  }
  @override
  void initState() {
    super.initState();
    if (widget.setupCode != null) {
      keyInput.text = widget.setupCode!.bleKey;
    }
  }

  void _linkChanged() {
    if (!mounted) return;
    setState(() {
      if (_client != null && !_client!.connected && device != null && !busy) {
        error = true;
        status = 'Bluetooth wurde unterbrochen. Falls du gerade WLAN-Daten '
          'übertragen hast, ist noch offen, ob die Wallbox sie angenommen hat. '
          'Bitte erneut verbinden und den Netzwerkstatus auslesen.';
      }
    });
  }
  final keyInput = TextEditingController(), ssid = TextEditingController(),
    wifiPassword = TextEditingController(), user = TextEditingController(),
    password = TextEditingController();
  final host = TextEditingController(text: 'ocpp.chargevisor.de');
  final port = TextEditingController(text: '443');
  final path = TextEditingController(text: 'ocpp');
  List<DiscoveredDevice> devices = [], otherDevices = [];
  int scanTotal = 0, scanUnnamed = 0;
  bool showDiagnostics = false;
  DiscoveredDevice? device;
  BleNetworkStatus? network;
  Map<String, String>? ocppSummary;
  bool busy = false, useWifi = true, confirmed = false, error = false;
  // Flosa Android APK sends t on BLE reads and no space in OCPP signature.
  bool includeReadTimestamp = true, ocppSpace = false;
  bool wifiWritten = false, ocppWritten = false, ocppVerified = false;
  String status = 'Starte mit der Bluetooth-Suche.';
  FlosaProtocol protocol() => FlosaProtocol(key: keyInput.text,
    includeReadTimestamp: includeReadTimestamp, ocppSignatureSpace: ocppSpace);
  OcppBleConfig config() => OcppBleConfig(host: host.text.trim(),
    port: int.tryParse(port.text) ?? 0, path: path.text.trim(),
    user: user.text.trim(), password: password.text);
  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() { busy = true; error = false; });
    try { await action(); }
    on BlePilotException catch (e) {
      if (mounted) setState(() { status = e.message; error = true; });
    } catch (_) {
      if (mounted) setState(() {
        status = 'Aktion fehlgeschlagen. Eingaben, Gerätezugang und Verbindung prüfen.';
        error = true;
      });
    } finally { if (mounted) setState(() => busy = false); }
  }
  void clearVerification() {
    network = null; ocppSummary = null;
    wifiWritten = false; ocppWritten = false; ocppVerified = false;
  }
  void invalidateOcpp() {
    ocppWritten = false; ocppVerified = false; ocppSummary = null;
  }
  @override
  void dispose() {
    final c = _client;
    if (c != null) {
      c.link.removeListener(_linkChanged);
      unawaited(c.disconnect());
    }
    for (final field in [keyInput, ssid, wifiPassword, host, port, path, user, password]) {
      field.dispose();
    }
    super.dispose();
  }
  Widget field(TextEditingController controller, String label,
      {bool secret = false, VoidCallback? changed, TextInputType? keyboard,
       bool rebuildWhileTyping = true}) =>
    Padding(padding: const EdgeInsets.only(bottom: 10), child: TextField(
      controller: controller, enabled: !busy, obscureText: secret,
      autocorrect: false, enableSuggestions: false, keyboardType: keyboard,
      onChanged: (_) {
        // Password edits don't change which buttons are enabled. Rebuilding the
        // whole conditional BLE screen for every character is unnecessary.
        if (rebuildWhileTyping) {
          setState(() { changed?.call(); });
        } else {
          changed?.call();
        }
      },
      decoration: InputDecoration(labelText: label)));
  Widget action(String label, Future<void> Function() callback,
      {bool enabled = true, IconData? icon}) => Padding(
    padding: const EdgeInsets.only(bottom: 9),
    child: SizedBox(width: double.infinity, child: BButton(
      label: label, icon: icon, onPressed: busy || !enabled
          ? null : () => run(callback))));
  @override
  Widget build(BuildContext context) {
    final linked = _client?.connected ?? false;
    final canRead = linked && keyInput.text.isNotEmpty && confirmed;
    return Scaffold(
      backgroundColor: BlitzStyle.background(context),
      appBar: AppBar(title: const BlitzLogo(width: 84),
        backgroundColor: BlitzStyle.background(context)),
      body: SafeArea(child: ListView(padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
        children: [
          const BHeading('BLITZ einrichten', subtitle: 'Echter Bluetooth-Pilot'),
          const SizedBox(height: 12),
          const BNotice('Nur für eigene, nicht ladende Muster-Wallboxen. '
            'Keine Kundenhardware verwenden. BLE-Verschlüsselung und '
            'Geräteschlüssel sind noch nicht verifiziert. Nutze ein isoliertes '
            'Test-WLAN und ausschließlich Testzugangsdaten.', warning: true),
          CheckboxListTile(contentPadding: EdgeInsets.zero, value: confirmed,
            onChanged: busy ? null : (v) => setState(() => confirmed = v == true),
            title: const Text('Ich verwende eine autorisierte Muster-Wallbox ohne laufende Ladung.')),
          if (!FlosaBleClient.supported)
            const BNotice('BLE-Einrichtung ist nur auf iOS und Android verfügbar.', warning: true),
          action('Wallbox in der Nähe suchen', () async {
            devices = []; otherDevices = []; scanTotal = 0; scanUnnamed = 0;
            device = null; clearVerification();
            keyInput.text = widget.setupCode?.bleKey ?? ''; wifiPassword.clear(); password.clear();
            status = 'Bluetooth-Suche läuft …';
            final result = await client.scan();
            if (!mounted) return;
            setState(() {
              devices = widget.setupCode == null ? result.candidates : result.candidates.where((d) => d.name.toLowerCase() == 'ble_${widget.setupCode!.serial}').toList();
              otherDevices = result.otherDevices;
              scanTotal = result.totalSeen;
              scanUnnamed = result.unnamedCount;
              status = result.candidates.isEmpty
                ? 'Noch keine BLiTZ-Wallbox erkannt. Diagnose zeigt, ob BLE-Geräte empfangen wurden.'
                : 'Wähle die Seriennummer deiner Muster-Wallbox.';
            });
          }, enabled: confirmed && FlosaBleClient.supported, icon: Icons.bluetooth_searching),
          if (scanTotal > 0) ...[
            BNotice('BLE-Geräte gesehen: ' + scanTotal.toString() +
              '. BLiTZ-Kandidaten: ' + devices.length.toString() +
              '. Ohne Namen: ' + scanUnnamed.toString() + '.'),
            SwitchListTile(
              title: const Text('Erweiterte Bluetooth-Diagnose'),
              subtitle: const Text('Zeigt auch Geräte mit unbekanntem oder fehlendem Namen. '
                'Nur eine eigene Muster-Wallbox auswählen.'),
              value: showDiagnostics,
              onChanged: busy ? null : (v) => setState(() => showDiagnostics = v),
            ),
          ],
          for (final found in devices)
            ListTile(enabled: !busy && confirmed,
              leading: const Icon(Icons.ev_station_outlined),
              title: Text(found.name.toLowerCase().startsWith('ble_') && found.name.length > 4
                ? found.name.substring(4)
                : (found.name.isEmpty ? 'BLE-Gerät mit FFE0-Dienst' : found.name)),
              subtitle: Text(found.rssi.toString() + ' dBm'),
              trailing: device?.id == found.id && linked
                  ? const Icon(Icons.check_circle, color: BlitzStyle.mint)
                  : const Icon(Icons.chevron_right),
              onTap: busy || !confirmed ? null : () => run(() async {
                clearVerification();
                keyInput.text = widget.setupCode?.bleKey ?? ''; wifiPassword.clear(); password.clear();
                device = found;
                await client.connect(found);
                final serial = found.name.toLowerCase().replaceFirst('ble_', '');
                final saved = await OfflineSetupCredentials().read();
                if (!mounted) return;
                if (widget.setupCode == null && saved?.serial == serial) {
                  keyInput.text = saved!.bleKey;
                }
                if (mounted) setState(() => status = keyInput.text.isEmpty
                  ? 'BLE verbunden. Geräteschlüssel eingeben.'
                  : 'BLE verbunden. Gespeicherter Gerätezugang verfügbar.');
              })),
          if (showDiagnostics && otherDevices.isNotEmpty) ...[
            const BHeading('Andere BLE-Geräte',
              subtitle: 'Nur Diagnose. Das Gerät muss FFE0/FFE1 anbieten.'),
            for (final found in otherDevices.take(20))
              ListTile(
                enabled: !busy && confirmed,
                leading: const Icon(Icons.bluetooth),
                title: Text(found.name.trim().isEmpty
                  ? 'Unbenanntes BLE-Gerät' : found.name),
                subtitle: Text('Signal: ' + found.rssi.toString() + ' dBm · Kennung: ' + found.id),
                trailing: const Icon(Icons.chevron_right),
                onTap: busy || !confirmed ? null : () => run(() async {
                  final proceed = await showDialog<bool>(
                    context: context,
                    builder: (context) => AlertDialog(
                      title: const Text('Unbekanntes BLE-Gerät prüfen?'),
                      content: const Text('Nur mit einer eigenen Flosa-Muster-Wallbox '
                        'verbinden. Vor dem Zugriff wird der FFE0/FFE1-Dienst '
                        'verifiziert. Es werden noch keine Einstellungen geschrieben.'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(context, false),
                          child: const Text('Abbrechen')),
                        FilledButton(onPressed: () => Navigator.pop(context, true),
                          child: const Text('Dienst prüfen')),
                      ],
                    ),
                  );
                  if (proceed != true || !mounted) return;
                  clearVerification();
                  keyInput.text = widget.setupCode?.bleKey ?? ''; wifiPassword.clear(); password.clear();
                  device = found;
                  await client.connect(found, allowDiagnosticCandidate: true);
                  if (mounted) setState(() {
                    status = 'FFE0/FFE1 geprüft. Geräteschlüssel eingeben.';
                  });
                }),
              ),
            if (otherDevices.length > 20)
              BNotice('Weitere ' + (otherDevices.length - 20).toString() +
                ' Geräte erkannt. Suche näher an der Wallbox erneut starten.'),
          ],
          if (device != null && !linked) ...[
            const SizedBox(height: 10),
            const BNotice('Die Wallbox ist momentan nicht über Bluetooth verbunden. '
              'Die bisherigen Eingaben bleiben erhalten. '
              'Bitte erst erneut verbinden und den Netzwerkstatus auslesen.',
              warning: true),
            action('Mit derselben Wallbox erneut verbinden', () async {
              final selected = device;
              if (selected == null) return;
              await client.connect(selected);
              if (mounted) setState(() {
                status = 'Bluetooth erneut verbunden. '
                  'Bitte Netzwerkstatus auslesen, bevor du Einstellungen überträgst.';
                error = false;
              });
            }, enabled: confirmed, icon: Icons.bluetooth_connected),
          ],
          if (device != null) ...[
            const Divider(),
            const BHeading('Gerätezugang'),
            field(keyInput, 'BLE-Geräteschlüssel (von Flosa)', secret: true, changed: clearVerification),
            ExpansionTile(title: const Text('Protokoll-Kompatibilität (Test)'),
              children: [
                SwitchListTile(title: const Text('Zeitstempel bei Lesebefehlen übertragen'),
                  subtitle: const Text('Standard: gemäß JSON-Beispiel weglassen.'),
                  value: includeReadTimestamp,
                  onChanged: busy ? null : (v) => setState(() {
                    includeReadTimestamp = v; clearVerification();
                  })),
                SwitchListTile(title: const Text('Leerzeichen vor OCPP-Signaturzeitstempel'),
                  subtitle: const Text('Standard: entspricht dem dokumentierten Prüfmuster.'),
                  value: ocppSpace,
                  onChanged: busy ? null : (v) => setState(() {
                    ocppSpace = v; invalidateOcpp();
                  })),
              ]),
            const Divider(),
            const BHeading('Netzwerk'),
            BSegment(labels: const ['WLAN', 'Ethernet'], selected: useWifi ? 0 : 1,
              onSelected: (index) {
                if (!busy) setState(() { useWifi = index == 0; network = null; wifiWritten = false; });
              }),
            const SizedBox(height: 12),
            if (useWifi) ...[
              field(ssid, 'WLAN-Name (SSID)', changed: () { wifiWritten = false; network = null; }),
              field(wifiPassword, 'WLAN-Passwort', secret: true,
                rebuildWhileTyping: false,
                changed: () { wifiWritten = false; network = null; }),
              action('WLAN-Konfiguration übertragen', () async {
                wifiWritten = false; network = null;
                try {
                  await client.writeWifi(protocol(), ssid.text, wifiPassword.text);
                  if (mounted) setState(() {
                    wifiWritten = true;
                    status = 'WLAN-Befehl von der Wallbox beantwortet. '
                      'Netzwerkstatus separat prüfen.';
                  });
                } on BleUnexpectedReplyException catch (reply) {
                  // The observed cmd=0 is undocumented, NOT proof of failure
                  // or success. Preserve BLE and read back without resending.
                  BleNetworkStatus? observed;
                  try {
                    observed = await client.network(protocol());
                  } on BlePilotException {
                    // A read timeout may still close BLE. No automatic retry.
                  }
                  if (mounted) setState(() {
                    network = observed;
                    wifiWritten = false;
                    error = true;
                    status = 'WLAN-Befehl ${reply.command}: Die Wallbox antwortete '
                      'mit CMD ${reply.received} statt CMD ${reply.expected}. '
                      'Das ist von Flosa nicht dokumentiert. '
                      + (observed != null
                        ? 'Netzwerkstatus wurde über Bluetooth erneut gelesen. '
                          'Prüfe die tatsächliche WLAN-Verbindung am Router. '
                        : 'Netzwerkstatus konnte nicht erneut gelesen werden. ')
                      + 'Bitte nicht mehrfach ungeprüft übertragen.';
                  });
                  return;
                } on BlePilotException catch (e) {
                  if (mounted) setState(() {
                    status = e.message + ' Keine sichere WLAN-Schreibbestätigung. '
                      'Bitte wieder verbinden und zuerst Netzwerkstatus auslesen. '
                      'WLAN-Daten nicht ungeprüft erneut übertragen.';
                    error = true;
                  });
                  return;
                }
              }, enabled: canRead && ssid.text.isNotEmpty, icon: Icons.wifi),
            ] else
              const BNotice('LAN-Kabel anschließen. Dokumentiert ist nur das '
                'Auslesen von Ethernet, keine DHCP-/IP-Konfiguration.'),
            action('Netzwerkstatus auslesen', () async {
              final result = await client.network(protocol());
              final serial = device?.name.toLowerCase().replaceFirst('ble_', '') ?? '';
              if (RegExp(r'^(ks|yt)[0-9]{13}$').hasMatch(serial)) {
                try {
                  await OfflineSetupCredentials().save(
                    OfflineSetupCode(serial: serial, bleKey: keyInput.text));
                } catch (_) {
                  // Secure storage unavailable; keep the active BLE session.
                }
              }
              if (mounted) setState(() {
                network = result; status = 'Netzwerkstatus gelesen. Noch kein Cloud-Nachweis.';
              });
            }, enabled: canRead),
            if (network != null)
              BCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Verbindungsart: ' + (switch (network!.type) {
                  0 => 'Ethernet', 1 => 'WLAN', 2 => '4G', _ => 'Unbekannt'})),
                Text('Flosa-Statuscode: ' + (network!.onlineCode?.toString() ?? 'unbekannt')),
                const Text('Der Statuscode ist noch nicht als WLAN- oder Cloud-Status verifiziert. Die WLAN-Verbindung im Router prüfen.'),
                if (network!.type == 1) Text('SSID: ' + network!.ssid),
                if (network!.type == 0) Text('IP: ' + network!.lanIp),
                if (network!.type == 2) Text('LTE RSSI: ' + (network!.lteRssi?.toString() ?? 'unbekannt')),
                if (wifiWritten && (network!.type != 1 || network!.ssid != ssid.text))
                  const Text('WLAN-Name stimmt noch nicht überein.'),
              ])),
            const Divider(),
            const BHeading('OCPP-Testverbindung', subtitle: 'Manuell provisionierte Teststation'),
            const BNotice('Nur individuell erstellte Testzugangsdaten verwenden. '
              'Pfad und Charge Point ID aus ChargeVisor übernehmen. '
              'Keine produktiven Stations-IDs. Ausschließlich WSS.'),
            const SizedBox(height: 10),
            field(host, 'Server (Hostname)', changed: invalidateOcpp),
            field(port, 'Port', keyboard: TextInputType.number, changed: invalidateOcpp),
            field(path, 'Serverpfad (genau laut Teststation)', changed: invalidateOcpp),
            field(user, 'OCPP-Benutzer / Charge Point ID', changed: invalidateOcpp),
            field(password, 'OCPP-Testpasswort', secret: true, changed: invalidateOcpp),
            action('Vorhandene OCPP-Konfiguration auslesen', () async {
              final result = await client.readOcpp(protocol());
              if (mounted) setState(() {
                ocppSummary = result; status = 'OCPP-Konfiguration gelesen.';
              });
            }, enabled: canRead),
            if (ocppSummary != null)
              BCard(child: Text((ocppSummary!['server'] ?? '') + ':' +
                (ocppSummary!['server_port'] ?? '') + '/' +
                (ocppSummary!['server_path'] ?? '') + '\nGeräte-ID: ' +
                (ocppSummary!['server_user'] ?? ''))),
            action('OCPP-Konfiguration übertragen', () async {
              final settings = config();
              final accepted = await showDialog<bool>(context: context,
                builder: (context) => AlertDialog(
                  title: const Text('Testserver konfigurieren?'),
                  content: const Text('Dies ändert die Serververbindung der ausgewählten '
                    'Muster-Wallbox. Sie kann vom bisherigen Server getrennt werden.'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Abbrechen')),
                    FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Übertragen')),
                  ]));
              if (accepted != true || !mounted) return;
              ocppWritten = false; ocppVerified = false;
              await client.writeOcpp(protocol(), settings);
              if (mounted) setState(() {
                ocppWritten = true; status = 'OCPP-Befehl bestätigt. Jetzt Konfiguration auslesen.';
              });
            }, enabled: canRead && user.text.isNotEmpty && password.text.isNotEmpty),
            action('OCPP-Konfiguration überprüfen', () async {
              final matches = await client.verifyOcpp(protocol(), config());
              if (mounted) setState(() {
                ocppVerified = matches; error = !matches;
                status = matches ? 'OCPP-Konfiguration stimmt überein. '
                    'Cloud-Verbindung und Kontozuordnung sind noch nicht geprüft.'
                    : 'OCPP-Konfiguration stimmt nicht vollständig überein.';
              });
            }, enabled: canRead && user.text.isNotEmpty && password.text.isNotEmpty),
            if (ocppWritten || ocppVerified)
              const BNotice('Nächster Schritt: tatsächliche BootNotification '
                'und Gerätezuordnung in ChargeVisor prüfen. Lokale Bestätigung allein '
                'schaltet die Wallbox nicht frei.'),
            action('Bluetooth trennen', () async {
              await client.disconnect();
              if (mounted) setState(() {
                device = null; keyInput.text = widget.setupCode?.bleKey ?? ''; wifiPassword.clear(); password.clear();
                clearVerification(); status = 'Bluetooth getrennt.';
              });
            }),
          ],
          if (busy) const LinearProgressIndicator(),
          const SizedBox(height: 10),
          BNotice(status, warning: error),
          const SizedBox(height: 8),
          ExpansionTile(
            title: const Text('Bluetooth-Diagnose'),
            subtitle: const Text('Nur Befehle, Antwortcodes, Dauer und Fehler – ohne Passwörter'),
            children: [
              ValueListenableBuilder<List<String>>(
                valueListenable: client.diagnostics,
                builder: (context, events, _) => Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    SelectableText(events.isEmpty ? 'Noch keine BLE-Ereignisse.'
                        : events.join('\n')),
                    const SizedBox(height: 12),
                    TextButton.icon(
                      onPressed: events.isEmpty ? null : () async {
                        await Clipboard.setData(ClipboardData(
                          text: 'BLITZ BLE Diagnose (ohne Nutzdaten)\n' + events.join('\n')));
                      },
                      icon: const Icon(Icons.copy),
                      label: const Text('Diagnose kopieren'),
                    ),
                    TextButton(
                      onPressed: busy ? null : client.clearDiagnostics,
                      child: const Text('Diagnose leeren'),
                    ),
                  ]),
                ),
              ),
            ],
          ),
        ])),
    );
  }
}
).hasMatch(serial)) {
                try {
                  await OfflineSetupCredentials().save(OfflineSetupCode(serial: serial, bleKey: keyInput.text));
                } catch (_) { /* Local keychain unavailable: do not claim persistence. */ }
              }
              if (mounted) setState(() {
                network = result; status = 'Netzwerkstatus gelesen. Noch kein Cloud-Nachweis.';
              });
            }, enabled: canRead),
            if (network != null)
              BCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Verbindungsart: ' + (switch (network!.type) {
                  0 => 'Ethernet', 1 => 'WLAN', 2 => '4G', _ => 'Unbekannt'})),
                Text('Flosa-Statuscode: ' + (network!.onlineCode?.toString() ?? 'unbekannt')),
                const Text('Der Statuscode ist noch nicht als WLAN- oder Cloud-Status verifiziert. Die WLAN-Verbindung im Router prüfen.'),
                if (network!.type == 1) Text('SSID: ' + network!.ssid),
                if (network!.type == 0) Text('IP: ' + network!.lanIp),
                if (network!.type == 2) Text('LTE RSSI: ' + (network!.lteRssi?.toString() ?? 'unbekannt')),
                if (wifiWritten && (network!.type != 1 || network!.ssid != ssid.text))
                  const Text('WLAN-Name stimmt noch nicht überein.'),
              ])),
            const Divider(),
            const BHeading('OCPP-Testverbindung', subtitle: 'Manuell provisionierte Teststation'),
            const BNotice('Nur individuell erstellte Testzugangsdaten verwenden. '
              'Pfad und Charge Point ID aus ChargeVisor übernehmen. '
              'Keine produktiven Stations-IDs. Ausschließlich WSS.'),
            const SizedBox(height: 10),
            field(host, 'Server (Hostname)', changed: invalidateOcpp),
            field(port, 'Port', keyboard: TextInputType.number, changed: invalidateOcpp),
            field(path, 'Serverpfad (genau laut Teststation)', changed: invalidateOcpp),
            field(user, 'OCPP-Benutzer / Charge Point ID', changed: invalidateOcpp),
            field(password, 'OCPP-Testpasswort', secret: true, changed: invalidateOcpp),
            action('Vorhandene OCPP-Konfiguration auslesen', () async {
              final result = await client.readOcpp(protocol());
              if (mounted) setState(() {
                ocppSummary = result; status = 'OCPP-Konfiguration gelesen.';
              });
            }, enabled: canRead),
            if (ocppSummary != null)
              BCard(child: Text((ocppSummary!['server'] ?? '') + ':' +
                (ocppSummary!['server_port'] ?? '') + '/' +
                (ocppSummary!['server_path'] ?? '') + '\nGeräte-ID: ' +
                (ocppSummary!['server_user'] ?? ''))),
            action('OCPP-Konfiguration übertragen', () async {
              final settings = config();
              final accepted = await showDialog<bool>(context: context,
                builder: (context) => AlertDialog(
                  title: const Text('Testserver konfigurieren?'),
                  content: const Text('Dies ändert die Serververbindung der ausgewählten '
                    'Muster-Wallbox. Sie kann vom bisherigen Server getrennt werden.'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Abbrechen')),
                    FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Übertragen')),
                  ]));
              if (accepted != true || !mounted) return;
              ocppWritten = false; ocppVerified = false;
              await client.writeOcpp(protocol(), settings);
              if (mounted) setState(() {
                ocppWritten = true; status = 'OCPP-Befehl bestätigt. Jetzt Konfiguration auslesen.';
              });
            }, enabled: canRead && user.text.isNotEmpty && password.text.isNotEmpty),
            action('OCPP-Konfiguration überprüfen', () async {
              final matches = await client.verifyOcpp(protocol(), config());
              if (mounted) setState(() {
                ocppVerified = matches; error = !matches;
                status = matches ? 'OCPP-Konfiguration stimmt überein. '
                    'Cloud-Verbindung und Kontozuordnung sind noch nicht geprüft.'
                    : 'OCPP-Konfiguration stimmt nicht vollständig überein.';
              });
            }, enabled: canRead && user.text.isNotEmpty && password.text.isNotEmpty),
            if (ocppWritten || ocppVerified)
              const BNotice('Nächster Schritt: tatsächliche BootNotification '
                'und Gerätezuordnung in ChargeVisor prüfen. Lokale Bestätigung allein '
                'schaltet die Wallbox nicht frei.'),
            action('Bluetooth trennen', () async {
              await client.disconnect();
              if (mounted) setState(() {
                device = null; keyInput.text = widget.setupCode?.bleKey ?? ''; wifiPassword.clear(); password.clear();
                clearVerification(); status = 'Bluetooth getrennt.';
              });
            }),
          ],
          if (busy) const LinearProgressIndicator(),
          const SizedBox(height: 10),
          BNotice(status, warning: error),
          const SizedBox(height: 8),
          ExpansionTile(
            title: const Text('Bluetooth-Diagnose'),
            subtitle: const Text('Nur Befehle, Antwortcodes, Dauer und Fehler – ohne Passwörter'),
            children: [
              ValueListenableBuilder<List<String>>(
                valueListenable: client.diagnostics,
                builder: (context, events, _) => Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    SelectableText(events.isEmpty ? 'Noch keine BLE-Ereignisse.'
                        : events.join('\n')),
                    const SizedBox(height: 12),
                    TextButton.icon(
                      onPressed: events.isEmpty ? null : () async {
                        await Clipboard.setData(ClipboardData(
                          text: 'BLITZ BLE Diagnose (ohne Nutzdaten)\n' + events.join('\n')));
                      },
                      icon: const Icon(Icons.copy),
                      label: const Text('Diagnose kopieren'),
                    ),
                    TextButton(
                      onPressed: busy ? null : client.clearDiagnostics,
                      child: const Text('Diagnose leeren'),
                    ),
                  ]),
                ),
              ),
            ],
          ),
        ])),
    );
  }
}
