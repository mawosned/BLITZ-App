import 'dart:async';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../models/demo_store.dart';
import '../ui/brand.dart';
import '../config/build_config.dart';
import 'ble_provisioning_screen.dart';
import '../services/ble/offline_setup_code.dart';

/// Guided introduction shown only before a local demo device is paired.
/// Bluetooth discovery, network provisioning and pairing are simulations.
/// The QR path opens the actual device camera but ignores real codes.
class FirstRunSetupScreen extends StatefulWidget {
  const FirstRunSetupScreen({super.key, required this.store});
  final BlitzDemoStore store;

  @override
  State<FirstRunSetupScreen> createState() => _FirstRunSetupScreenState();
}

enum _SetupStep { choice, bluetooth, qr, found, pairing }

class _FirstRunSetupScreenState extends State<FirstRunSetupScreen>
    with SingleTickerProviderStateMixin {
  _SetupStep step = _SetupStep.choice;
  late final AnimationController pulse;
  Timer? discoveryTimer;
  Timer? pairingTimer;
  bool saving = false;
  bool scanningCode = false;
  String? qrError;
  Future<void> readSetupCode(BarcodeCapture capture) async {
    if (scanningCode || !mounted || BlitzBuildConfig.demoOnly || !BlitzBuildConfig.blePilot) return;
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue;
      if (raw == null) continue;
      final code = OfflineSetupCode.tryParse(raw);
      if (code == null) {
        setState(() => qrError = 'Unbekanntes QR-Format. Bitte Bluetooth-Suche verwenden.');
        continue;
      }
      scanningCode = true;
      await openConsumerSetup(code);
      if (mounted) setState(() { scanningCode = false; step = _SetupStep.choice; });
      return;
    }
  }

  Future<void> openConsumerSetup([OfflineSetupCode? code]) async {
    final id = await Navigator.of(context).push(MaterialPageRoute<String>(
      builder: (_) => BleProvisioningScreen(setupCode: code)));
    if (!mounted || id == null) return;
    if (!await widget.store.finishConsumerSetup(id) && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Aktiviert, aber Dashboard noch nicht erreichbar. App erneut öffnen.')));
    }
  }

  @override
  void initState() {
    super.initState();
    pulse = AnimationController(vsync: this,
      duration: const Duration(milliseconds: 1850))..repeat();
  }

  @override
  void dispose() {
    discoveryTimer?.cancel();
    pairingTimer?.cancel();
    pulse.dispose();
    super.dispose();
  }

  void startBluetooth() {
    discoveryTimer?.cancel();
    setState(() => step = _SetupStep.bluetooth);
    discoveryTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && step == _SetupStep.bluetooth) {
        setState(() => step = _SetupStep.found);
      }
    });
  }

  void back() {
    discoveryTimer?.cancel();
    if (saving) return;
    setState(() => step = _SetupStep.choice);
  }

  Future<void> connectDemo() async {
    if (saving) return;
    setState(() {
      saving = true;
      step = _SetupStep.pairing;
    });
    await Future<void>.delayed(const Duration(milliseconds: 950));
    if (!mounted) return;
    await widget.store.finishFirstRun(model: 'BLITZ 11');
  }

  Widget demoNotice() => Container(
    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
    decoration: BoxDecoration(
      color: BlitzStyle.amber.withAlpha(19),
      border: Border.all(color: BlitzStyle.amber.withAlpha(70)),
      borderRadius: BorderRadius.circular(14)),
    child: const Row(children: [
      Icon(Icons.science_outlined, size: 17, color: BlitzStyle.amber),
      SizedBox(width: 9),
      Expanded(child: Text(
        'DEMO · Die Bluetooth-Suche und Kopplung sind simuliert. '
        'Es wird keine echte Wallbox eingerichtet.',
        style: TextStyle(fontSize: 10, height: 1.45))),
    ]),
  );

  Widget methodCard(IconData icon, String title, String detail,
      VoidCallback action) => BCard(onTap: action,
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 18),
        child: Row(children: [
          Container(width: 49, height: 49,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: BlitzStyle.mint.withAlpha(24),
              borderRadius: BorderRadius.circular(14)),
            child: Icon(icon, color: BlitzStyle.mint, size: 27)),
          const SizedBox(width: 13),
          Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(
                fontSize: 14, fontWeight: FontWeight.w800)),
              const SizedBox(height: 5),
              Text(detail, style: TextStyle(
                fontSize: 10, height: 1.4,
                color: BlitzStyle.muted(context))),
            ])),
          const Icon(Icons.arrow_forward_ios_rounded, size: 15),
        ]));

  Widget bluetoothPulse() => SizedBox(
    height: 232, width: 232,
    child: AnimatedBuilder(animation: pulse, builder: (context, _) {
      return Stack(alignment: Alignment.center, children: [
        for (var i = 2; i >= 0; i--)
          Container(
            width: 112 + 116 * ((pulse.value + i / 3) % 1),
            height: 112 + 116 * ((pulse.value + i / 3) % 1),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: BlitzStyle.mint.withAlpha(
                (100 * (1 - ((pulse.value + i / 3) % 1))).round())),
            )),
        Container(
          width: 112, height: 112,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const RadialGradient(colors: [
              Color(0xFF176A59), Color(0xFF0E302B),
            ]),
            border: Border.all(color: BlitzStyle.mint.withAlpha(145),
              width: 1.3),
            boxShadow: [BoxShadow(
              color: BlitzStyle.mint.withAlpha(35),
              blurRadius: 36, spreadRadius: 3,
            )]),
          child: const Icon(Icons.bluetooth_searching,
            size: 54, color: BlitzStyle.mint)),
      ]);
    }),
  );

  Widget header(String title, String subtitle) => Column(children: [
    const BlitzLogo(width: 128),
    const SizedBox(height: 34),
    Text(title, textAlign: TextAlign.center, style: const TextStyle(
      fontSize: 23, fontWeight: FontWeight.w800, letterSpacing: -.75)),
    const SizedBox(height: 9),
    Text(subtitle, textAlign: TextAlign.center, style: TextStyle(
      fontSize: 12, height: 1.55, color: BlitzStyle.muted(context))),
  ]);

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: BlitzStyle.background(context),
    body: GlowBackground(child: SafeArea(
      child: Center(child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 470),
        child: Padding(padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.only(top: 16, bottom: 16),
              child: Row(children: [
                if (step != _SetupStep.choice)
                  IconButton(onPressed: saving ? null : back,
                    icon: const Icon(Icons.arrow_back_ios_new, size: 19))
                else
                  const SizedBox(width: 48),
                const Spacer(),
                if (BlitzBuildConfig.demoOnly || !BlitzBuildConfig.blePilot) const DemoPill(tiny: true),
              ]),
            ),
            Expanded(child: SingleChildScrollView(
              child: Column(children: [
                if (step == _SetupStep.choice) ...[
                  const SizedBox(height: 22),
                  header('Willkommen bei BLITZ',
                    'Deine Wallbox. Deine Energie. Deine Kontrolle.\n'
                    'Verbinde jetzt deine erste BLITZ Wallbox.'),
                  const SizedBox(height: 37),
                  if (!BlitzBuildConfig.demoOnly && BlitzBuildConfig.blePilot) ...[
                    methodCard(Icons.bluetooth_searching,
                      'Wallbox über Bluetooth suchen',
                      'Echte BLITZ Wallbox verbinden und einrichten',
                      () => openConsumerSetup()),
                    const SizedBox(height: 13),
                    methodCard(Icons.qr_code_scanner,
                      'QR-Code scannen',
                      'Gerätekennung und Zugangsdaten scannen',
                      () => setState(() => step = _SetupStep.qr)),
                    const SizedBox(height: 13),
                    methodCard(Icons.bluetooth_outlined,
                      'Offline über Bluetooth',
                      'Lokaler Zugriff – derzeit eingeschränkter Funktionsumfang',
                      () { widget.store.setOfflineMode(true); }),
                  ] else ...[
                    methodCard(Icons.bluetooth_searching,
                      'Über Bluetooth suchen',
                      'Simulierte Wallbox suchen (Demo)',
                      startBluetooth),
                    const SizedBox(height: 13),
                    methodCard(Icons.qr_code_scanner,
                      'QR-Code scannen',
                      'Demo-Kameravorschau',
                      () => setState(() => step = _SetupStep.qr)),
                  ],
                  const SizedBox(height: 27),
                  if (BlitzBuildConfig.demoOnly || !BlitzBuildConfig.blePilot) demoNotice(),
                ] else if (step == _SetupStep.bluetooth) ...[
                  const SizedBox(height: 22),
                  header('Wallbox wird gesucht',
                    'Bluetooth-Suche läuft …\n'
                    'Deine BLITZ Wallbox sollte eingeschaltet sein.'),
                  const SizedBox(height: 15),
                  bluetoothPulse(),
                  const SizedBox(height: 6),
                  const Text('Suche nach Geräten in der Nähe …',
                    style: TextStyle(color: BlitzStyle.mint,
                      fontWeight: FontWeight.w700, fontSize: 12)),
                  const SizedBox(height: 26),
                  demoNotice(),
                ] else if (step == _SetupStep.qr) ...[
                  header('QR-Code scannen',
                    'Richte die Kamera auf den QR-Code deiner BLITZ Wallbox.'),
                  const SizedBox(height: 24),
                  ClipRRect(borderRadius: BorderRadius.circular(23),
                    child: SizedBox(height: 285,
                      child: Stack(fit: StackFit.expand, children: [
                        MobileScanner(
                          // Demo: camera preview is real, no scanned payload
                          // is interpreted, stored or sent to a server.
                          onDetect: readSetupCode,
                          errorBuilder: (context, error) => Container(
                            color: const Color(0xFF101C1E),
                            alignment: Alignment.center,
                            child: const Padding(
                              padding: EdgeInsets.all(22),
                              child: Text(
                                'Kamera nicht verfügbar. Prüfe die '
                                'Kameraberechtigung. Du kannst die '
                                'Demo-Wallbox trotzdem verbinden.',
                                textAlign: TextAlign.center),
                            )),
                        ),
                        IgnorePointer(child: Center(child: Container(
                          width: 182, height: 182,
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: BlitzStyle.mint, width: 2.5),
                            borderRadius: BorderRadius.circular(18)),
                          child: const Center(
                            child: Icon(Icons.qr_code_2,
                              color: Colors.white70, size: 56)),
                        ))),
                      ]))),
                  const SizedBox(height: 16),
                  Text(BlitzBuildConfig.demoOnly || !BlitzBuildConfig.blePilot
                    ? 'Demo-Kameravorschau'
                    : qrError ?? 'Walectra-Test-Einrichtungscode scannen. Herstellerformat noch nicht bestätigt.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 10, height: 1.5)),
                  const SizedBox(height: 21),
                  SizedBox(width: double.infinity,
                    child: BButton(
                      label: BlitzBuildConfig.demoOnly || !BlitzBuildConfig.blePilot
                        ? 'Demo-Wallbox ohne QR-Code verwenden' : 'Zur Bluetooth-Suche',
                      icon: Icons.bluetooth_searching,
                      onPressed: () => setState(() => step = BlitzBuildConfig.demoOnly || !BlitzBuildConfig.blePilot ? _SetupStep.found : _SetupStep.choice))),
                  const SizedBox(height: 16),
                  if (BlitzBuildConfig.demoOnly || !BlitzBuildConfig.blePilot) demoNotice(),
                ] else if (step == _SetupStep.found) ...[
                  const SizedBox(height: 27),
                  header('BLITZ gefunden!',
                    'Eine Wallbox ist bereit für die Einrichtung.'),
                  const SizedBox(height: 30),
                  BCard(glow: true, child: Row(children: [
                    Container(width: 61, height: 65,
                      decoration: BoxDecoration(
                        color: BlitzStyle.mint.withAlpha(23),
                        borderRadius: BorderRadius.circular(15)),
                      child: const Icon(Icons.ev_station,
                        size: 38, color: BlitzStyle.mint)),
                    const SizedBox(width: 14),
                    const Expanded(child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('BLITZ 11', style: TextStyle(
                          fontWeight: FontWeight.w800, fontSize: 17)),
                        SizedBox(height: 5),
                        Text('WAC11-4F2A-8831 · 11 kW',
                          style: TextStyle(fontSize: 10)),
                        SizedBox(height: 7),
                        Text('● Bereit zum Verbinden (Demo)',
                          style: TextStyle(
                            fontSize: 10, color: BlitzStyle.mint)),
                      ])),
                    const Icon(Icons.bluetooth_connected,
                      color: BlitzStyle.mint),
                  ])),
                  const SizedBox(height: 21),
                  SizedBox(width: double.infinity,
                    child: BButton(label: 'BLITZ verbinden',
                      icon: Icons.link, onPressed: connectDemo)),
                  const SizedBox(height: 24),
                  demoNotice(),
                ] else ...[
                  const SizedBox(height: 90),
                  header('Deine BLITZ wird eingerichtet',
                    'Demo-Verbindung wird vorbereitet …'),
                  const SizedBox(height: 45),
                  const CircularProgressIndicator(color: BlitzStyle.mint),
                  const SizedBox(height: 24),
                  const Text('BLITZ 11 verbinden',
                    style: TextStyle(color: BlitzStyle.mint)),
                ],
                const SizedBox(height: 35),
              ]),
            )),
          ]),
        ),
      )),
    )),
  );
}
