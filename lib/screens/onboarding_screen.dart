import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../models/demo_store.dart';
import '../ui/brand.dart';
import '../config/build_config.dart';
import 'ble_provisioning_screen.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, required this.store});
  final BlitzDemoStore store;
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  int stage = 0;
  String selectedDevice = 'BLITZ 11';
  String serial = 'WAC11-4F2A-8831';
  String network = 'Ethernet (LAN)';
  bool staticIp = false;
  bool usingQr = false;
  bool en = false;
  bool simulateNetworkFailure = false;
  final ssid = TextEditingController();
  final wifiPass = TextEditingController();
  final ip = TextEditingController(text: '192.168.178.42');
  final gateway = TextEditingController(text: '192.168.178.1');
  final subnet = TextEditingController(text: '255.255.255.0');
  final dns = TextEditingController(text: '1.1.1.1');

  @override
  void dispose() {
    ssid.dispose(); wifiPass.dispose(); ip.dispose(); gateway.dispose();
    subnet.dispose(); dns.dispose();
    super.dispose();
  }
  void next() {
    if (stage < 10) setState(() => stage++);
  }
  void previous() {
    if (stage > 0) {
      setState(() => stage--);
    } else {
      Navigator.of(context).pop();
    }
  }
  void chooseDevice(String name) {
    setState(() {
      selectedDevice = name;
      serial = name == 'BLITZ 11' ? 'WAC11-4F2A-8831' : 'WAC22-91BC-2047';
      stage = 3;
    });
  }
  void chooseNetwork(String selected) {
    setState(() { network = selected; stage = 5; });
  }

  Future<void> openBlePilot() async {
    final id = await Navigator.of(context).push(MaterialPageRoute<String>(
      builder: (_) => const BleProvisioningScreen(),
    ));
    if (!mounted || id == null) return;
    final dashboardReady = await widget.store.finishConsumerSetup(id);
    if (!mounted) return;
    if (dashboardReady) {
      Navigator.of(context).pop(true);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Aktiviert, aber Dashboard noch nicht erreichbar. App erneut öffnen.')));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: BlitzStyle.background(context),
    appBar: AppBar(
      toolbarHeight: 53,
      backgroundColor: BlitzStyle.background(context),
      leading: IconButton(onPressed: previous,
        icon: const Icon(Icons.arrow_back, size: 20)),
      title: const BlitzLogo(width: 69),
      actions: [
        Container(height: 27, decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: BlitzStyle.line(context)),
          color: BlitzStyle.panel(context)),
          child: Row(children: [
            _languageButton('DE', false), _languageButton('EN', true),
          ]),
        ),
        IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
      ],
    ),
    body: SafeArea(child: Column(children: [
      Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(12, 9, 12, 12),
        children: [
          Row(children: [
            const Expanded(child: Text('Wallbox einrichten',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800))),
            const DemoPill(tiny: true),
          ]),
          const SizedBox(height: 13),
          Row(children: [
            Expanded(child: Text('SCHRITT ' + (stage + 1).toString() + ' VON 11',
              style: TextStyle(color: BlitzStyle.muted(context),
                fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 1))),
            Text(((stage + 1) * 100 ~/ 11).toString() + '%',
              style: TextStyle(color: BlitzStyle.muted(context), fontSize: 9)),
          ]),
          const SizedBox(height: 9),
          Row(children: [
            for (var i = 0; i < 11; i++)
              Expanded(child: Container(
                height: 4, margin: const EdgeInsets.only(right: 4),
                decoration: BoxDecoration(
                  color: i <= stage ? BlitzStyle.mint : BlitzStyle.line(context),
                  borderRadius: BorderRadius.circular(5)),
              )),
          ]),
          const SizedBox(height: 22),
          _body(),
        ]),
      ),
      if (stage >= 3) Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
        child: SizedBox(width: double.infinity, child: BButton(
          label: stage == 10 ? 'Zur Übersicht' : _nextLabel(),
          onPressed: () {
            if (stage == 10) {
              // Only add an explicit DEMO record, no backend registration.
              widget.store.addCharger();
              Navigator.pop(context);
            } else {
              if (stage == 5 && network == 'WLAN' &&
                  (ssid.text.trim().isEmpty || wifiPass.text.isEmpty)) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  content: Text('WLAN-Name und Passwort sind erforderlich.')));
              } else if (stage == 5 && simulateNetworkFailure) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  content: Text('DEMO: Netzwerkverbindung fehlgeschlagen. '
                    'Passwort und Router prüfen oder erneut versuchen.')));
              } else if (stage == 5 && staticIp &&
                  [ip, gateway, subnet, dns].any((field) => field.text.trim().isEmpty)) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  content: Text('Bitte IP-Adresse, Gateway, Subnetz und DNS ausfüllen.')));
              } else {
                next();
              }
            }
          },
        )),
      ),
    ])),
  );

  Widget _languageButton(String label, bool isEnglish) => GestureDetector(
    onTap: () => setState(() => en = isEnglish),
    child: Container(
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(17),
        color: en == isEnglish ? BlitzStyle.mint.withAlpha(40) : Colors.transparent),
      child: Text(label, style: TextStyle(
        color: en == isEnglish ? BlitzStyle.mint : BlitzStyle.muted(context),
        fontSize: 9, fontWeight: FontWeight.w800)),
    ),
  );

  String _nextLabel() {
    if (stage == 5) return 'Netzwerk übernehmen';
    if (stage == 9) return 'Verbindung bestätigen (Demo)';
    return 'Weiter';
  }

  Widget _body() {
    switch(stage) {
      case 0:
        return Column(children: [
          const SizedBox(height: 29),
          _icon(Icons.bolt),
          const SizedBox(height: 25),
          const Text('Wallbox hinzufügen', style: TextStyle(
            fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 15),
          Text('Starte die Einrichtung deiner BLITZ Wallbox.\n'
            'Stelle sicher, dass die Wallbox mit Strom versorgt ist.',
            textAlign: TextAlign.center,
            style: TextStyle(height: 1.6, fontSize: 11,
              color: BlitzStyle.muted(context))),
          const SizedBox(height: 23),
          if (BlitzBuildConfig.blePilot) ...[
            SizedBox(width: double.infinity, child: BButton(
              label: 'Echte Wallbox einrichten (BLE-Pilot)', icon: Icons.bluetooth_connected,
              onPressed: openBlePilot)),
            const SizedBox(height: 10),
          ],
          SizedBox(width: double.infinity, child: BButton(
            label: 'QR-Code scannen', icon: Icons.qr_code_scanner,
            onPressed: () { setState(() { usingQr = true; stage = 1; }); })),
          const SizedBox(height: 10),
          SizedBox(width: double.infinity, child: BButton(
            label: 'Wallbox in der Nähe finden', icon: Icons.bluetooth_searching,
            filled: false, onPressed: () { setState(() { usingQr = false; stage = 1; }); })),
          const SizedBox(height: 17),
          const BNotice('Simulation: Es wird keine echte Bluetooth-Verbindung aufgebaut '
            'und kein WLAN-Passwort übertragen.', warning: true, icon: Icons.warning_amber),
        ]);
      case 1:
        return Column(children: [
          BHeading(usingQr ? 'QR-Code scannen' : 'Wallbox suchen',
            subtitle: usingQr
              ? 'Schritt 2 – echte Kameravorschau (Demo)'
              : 'Schritt 2 – Bluetooth-Geräte in der Nähe (Demo)'),
          const SizedBox(height: 16),
          if (usingQr) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: SizedBox(height: 285, child: Stack(
                fit: StackFit.expand,
                children: [
                  // Native camera preview, but no QR payload is consumed,
                  // stored, transmitted or used to pair a real wallbox.
                  MobileScanner(
                    onDetect: (_) {},
                    errorBuilder: (context, error) => Container(
                      color: const Color(0xFF101C1E),
                      alignment: Alignment.center,
                      padding: const EdgeInsets.all(20),
                      child: const Text(
                        'Kamera nicht verfügbar. Bitte den Kamerazugriff '
                        'in den iPhone-Einstellungen für BLITZ erlauben.',
                        textAlign: TextAlign.center)),
                  ),
                  IgnorePointer(child: Center(child: Container(
                    width: 180, height: 180,
                    decoration: BoxDecoration(
                      border: Border.all(color: BlitzStyle.mint, width: 2.5),
                      borderRadius: BorderRadius.circular(18)),
                    child: const Center(child: Icon(Icons.qr_code_2,
                      size: 48, color: Colors.white70)),
                  ))),
                ],
              )),
            ),
            const SizedBox(height: 13),
            const BNotice('Die Kamera zeigt bereits ein echtes Bild. '
              'Der QR-Inhalt wird in dieser Demoversion nicht ausgewertet.'),
          ] else ...[
            const SizedBox(height: 30),
            _icon(Icons.bluetooth_searching),
            const SizedBox(height: 14),
            const Text('Bluetooth-Suche (Demo)',
              style: TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 13),
            const BNotice('Bluetooth-Geräte werden nur simuliert. '
              'Eine echte BLE-Kopplung folgt nach Integration des Geräteprotokolls.',
              warning: true),
          ],
          const SizedBox(height: 17),
          SizedBox(width: double.infinity, child: BButton(
            label: usingQr
                ? 'Ohne QR-Code fortfahren (Demo)'
                : 'Gefundene Demo-Geräte anzeigen',
            icon: Icons.arrow_forward, onPressed: next)),
        ]);
      case 2:
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const BHeading('Gefundene Wallboxen', subtitle: 'Wallbox auswählen'),
          const SizedBox(height: 17),
          _device('BLITZ 11', 'WAC11-4F2A-8831 · 16 A', '-47 dBm'),
          const SizedBox(height: 11),
          _device('BLITZ 22', 'WAC22-91BC-2047 · 32 A', '-68 dBm'),
          const SizedBox(height: 15),
          Center(child: TextButton.icon(onPressed: () => setState(() {}),
            icon: const Icon(Icons.refresh, size: 15),
            label: const Text('Erneut suchen (Demo)'))),
        ]);
      case 3:
        return Column(children: [
          const SizedBox(height: 52),
          _icon(Icons.check_circle_outline),
          const SizedBox(height: 18),
          const Text('Verbunden (simuliert)', style: TextStyle(
            fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 8),
          Text(serial, style: TextStyle(color: BlitzStyle.muted(context), fontSize: 11)),
          const SizedBox(height: 19),
          const BNotice('Demo-Modus: Bluetooth-Verbindung und Einrichtung '
            'werden simuliert.', warning: true),
        ]);
      case 4:
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const BHeading('Netzwerk verbinden',
            subtitle: 'Wähle, wie die Wallbox mit dem Internet verbunden wird.'),
          const SizedBox(height: 18),
          BCard(onTap: () => chooseNetwork('WLAN'),
            child: _choice(Icons.wifi, 'WLAN', 'Heimnetzwerk per WLAN – Passwort erforderlich.')),
          const SizedBox(height: 10),
          BCard(onTap: () => chooseNetwork('Ethernet (LAN)'),
            child: _choice(Icons.cable, 'Ethernet (LAN)',
              'Kabelgebunden über den Router – stabil und ohne Passwort.')),
        ]);
      case 5:
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          BHeading(network == 'WLAN' ? 'WLAN verbinden' : 'Ethernet verbinden',
            subtitle: network == 'WLAN'
              ? 'Verbinde die Wallbox mit deinem WLAN.'
              : 'Verbinde die Wallbox per Netzwerkkabel mit deinem Router.'),
          const SizedBox(height: 16),
          if (network != 'WLAN')
            const BNotice('Netzwerkkabel erkannt (simuliert)',
              icon: Icons.check_circle_outline)
          else
            const BNotice('WLAN-Zugangsdaten werden lokal vorbereitet (Demo).',
              icon: Icons.wifi),
          if (network == 'WLAN') ...[
            const SizedBox(height: 14),
            TextField(controller: ssid,
              decoration: const InputDecoration(labelText: 'WLAN-Name (SSID)')),
            const SizedBox(height: 11),
            TextField(controller: wifiPass, obscureText: true,
              decoration: const InputDecoration(labelText: 'WLAN-Passwort')),
            const SizedBox(height: 9),
            const BNotice('Das WLAN-Passwort wird in der Vorschau '
              'weder an einen Server noch an eine echte Wallbox gesendet.'),
          ],
          const SizedBox(height: 13),
          BCard(child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Verbindungsfehler simulieren',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
            subtitle: const Text(
              'Demo-Test für falsches WLAN-Passwort oder fehlendes Netzwerk',
              style: TextStyle(fontSize: 9)),
            value: simulateNetworkFailure,
            onChanged: (value) =>
              setState(() => simulateNetworkFailure = value),
          )),
          const SizedBox(height: 14),
          const Eyebrow('IP-VERGABE'),
          const SizedBox(height: 9),
          BSegment(labels: const ['Automatisch', 'Statisch'],
            selected: staticIp ? 1 : 0,
            onSelected: (v) => setState(() => staticIp = v == 1)),
          if (staticIp) ...[
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: TextField(controller: ip,
                decoration: const InputDecoration(labelText: 'IP-Adresse'))),
              const SizedBox(width: 9),
              Expanded(child: TextField(controller: gateway,
                decoration: const InputDecoration(labelText: 'Gateway'))),
            ]),
            const SizedBox(height: 11),
            Row(children: [
              Expanded(child: TextField(controller: subnet,
                decoration: const InputDecoration(labelText: 'Subnetzmaske'))),
              const SizedBox(width: 9),
              Expanded(child: TextField(controller: dns,
                decoration: const InputDecoration(labelText: 'DNS 1'))),
            ]),
          ] else ...[
            const SizedBox(height: 13),
            const BNotice('Die Wallbox erhält Adresse, Gateway und DNS '
              'automatisch von deinem Router (DHCP).'),
          ],
        ]);
      case 6:
        return _review('Netzwerkkonfiguration prüfen',
          [network, staticIp ? 'Statische IP: ' + ip.text : 'IP-Vergabe: DHCP',
          'WLAN-Zugangsdaten werden nur lokal übertragen.']);
      case 7:
        return _review('BLITZ-Backend vorbereiten',
          ['Für dieses Gerät werden später individuelle OCPP-Zugangsdaten erstellt.',
          'Die Eigentumsprüfung erfolgt sicher über das Backend.',
          'Kein gemeinsames Gerätepasswort.']);
      case 8:
        return _review('OCPP-Konfiguration übertragen',
          ['OCPP 1.6 JSON / WSS',
          'Eigene Charge Point ID und individuelles Gerätepasswort',
          'Bluetooth-Schreibvorgang steht noch aus (Demo).']);
      case 9:
        return _review('Verbindung prüfen',
          ['Das Backend muss BootNotification akzeptieren.',
          'Wallbox-Status wird erst nach bestätigtem OCPP-Handshake angezeigt.',
          'In dieser Vorschau werden alle Schritte simuliert.']);
      default:
        return Column(children: [
          const SizedBox(height: 51),
          _icon(Icons.check),
          const SizedBox(height: 22),
          const Text('Einrichtung abgeschlossen', style: TextStyle(
            fontWeight: FontWeight.w800, fontSize: 17)),
          const SizedBox(height: 10),
          Text('Deine Wallbox ist mit deinem BLITZ Konto\n'
            'verbunden. Ab jetzt steuerst du Laden, Verlauf und\n'
            'Zeitpläne über die Cloud.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, height: 1.65,
              color: BlitzStyle.muted(context))),
          const SizedBox(height: 18),
          Container(padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: BlitzStyle.panel2(context),
              borderRadius: BorderRadius.circular(12)),
            child: Text(selectedDevice, style: const TextStyle(fontSize: 11))),
          const SizedBox(height: 17),
          const BNotice('Demo-Modus: Es wurde keine echte Hardware '
            'verbunden und keine OCPP-Registrierung durchgeführt.',
            warning: true),
        ]);
    }
  }

  Widget _device(String name, String desc, String strength) => BCard(
    onTap: () => chooseDevice(name),
    child: Row(children: [
      Container(width: 38, height: 38,
        decoration: BoxDecoration(color: BlitzStyle.mint.withAlpha(21),
          borderRadius: BorderRadius.circular(10)),
        child: const Icon(Icons.bluetooth, color: BlitzStyle.mint)),
      const SizedBox(width: 12),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(name, style: const TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text(desc, style: TextStyle(fontSize: 10, color: BlitzStyle.muted(context))),
      ])),
      Text(strength, style: TextStyle(fontSize: 10, color: BlitzStyle.muted(context))),
    ]),
  );

  Widget _review(String title, List<String> details) => Column(
    crossAxisAlignment: CrossAxisAlignment.start, children: [
      BHeading(title, subtitle: 'Einrichtung – nur Demo'),
      const SizedBox(height: 18),
      BCard(child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final detail in details) ...[
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Icons.check_circle_outline, color: BlitzStyle.mint, size: 18),
              const SizedBox(width: 9),
              Expanded(child: Text(detail, style: TextStyle(
                color: BlitzStyle.muted(context), height: 1.5, fontSize: 11))),
            ]),
            const SizedBox(height: 15),
          ],
        ],
      )),
      const SizedBox(height: 15),
      const BNotice('Noch keine echte BLE-/OCPP-Kommunikation.',
        warning: true),
    ],
  );

  Widget _choice(IconData icon, String title, String desc) => Row(children: [
    Container(width: 41, height: 41, decoration: BoxDecoration(
      color: BlitzStyle.mint.withAlpha(23),
      borderRadius: BorderRadius.circular(10)),
      child: Icon(icon, color: BlitzStyle.mint)),
    const SizedBox(width: 11),
    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
      const SizedBox(height: 5),
      Text(desc, style: TextStyle(fontSize: 10, color: BlitzStyle.muted(context))),
    ])),
    const Icon(Icons.chevron_right, size: 17),
  ]);

  Widget _icon(IconData icon) => Container(
    width: 67, height: 67,
    decoration: BoxDecoration(
      color: BlitzStyle.mint.withAlpha(25),
      border: Border.all(color: BlitzStyle.mint.withAlpha(51)),
      borderRadius: BorderRadius.circular(22)),
    child: Icon(icon, size: 35, color: BlitzStyle.mint),
  );
}
