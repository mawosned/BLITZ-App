import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';

import '../config/build_config.dart';
import '../services/ble/flosa_ble_client.dart';
import '../services/ble/flosa_protocol.dart';
import '../services/ble/offline_setup_code.dart';
import '../services/commissioning.dart';
import '../services/consumer_api.dart';
import '../ui/bluetooth_search_pulse.dart';
import '../ui/brand.dart';

class BleProvisioningScreen extends StatefulWidget {
  const BleProvisioningScreen({super.key, this.setupCode, this.nearbyDevice});

  final OfflineSetupCode? setupCode;
  final DiscoveredDevice? nearbyDevice;

  @override
  State<BleProvisioningScreen> createState() => _BleProvisioningScreenState();
}

class _BleProvisioningScreenState extends State<BleProvisioningScreen> {
  final consumer = ConsumerApi();
  final client = FlosaBleClient();
  final keyInput = TextEditingController();
  final ssid = TextEditingController();
  final wifiPassword = TextEditingController();

  List<DiscoveredDevice> devices = [];
  DiscoveredDevice? device;
  BleNetworkStatus? network;
  bool busy = false;
  bool error = false;
  bool useWifi = true;
  bool setupStarted = false;
  bool scanning = false;
  bool recoverySuggested = false;
  bool recoveryPending = false;
  String status = '';
  String? get serial {
    final name = device?.name.trim().toLowerCase() ?? '';
    return FlosaBleClient.deviceName(name) ? name.substring(4) : null;
  }

  FlosaProtocol protocol() => FlosaProtocol(key: keyInput.text);

  String deviceLabel(DiscoveredDevice candidate) {
    final name = candidate.name.trim();
    return name.isEmpty
        ? 'Wallbox'
        : name.replaceFirst(RegExp('^ble_', caseSensitive: false), '');
  }

