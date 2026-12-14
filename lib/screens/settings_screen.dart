import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/demo_store.dart';
import '../config/build_config.dart';
import '../services/ble/flosa_ble_client.dart';
import '../services/consumer_api.dart';
import '../ui/brand.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.store, required this.darkMode,
    required this.onInstaller});
  final BlitzDemoStore store;
  final ValueNotifier<bool> darkMode;
  final VoidCallback onInstaller;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController price;
  @override
  void initState() {
    super.initState();
    price = TextEditingController(text: widget.store.tariff
      .toStringAsFixed(2).replaceAll('.', ','));
    widget.store.addListener(refresh);
  }
  @override
  void dispose() {
    widget.store.removeListener(refresh);
    price.dispose();
    super.dispose();
  }
  void refresh() { if (mounted) setState(() {}); }

  Future<void> connectStaging() async {
    final controller = TextEditingController();
    final password = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('BLITZ Testserver'),
        content: Column(mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(BlitzBuildConfig.liveControlsEnabled
              ? 'Operator-Test: Anmeldung mit dem separaten BLITZ-Testpasswort. '
                'Danach stehen Start/Stop, Ampere-Regelung und RFID bereit. '
                'Nur deine eigene freigegebene Wallbox verwenden, '
                'niemals den OCPP-Adminschlüssel eingeben.'
              : 'Nur Lesemodus. Anmeldung mit dem separaten BLITZ-Testpasswort, '
                'nicht mit dem OCPP-Adminschlüssel.'),
            const SizedBox(height: 12),
            TextField(controller: controller, obscureText: true,
              decoration: const InputDecoration(labelText: 'Testpasswort'),
              onSubmitted: (value) => Navigator.pop(ctx, value)),
          ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx),
            child: const Text('Abbrechen')),
          FilledButton(onPressed: () => Navigator.pop(ctx, controller.text),
            child: const Text('Verbinden')),
        ],
      ),
    );
    controller.dispose();
    if (!mounted || password == null || password.isEmpty) return;
    try {
      await widget.store.connectLive(password);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(BlitzBuildConfig.liveControlsEnabled
            ? 'Walectra-Testserver verbunden · OCPP-Steuerung und RFID aktiv.'
            : 'Walectra-Staging verbunden – echte Daten, nur Lesen.')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(e.toString().replaceFirst('Bad state: ', ''))));
      }
    }
  }

  Future<String?> inputPin(String title) async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(controller: controller,
          obscureText: true, maxLength: 8,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: '4–8-stellige PIN')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Abbrechen')),
          FilledButton(onPressed: () => Navigator.pop(ctx, controller.text),
            child: const Text('Bestätigen')),
        ],
      ),
    );
    controller.dispose();
    return result;
  }

  Future<void> setProtection(bool enabled) async {
    final store = widget.store;
    if (enabled) {
      final pin = await inputPin('Optionale Installateur-PIN festlegen');
      if (!mounted || pin == null) return;
      if (!RegExp(r'^[0-9]{4,8}$').hasMatch(pin)) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('PIN muss 4–8 Ziffern enthalten')));
        return;
      }
      store.installerPin = pin;
      store.installerProtected = true;
      setState(() {});
    } else {
      final pin = await inputPin('Installateur-Sperre deaktivieren');
      if (!mounted || pin == null) return;
      if (pin == store.installerPin) {
        store.installerPin = null;
        store.installerProtected = false;
        setState(() {});
      } else {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('PIN falsch. Später sicherer Support-Reset über Backend.')));
      }
    }
  }

  Future<void> saveTariff() async {
    final result = double.tryParse(price.text.replaceAll(',', '.'));
    if (result == null || result < 0 || result > 10) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Bitte Strompreis zwischen 0,00 und 10,00 eingeben.')));
      return;
    }
    widget.store.setTariff(result);
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('Strompreis in der Demo aktualisiert.')));
  }

  Future<void> resetDemo() async {
    final result = await showDialog<bool>(context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Demo-Daten zurücksetzen?'),
        content: const Text('Neue Demo-Wallboxen, Karten und Zeitpläne '
          'werden entfernt. Das betrifft keine echte Hardware.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Abbrechen')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Zurücksetzen')),
        ]));
    if (result == true) {
      widget.store.reset();
      if (mounted) demoToast(context, 'Demo-Daten zurückgesetzt');
    }
  }

  Future<void> showSetupInfo(String title, String value, String empty) async {
    await showDialog<void>(context: context, builder: (context) => AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(child: SelectableText(value.isEmpty ? empty : value)),
      actions: [
        if (value.isNotEmpty)
          TextButton(onPressed: () async {
            await Clipboard.setData(ClipboardData(text: value));
            if (context.mounted) Navigator.pop(context);
          }, child: const Text('Kopieren')),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Schließen')),
      ],
    ));
  }

  Future<void> showRecoveryCode() async {
    final api = ConsumerApi();
    try {
      final code = await api.recoveryCode(widget.store.activeChargerId);
      if (!mounted) return;
      await showSetupInfo('Wiederherstellungscode', code ?? '',
        'Auf diesem Gerät ist kein Wiederherstellungscode gespeichert.');
    } finally {
      api.dispose();
    }
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(7, 14, 7, 30), children: [
      const BHeading('Einstellungen'),
      const SizedBox(height: 14),
      BCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Betriebsart', style: TextStyle(
          fontSize: 13, fontWeight: FontWeight.w800)),
        const SizedBox(height: 9),
        BSegment(labels: const ['Online', 'Offline'],
          selected: widget.store.offlineMode ? 1 : 0,
          onSelected: (index) => widget.store.setOfflineMode(index == 1)),
        const SizedBox(height: 9),
        Text(widget.store.offlineMode
          ? 'Direkte Bluetooth-Verbindung mit der Wallbox.'
          : 'Zugriff auf die Wallbox und deinen Ladeverlauf über ChargeVisor.',
          style: TextStyle(fontSize: 10, color: BlitzStyle.muted(context))),
        if (widget.store.offlineMode) ...[
          const SizedBox(height: 8),
          const BNotice('Offline siehst du die zuletzt synchronisierten Ladevorgänge.'),
        ],
      ])),
      const SizedBox(height: 11),
      if (BlitzBuildConfig.demoOnly) ...[
        const BNotice('TESTFLIGHT-DEMO · Alle Wallboxen, RFID-Karten und Ladevorgänge sind simuliert. Es werden keine Befehle an echte Hardware gesendet.'),
        const SizedBox(height: 11),
      ] else if (BlitzBuildConfig.blePilot) ...[
        BCard(child: Column(children: [
          if (widget.store.liveMode)
            ListTile(
              leading: const Icon(Icons.key_outlined),
              title: const Text('Wiederherstellungscode'),
              onTap: showRecoveryCode,
            ),
          ListTile(
            leading: const Icon(Icons.bluetooth),
            title: const Text('Bluetooth-Diagnose'),
            onTap: () => showSetupInfo('Bluetooth-Diagnose',
              FlosaBleClient.lastSupportLog, 'Noch keine Ereignisse.'),
          ),
        ])),
      ] else ...[
      if (!widget.store.offlineMode) BCard(glow: widget.store.liveMode, child: Column(
        crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Walectra-Testserver', style: TextStyle(
            fontSize: 13, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text(widget.store.liveMode
            ? (BlitzBuildConfig.liveControlsEnabled
                ? 'LIVE / STEUERUNG · Start/Stop, Ladestrom, RFID und Diagnose'
                : 'LIVE / LESETEST · Echte Daten, keine Fernsteuerung')
            : 'Demo aktiv · Reale Daten nur nach geschützter Anmeldung',
            style: TextStyle(fontSize: 10,
              color: BlitzStyle.muted(context))),
          const SizedBox(height: 10),
          if (widget.store.liveError != null)
            BNotice('Server: ${widget.store.liveError}', warning: true),
          const SizedBox(height: 8),
          SizedBox(width: double.infinity, child: BButton(
            label: widget.store.liveLoading ? 'Verbinde…'
              : widget.store.liveMode ? 'Testserver trennen'
              : 'Mit Testserver verbinden',
            icon: widget.store.liveMode
                ? Icons.link_off : Icons.cloud_outlined,
            onPressed: widget.store.liveLoading ? null
              : widget.store.liveMode
                ? widget.store.disconnectLive : connectStaging)),
          if (widget.store.liveMode) ...[
            const SizedBox(height: 9),
            SizedBox(width: double.infinity, child: BButton(
              label: 'Serverdaten aktualisieren', icon: Icons.sync,
              filled: false, compact: true,
              onPressed: widget.store.refreshLive)),
          ],
        ])),
      ],
      const SizedBox(height: 11),
      BCard(child: Row(children: [
        Container(width: 40, height: 40, alignment: Alignment.center,
          decoration: BoxDecoration(color: BlitzStyle.mint.withAlpha(23),
            borderRadius: BorderRadius.circular(12)),
          child: const Text('I', style: TextStyle(
            color: BlitzStyle.mint, fontSize: 18, fontWeight: FontWeight.w800))),
        const SizedBox(width: 12),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Info', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
          Text('Hilfe und Support',
            style: TextStyle(fontSize: 10, color: BlitzStyle.muted(context))),
        ]),
      ])),
      const SizedBox(height: 11),
      BCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Eyebrow('SPRACHE'),
        const SizedBox(height: 12),
        BSegment(labels: const ['Deutsch', 'English'],
          selected: widget.store.german ? 0 : 1,
          onSelected: (i) => widget.store.setLanguage(i == 0)),
        if (!widget.store.german) ...[
          const SizedBox(height: 8),
          Text('English translations are being added screen by screen.',
            style: TextStyle(fontSize: 9, color: BlitzStyle.muted(context))),
        ],
      ])),
      const SizedBox(height: 11),
      BCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Eyebrow('STROMTARIF'),
        const SizedBox(height: 12),
        const Eyebrow('STROMPREIS'),
        const SizedBox(height: 7),
        Row(children: [
          Expanded(child: SizedBox(height: 39, child: TextField(
            controller: price, keyboardType: const TextInputType.numberWithOptions(
              decimal: true),
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
            decoration: const InputDecoration(
              contentPadding: EdgeInsets.symmetric(horizontal: 12),
              suffixText: '€ pro kWh')))),
          const SizedBox(width: 7),
          BButton(label: 'Speichern', compact: true, onPressed: saveTariff),
        ]),
        const SizedBox(height: 11),
        Text('Grundlage für die Kostenberechnung im Verlauf.',
          style: TextStyle(fontSize: 9, color: BlitzStyle.muted(context))),
      ])),
      const SizedBox(height: 11),
      BCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Eyebrow('DARSTELLUNG'),
        const SizedBox(height: 12),
        ValueListenableBuilder<bool>(
          valueListenable: widget.darkMode,
          builder: (context, dark, _) => BSegment(
            labels: const ['Dunkel', 'Hell'],
            selected: dark ? 0 : 1,
            onSelected: (i) => widget.darkMode.value = i == 0,
          ),
        ),
        const SizedBox(height: 11),
        Text('☾  Smartes Laden. Zuhause.',
          style: TextStyle(fontSize: 10, color: BlitzStyle.muted(context))),
      ])),
      const SizedBox(height: 11),
      if (!BlitzBuildConfig.blePilot || BlitzBuildConfig.demoOnly) ...[
      BCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Eyebrow('DEMO-MODUS'),
        const SizedBox(height: 14),
        Text('Alle Wallbox-Daten sind simuliert. Es besteht keine '
          'Verbindung zu echter Hardware.',
          style: TextStyle(fontSize: 10, height: 1.45,
            color: BlitzStyle.muted(context))),
        const SizedBox(height: 11),
        SizedBox(width: double.infinity, child: BButton(
          label: 'Demo-Daten zurücksetzen', icon: Icons.refresh,
          filled: false, compact: true, onPressed: resetDemo)),
        const SizedBox(height: 8),
        if (!widget.store.liveMode)
          SizedBox(width: double.infinity, child: BButton(
            label: 'Ersteinrichtung erneut ansehen',
            icon: Icons.bluetooth_searching,
            filled: false, compact: true,
            onPressed: widget.store.replayFirstRun)),
      ])),
      const SizedBox(height: 11),
      BCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Eyebrow('ZUGRIFF & EIGENTUM'),
        const SizedBox(height: 14),
        const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.verified_user_outlined, size: 14, color: BlitzStyle.mint),
          SizedBox(width: 9),
          Expanded(child: Text('Wallboxen sind an dein Konto gebunden und '
            'nur für dich sichtbar. Eigentumsübertragungen laufen später '
            'über einen sicheren Backend-Prozess.',
            style: TextStyle(fontSize: 10, height: 1.55))),
        ]),
      ])),
      const SizedBox(height: 11),
      BCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Eyebrow('INSTALLER / FACHBETRIEB'),
        const SizedBox(height: 12),
        Text('Netzwerk, OCPP, Modbus und digitale Eingänge – '
          'vorbehalten für den Fachbetrieb. Der normale Ladebetrieb '
          'zeigt diese Werte nicht.',
          style: TextStyle(fontSize: 10, height: 1.55,
            color: BlitzStyle.muted(context))),
        const SizedBox(height: 12),
        SizedBox(width: double.infinity, child: BButton(
          label: 'Installer-Einstellungen', icon: Icons.handyman_outlined,
          filled: false, compact: true, onPressed: widget.onInstaller)),
        const SizedBox(height: 12),
        Row(children: [
          const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Optionalen PIN-Schutz aktivieren',
                style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700)),
              SizedBox(height: 3),
              Text('Standardmäßig offen – PIN nur auf Wunsch',
                style: TextStyle(fontSize: 9)),
            ],
          )),
          Switch(value: widget.store.installerProtected,
            activeThumbColor: BlitzStyle.mint, onChanged: setProtection),
        ]),
        const SizedBox(height: 8),
        const BNotice('Einheitlicher Mastercode wie 0000 ist '
          'keine sichere Lösung. Später: Support-Freigabe und '
          'PIN-Wiederherstellung über das Backend.'),
      ])),
      const SizedBox(height: 11),
      BCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Eyebrow('SICHERHEIT'),
        const SizedBox(height: 12),
        BButton(label: 'Passwort zurücksetzen (folgt)', icon: Icons.key_outlined,
          filled: false, compact: true,
          onPressed: () => demoToast(context, 'Kontopasswort zurücksetzen')),
      ])),
      const SizedBox(height: 11),
      ],
      BCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Eyebrow('ÜBER BLITZ'),
        const SizedBox(height: 11),
        BButton(label: 'Impressum', icon: Icons.description_outlined,
          filled: false, compact: true,
          onPressed: () => showDialog<void>(context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Impressum'),
              content: const Text('BLITZ – Wallbox-App\n'
                'Anbieter: Walectra\n'
                'Die vollständigen rechtlichen Angaben '
                'werden vor Veröffentlichung ergänzt.'),
              actions: [
                FilledButton(onPressed: () => Navigator.pop(ctx),
                  child: const Text('Schließen')),
              ],
            ))),
        const SizedBox(height: 19),
        const Center(child: BlitzLogo(width: 86)),
        if (!BlitzBuildConfig.blePilot || BlitzBuildConfig.demoOnly) ...[
          const SizedBox(height: 7),
          Center(child: Text('Version 0.2 · UI-Demo',
            style: TextStyle(fontSize: 10, color: BlitzStyle.muted(context)))),
        ],
      ])),
    ],
  );
}