  @override
  void initState() {
    super.initState();
    keyInput.text = widget.setupCode?.bleKey ?? '';
    client.link.addListener(linkChanged);
    final nearby = widget.nearbyDevice;
    if (nearby != null) {
      device = nearby;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(run(() => connect(nearby)));
      });
    }
  }

  @override
  void dispose() {
    client.link.removeListener(linkChanged);
    unawaited(client.disconnect());
    keyInput.dispose();
    ssid.dispose();
    wifiPassword.dispose();
    consumer.dispose();
    super.dispose();
  }

  void linkChanged() {
    if (!mounted) return;
    setState(() {
      if (!client.connected && device != null && !busy) {
        status = 'Bluetooth getrennt.';
      }
    });
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = false;
    });
    try {
      await action();
    } on BlePilotException catch (e) {
      showStatus(e.message, warning: true);
    } on ConsumerApiException catch (e) {
      showStatus(e.message, warning: true);
    } on TimeoutException {
      showStatus('Keine Antwort. Prüfe die Verbindung und versuche es erneut.',
          warning: true);
    } catch (_) {
      showStatus('Die Einrichtung konnte nicht fortgesetzt werden.',
          warning: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void showStatus(String message, {bool warning = false}) {
    if (mounted)
      setState(() {
        status = message;
        error = warning;
      });
  }

  Future<void> scan() async {
    setState(() {
      devices = [];
      device = null;
      network = null;
      setupStarted = false;
      recoverySuggested = false;
      recoveryPending = false;
      scanning = true;
      status = '';
    });
    try {
      final result = await client.scan();
      if (!mounted) return;
      final expected = widget.setupCode?.serial;
      setState(() {
        devices = result.candidates
            .where((candidate) =>
                expected == null ||
                candidate.name.trim().toLowerCase() == 'ble_$expected')
            .toList();
        status = devices.isEmpty ? 'Keine Wallbox gefunden.' : '';
      });
    } finally {
      if (mounted) setState(() => scanning = false);
    }
  }

  Future<void> connect(DiscoveredDevice selected) async {
    if (device?.id != selected.id) {
      keyInput.text = widget.setupCode?.bleKey ?? '';
      ssid.clear();
      wifiPassword.clear();
      network = null;
      setupStarted = false;
      recoverySuggested = false;
      recoveryPending = false;
    }
    device = selected;
    final name = serial;
    if (name == null && widget.nearbyDevice != null) {
      throw const BlePilotException(
          'Die Seriennummer dieser Wallbox wurde über Bluetooth noch nicht empfangen.');
    }
    if (name != null && !BlitzBuildConfig.demoOnly) {
      showStatus('Zugang zur Wallbox wird geprüft …');
      recoveryPending = await consumer.pendingRecovery(name) != null;
      String? assigned;
      if (!recoveryPending) {
        try {
          assigned = await consumer.assignedChargerId(name);
        } on Exception {
          if (widget.nearbyDevice != null) rethrow;
          // Local network configuration remains available without the cloud.
        }
      }
      if (!mounted) return;
      if (assigned != null) {
        client.traceOcpp(OcppStep.assigned);
        Navigator.of(context).pop(assigned);
        return;
      }
      if (widget.nearbyDevice != null) recoverySuggested = true;
    }
    showStatus('Bluetooth-Verbindung wird aufgebaut …');
    await client.connect(selected);
    final saved = await OfflineSetupCredentials().read();
    if (!mounted) return;
    if (keyInput.text.isEmpty && saved != null && saved.serial == serial) {
      keyInput.text = saved.bleKey;
    }
    showStatus(recoverySuggested && !recoveryPending
        ? 'Für den Online-Zugriff auf diese Wallbox brauchst du den Wiederherstellungscode.'
        : 'Bluetooth verbunden.');
    if (keyInput.text.isNotEmpty) await readNetwork();
  }

  Future<void> readNetwork() async {
    final result = await client.network(protocol());
    if (!mounted) return;
    setState(() {
      network = result;
      if (result.type == 0) useWifi = false;
      if (result.type == 1) {
        useWifi = true;
        if (ssid.text.isEmpty) ssid.text = result.ssid;
      }
    });
    final name = serial;
    if (name != null) {
      try {
        await OfflineSetupCredentials()
            .save(OfflineSetupCode(serial: name, bleKey: keyInput.text));
      } catch (_) {
        // The current Bluetooth connection can continue without cached access.
      }
    }
  }

  Future<void> saveWifi() async {
    final name = ssid.text;
    try {
      await client.writeWifi(protocol(), name, wifiPassword.text);
    } on BleUnexpectedReplyException {
      // Read back before deciding whether the device accepted the settings.
    } finally {
      wifiPassword.clear();
    }
    if (!mounted) return;
    try {
      await readNetwork();
      showStatus(network?.type == 1 && network?.ssid == name
          ? 'WLAN-Einstellungen übernommen.'
          : 'Bitte prüfe die WLAN-Verbindung der Wallbox.');
    } on BlePilotException {
      showStatus('Verbinde dich erneut per Bluetooth, um das WLAN zu prüfen.');
    }
  }

  Future<void> commission({bool checkOnly = false}) async {
    final name = serial;
    if (name == null) {
      throw const BlePilotException('Die Seriennummer der Wallbox fehlt.');
    }
    if (widget.setupCode != null && widget.setupCode!.serial != name) {
      throw const BlePilotException(
          'Der Einrichtungscode gehört zu einer anderen Wallbox.');
    }
    if (recoveryPending) {
      await recover();
      return;
    }
    setupStarted = true;
    final Map<String, dynamic>? result;
    try {
      result = await Commissioning(consumer).connect(
        serial: name,
        deviceKey: checkOnly ? null : keyInput.text,
        matches: (config) => client.verifyOcpp(protocol(), config),
        write: (config) => client.writeOcpp(protocol(), config),
        active: () => mounted,
        trace: client.traceOcpp,
        report: showStatus,
      );
    } on ConsumerApiException catch (e) {
      client.traceOcpp(OcppStep.failed, httpStatus: e.status);
      if (e.code == 'POSSESSION_REQUIRED') {
        try {
          client.traceSetupReference(await consumer.phoneFingerprint(name));
        } catch (_) {
          // Keep the original error if the local reference is unavailable.
        }
        if (mounted) setState(() => recoverySuggested = true);
      }
      rethrow;
    } catch (_) {
      client.traceOcpp(OcppStep.failed);
      rethrow;
    }
    if (!mounted || result == null) return;
    final chargerId = result['chargerId'];
    if (result['status'] != 'completed' || chargerId is! String) {
      throw const BlePilotException(
          'Die Aktivierung konnte nicht abgeschlossen werden.');
    }
    try {
      await consumer.clearProof(name);
    } catch (_) {
      // The session and recovery code have already been saved.
    }
    if (mounted) Navigator.of(context).pop(chargerId);
  }

  Future<String?> askForRecoveryCode() async {
    String code = '';
    return showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('Zugang wiederherstellen'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text(
                'Verbinde deine bereits eingerichtete Wallbox mit diesem Smartphone.'),
            const SizedBox(height: 12),
            TextField(
              autofocus: true,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration:
                  const InputDecoration(labelText: 'Wiederherstellungscode'),
              onChanged: (value) =>
                  update(() => code = value.replaceAll(RegExp(r'\s+'), '')),
            ),
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Abbrechen')),
            FilledButton(
              onPressed:
                  code.isEmpty ? null : () => Navigator.pop(context, code),
              child: const Text('Wiederherstellen'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> recover() async {
    final name = serial;
    if (name == null || !client.connected || keyInput.text.isEmpty) {
      throw const BlePilotException(
          'Verbinde die Wallbox und gib den Geräteschlüssel ein.');
    }
    final code = recoveryPending ? null : await askForRecoveryCode();
    if (!mounted || (!recoveryPending && code == null)) return;
    showStatus('Zugang wird wiederhergestellt …');
    await client.network(protocol());
    if (!mounted) return;
    String? chargerId;
    try {
      chargerId = await Commissioning(consumer).recoverAccess(
        serial: name,
        code: code,
        matches: (config) => client.verifyOcpp(protocol(), config),
        write: (config) => client.writeOcpp(protocol(), config),
        active: () => mounted,
      );
    } finally {
      if (mounted) {
        final pending = await consumer.pendingRecovery(name) != null;
        if (mounted) setState(() => recoveryPending = pending);
      }
    }
    if (mounted && chargerId != null) {
      client.traceOcpp(OcppStep.recovered);
      Navigator.of(context).pop(chargerId);
    }
  }

  Widget action(
    String label,
    Future<void> Function() callback, {
    bool enabled = true,
    IconData? icon,
    bool filled = true,
  }) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 9),
        child: SizedBox(
            width: double.infinity,
            child: BButton(
              label: label,
              icon: icon,
              filled: filled,
              onPressed: busy || !enabled ? null : () => run(callback),
            )),
      );

  Widget field(
    TextEditingController controller,
    String label, {
    bool secret = false,
    VoidCallback? changed,
  }) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: controller,
          enabled: !busy,
          obscureText: secret,
          autocorrect: false,
          enableSuggestions: false,
          onChanged: (_) => setState(() => changed?.call()),
          decoration: InputDecoration(labelText: label),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final linked = client.connected;
    final canConfigure = linked && keyInput.text.isNotEmpty;
    final reopening = widget.nearbyDevice != null;
    final observed = network;
    final networkName = switch (observed?.type) {
      0 => 'LAN',
      1 => observed!.ssid.isEmpty ? 'WLAN' : observed.ssid,
      2 => 'Mobilfunk',
      _ => null,
    };
    return Scaffold(
      backgroundColor: BlitzStyle.background(context),
      appBar: AppBar(
        title: const BlitzLogo(width: 84),
        backgroundColor: BlitzStyle.background(context),
      ),
      body: SafeArea(
          child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
        children: [
          BHeading(reopening ? 'Wallbox öffnen' : 'Wallbox einrichten'),
          const SizedBox(height: 12),
          if (!FlosaBleClient.supported)
            const BNotice('Bluetooth ist auf diesem Gerät nicht verfügbar.',
                warning: true),
          if (reopening) ...[
            if (serial != null) Text(serial!),
          ] else if (scanning) ...[
            const SizedBox(height: 16),
            const Center(child: BluetoothSearchPulse()),
            const SizedBox(height: 8),
            const Center(
                child: Text('Wallbox wird gesucht …',
                    style:
                        TextStyle(fontWeight: FontWeight.w800, fontSize: 19))),
            const SizedBox(height: 20),
          ] else ...[
            action(devices.isEmpty ? 'Wallbox suchen' : 'Erneut suchen', scan,
                enabled: FlosaBleClient.supported,
                icon: Icons.bluetooth_searching,
                filled: devices.isEmpty),
            if (devices.isNotEmpty)
              BHeading(devices.length == 1
                  ? 'Wallbox gefunden'
                  : 'Wallboxen gefunden'),
            for (final found in devices)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: BCard(
                  glow: device?.id == found.id,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                  child: ListTile(
                    enabled: !busy,
                    leading: const Icon(Icons.ev_station_outlined,
                        color: BlitzStyle.mint),
                    title: Text(deviceLabel(found),
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    trailing: device?.id == found.id && linked
                        ? const Icon(Icons.check_circle, color: BlitzStyle.mint)
                        : const Icon(Icons.chevron_right),
                    onTap: busy ? null : () => run(() => connect(found)),
                  ),
                ),
              ),
          ],
          if (device != null) ...[
            const Divider(),
            if (widget.setupCode == null)
              field(keyInput, 'Geräteschlüssel',
                  secret: true, changed: () => network = null),
            if (!linked)
              action(
                  reopening ? 'Erneut versuchen' : 'Bluetooth erneut verbinden',
                  () => connect(device!),
                  icon: Icons.bluetooth_connected),
            if (linked && !reopening) ...[
              const BHeading('Netzwerk'),
              if (networkName != null)
                BNotice('Netzwerk der Wallbox: $networkName'),
              BSegment(
                  labels: const ['WLAN', 'LAN'],
                  selected: useWifi ? 0 : 1,
                  onSelected: (index) {
                    if (!busy) setState(() => useWifi = index == 0);
                  }),
              const SizedBox(height: 10),
              if (useWifi) ...[
                field(ssid, 'WLAN-Name'),
                field(wifiPassword, 'WLAN-Passwort', secret: true),
                action('WLAN speichern', saveWifi,
                    filled: false,
                    enabled: canConfigure && ssid.text.isNotEmpty,
                    icon: Icons.wifi),
              ] else if (observed?.type != 0)
                const BNotice(
                    'Verbinde die Wallbox per LAN-Kabel mit dem Router.'),
              if (canConfigure && observed == null)
                action('Netzwerk prüfen', readNetwork, filled: false),
              if (!BlitzBuildConfig.demoOnly &&
                  !recoverySuggested &&
                  !recoveryPending)
                action('Wallbox verbinden', () => commission(),
                    enabled: canConfigure),
            ],
            if (linked && !BlitzBuildConfig.demoOnly && serial != null)
              action(
                  recoveryPending
                      ? 'Wiederherstellung fortsetzen'
                      : 'Zugang wiederherstellen',
                  recover,
                  enabled: canConfigure,
                  icon: Icons.key_outlined,
                  filled: recoverySuggested || recoveryPending),
            if (setupStarted && !recoveryPending && !recoverySuggested)
              action(
                  'Verbindungsstatus prüfen', () => commission(checkOnly: true),
                  filled: false),
          ],
          if (busy && !scanning) const LinearProgressIndicator(),
          if (status.isNotEmpty) BNotice(status, warning: error),
          ExpansionTile(
            title: const Text('Bluetooth-Diagnose'),
            children: [
              ValueListenableBuilder<List<String>>(
                valueListenable: client.diagnostics,
                builder: (context, events, _) => Column(children: [
                  SelectableText(events.isEmpty
                      ? 'Noch keine Ereignisse.'
                      : events.join('\n')),
                  TextButton.icon(
                    onPressed: events.isEmpty
                        ? null
                        : () async {
                            await Clipboard.setData(ClipboardData(
                                text: FlosaBleClient.supportLog(events)));
                          },
                    icon: const Icon(Icons.copy),
                    label: const Text('Protokoll kopieren'),
                  ),
                ]),
              ),
            ],
          ),
        ],
      )),
    );
  }
}
