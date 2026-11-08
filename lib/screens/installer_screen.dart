import 'package:flutter/material.dart';
import '../models/demo_store.dart';
import '../ui/brand.dart';

class InstallerScreen extends StatefulWidget {
  const InstallerScreen({super.key, required this.store});
  final BlitzDemoStore store;
  @override
  State<InstallerScreen> createState() => _InstallerScreenState();
}

class _InstallerScreenState extends State<InstallerScreen> {
  int tab = 0;
  int network = 1;
  int staticIp = 0;
  final ip = TextEditingController(text: '192.168.178.42');
  final gateway = TextEditingController(text: '192.168.178.1');
  final mask = TextEditingController(text: '255.255.255.0');
  final dns1 = TextEditingController(text: '192.168.178.1');
  final dns2 = TextEditingController(text: '1.1.1.1');
  bool modbusTcp = false, modbusRtu = false, digitalInput = false;
  bool simulateOffline = false;

  @override
  void dispose() {
    for (final t in [ip, gateway, mask, dns1, dns2]) { t.dispose(); }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: BlitzStyle.background(context),
    appBar: AppBar(
      leading: IconButton(icon: const Icon(Icons.arrow_back),
        onPressed: () => Navigator.pop(context)),
      title: const BlitzLogo(width: 78),
      actions: const [DemoPill(), SizedBox(width: 13)],
    ),
    body: SafeArea(child: ListView(
      padding: const EdgeInsets.fromLTRB(7, 10, 7, 36),
      children: [
        Row(children: [
          const Icon(Icons.arrow_back, size: 14),
          const SizedBox(width: 9),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Installer / Fachbetrieb',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(widget.store.active.model,
                style: TextStyle(fontSize: 10, color: BlitzStyle.muted(context))),
            ])),
          const DemoPill(tiny: true),
          const SizedBox(width: 8),
          const Icon(Icons.lock_open, size: 18),
        ]),
        const SizedBox(height: 15),
        Container(padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: BlitzStyle.mint.withAlpha(18),
            border: Border.all(color: BlitzStyle.mint.withAlpha(76)),
            borderRadius: BorderRadius.circular(11)),
          child: const Row(children: [
            Expanded(child: Text('Installer-Zugang geöffnet',
              style: TextStyle(color: BlitzStyle.mint,
                fontSize: 10, fontWeight: FontWeight.w800))),
            Text('Betriebsbereit · Demo',
              style: TextStyle(color: BlitzStyle.mint, fontSize: 9)),
          ]),
        ),
        const SizedBox(height: 14),
        SingleChildScrollView(scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (var i = 0; i < const [
              'Netzwerk', 'OCPP', 'Modbus', 'Eingänge',
              'PLC / ISO 15118', 'Diagnose'].length; i++)
              GestureDetector(
                onTap: () => setState(() => tab = i),
                child: Container(
                  margin: const EdgeInsets.only(right: 3),
                  padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 13),
                  decoration: BoxDecoration(
                    color: tab == i ? BlitzStyle.panel2(context) : BlitzStyle.panel(context),
                    borderRadius: BorderRadius.circular(17)),
                  child: Text(const [
                    'Netzwerk', 'OCPP', 'Modbus', 'Eingänge',
                    'PLC / ISO 15118', 'Diagnose'][i],
                    style: TextStyle(fontSize: 10,
                      fontWeight: tab == i ? FontWeight.w800 : FontWeight.w500,
                      color: tab == i ? BlitzStyle.foreground(context) :
                        BlitzStyle.muted(context))),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 14),
        _tabContent(),
      ],
    )),
  );

  Widget _tabContent() {
    switch(tab) {
      case 0: return _network();
      case 1: return _ocpp();
      case 2: return _modbus();
      case 3: return _digital();
      case 4: return _plc();
      default: return _diagnostics();
    }
  }
  Widget _network() => Column(
    crossAxisAlignment: CrossAxisAlignment.start, children: [
      BCard(child: Column(children: [
        _detail('STATUS', simulateOffline ? 'offline' : 'connected'),
        const SizedBox(height: 15),
        _detail('VERBINDUNGSART', network == 0 ? 'wifi' : 'ethernet'),
      ])),
      const SizedBox(height: 18),
      const Eyebrow('VERBINDUNGSART'),
      const SizedBox(height: 9),
      BSegment(labels: const ['WLAN', 'Ethernet (LAN)'],
        selected: network, onSelected: (v) => setState(() => network = v)),
      const SizedBox(height: 16),
      const Eyebrow('IP-VERGABE'),
      const SizedBox(height: 9),
      BSegment(labels: const ['DHCP', 'Statisch'], selected: staticIp,
        onSelected: (v) => setState(() => staticIp = v)),
      const SizedBox(height: 13),
      if (staticIp == 1) ...[
        Row(children: [
          Expanded(child: _textInput('IP-ADRESSE', ip)),
          const SizedBox(width: 10),
          Expanded(child: _textInput('GATEWAY', gateway)),
        ]),
        const SizedBox(height: 11),
        Row(children: [
          Expanded(child: _textInput('SUBNETZMASKE', mask)),
          const SizedBox(width: 10),
          Expanded(child: _textInput('DNS 1', dns1)),
        ]),
        const SizedBox(height: 11),
        SizedBox(width: 200, child: _textInput('DNS 2', dns2)),
      ] else const BNotice('Die Wallbox erhält ihre Netzwerkeinstellungen '
        'automatisch vom Router (DHCP).'),
      const SizedBox(height: 13),
      const BNotice('WLAN-Zugangsdaten werden ausschließlich beim Einrichten '
        'übertragen und niemals gespeichert oder angezeigt.'),
      const SizedBox(height: 13),
      SizedBox(width: double.infinity, child: BButton(
        label: 'Übernehmen (Demo)',
        onPressed: () => demoToast(context, 'Netzwerkeinstellungen übernommen'))),
      const SizedBox(height: 13),
      Text('Demo-Modus: Es findet keine Kommunikation mit echter Hardware statt. '
        'Werte werden nur simuliert.',
        style: TextStyle(fontSize: 10, height: 1.4, color: BlitzStyle.muted(context))),
      const SizedBox(height: 12),
      Text('Rollenmodell: Nutzer, Wallbox-Administrator und Installer. '
        'Produktiv erhält der Installer eine zeitlich begrenzte, '
        'gerätebezogene Freigabe – jede Änderung wird serverseitig geprüft.',
        style: TextStyle(fontSize: 10, height: 1.5, color: BlitzStyle.muted(context))),
    ],
  );

  Widget _ocpp() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    const Eyebrow('OCPP-VERBINDUNG'),
    const SizedBox(height: 9),
    BCard(child: Column(children: [
      _detail('PROTOKOLL', 'OCPP 1.6 JSON'),
      const SizedBox(height: 13),
      _detail('WEBSOCKET', 'WSS / TLS'),
      const SizedBox(height: 13),
      _detail('STATION ID', 'DEMO-' + widget.store.active.serial),
      const SizedBox(height: 13),
      _detail('SERVER', 'blitz.example.invalid (Demo)'),
      const SizedBox(height: 13),
      _detail('STATUS', simulateOffline ? 'offline' : 'connected (simuliert)'),
    ])),
    const SizedBox(height: 13),
    const BNotice('Echte OCPP-Adressen und geräteindividuelle Passwörter '
      'werden später über das sichere Onboarding übertragen. '
      'Keine Backend-Administrator-Zugangsdaten in der App.'),
    const SizedBox(height: 14),
    SizedBox(width: double.infinity, child: BButton(
      label: 'Verbindung testen (Demo)', icon: Icons.sync,
      onPressed: () => demoToast(context, 'OCPP-Verbindungstest'))),
  ]);

  Widget _modbus() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    const Eyebrow('MODBUS-KONFIGURATION'),
    const SizedBox(height: 10),
    BCard(child: Column(children: [
      SwitchListTile(contentPadding: EdgeInsets.zero,
        title: const Text('Modbus TCP'),
        subtitle: const Text('Kommunikation über Ethernet (Demo)'),
        value: modbusTcp, activeThumbColor: BlitzStyle.mint,
        onChanged: (v) => setState(() => modbusTcp = v)),
      Divider(color: BlitzStyle.line(context)),
      SwitchListTile(contentPadding: EdgeInsets.zero,
        title: const Text('Modbus RTU'),
        subtitle: const Text('RS485-Bus (Demo)'),
        value: modbusRtu, activeThumbColor: BlitzStyle.mint,
        onChanged: (v) => setState(() => modbusRtu = v)),
    ])),
    const SizedBox(height: 12),
    const BNotice('Modbus-Register, Anschlussparameter und die Priorisierung '
      'gegenüber OCPP müssen anhand der Flosa-Hardware validiert werden.'),
  ]);

  Widget _digital() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    const Eyebrow('DIGITALE EINGÄNGE / §14a ENWG'),
    const SizedBox(height: 10),
    BCard(child: SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: const Text('Potentialfreien Eingang aktivieren'),
      subtitle: const Text('Abhängig von der Hardware-Version (Demo)'),
      value: digitalInput,
      activeThumbColor: BlitzStyle.mint,
      onChanged: (v) => setState(() => digitalInput = v))),
    const SizedBox(height: 13),
    const BNotice('Keine tatsächliche Freigabe oder Abschaltung möglich. '
      'Die reale Funktion wird erst nach Hardwareprüfung unterstützt.'),
  ]);

  Widget _plc() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    const Eyebrow('PLC / ISO 15118'),
    const SizedBox(height: 10),
    const BCard(child: Column(children: [
      Text('Plug & Charge und bidirektionales Laden', style: TextStyle(
        fontSize: 12, fontWeight: FontWeight.w800)),
      SizedBox(height: 12),
      Text('Für zukünftige BLITZ-Hardware vorgesehen. '
        'Der aktuelle Funktionsumfang ist nicht verifiziert.',
        style: TextStyle(fontSize: 11, height: 1.5)),
    ])),
    const SizedBox(height: 12),
    const BNotice('PLC / ISO 15118-20 nicht simuliert als verfügbar anzeigen.'),
  ]);

  Widget _diagnostics() => Column(
    crossAxisAlignment: CrossAxisAlignment.start, children: [
      BCard(child: Column(children: [
        _detail('MODELL', widget.store.active.model),
        const SizedBox(height: 15),
        _detail('SERIENNUMMER', widget.store.active.serial),
        const SizedBox(height: 15),
        _detail('FIRMWARE', widget.store.active.firmware),
        const SizedBox(height: 15),
        _detail('ZULETZT GESEHEN', 'So., 08. Nov. · 19:12'),
        const SizedBox(height: 15),
        _detail('LAUFZEIT', '0 h'),
        const SizedBox(height: 15),
        _detail('HEARTBEAT', simulateOffline ? '–' : 'ok'),
        const SizedBox(height: 15),
        _detail('EINRICHTUNGSSTATUS', 'Betriebsbereit (Demo)'),
        const SizedBox(height: 15),
        _detail('KONFIGURATIONSSTAND', '1'),
      ])),
      const SizedBox(height: 13),
      SizedBox(width: double.infinity, child: BButton(
        label: 'Verbindungsdiagnose starten',
        icon: Icons.monitor_heart_outlined, filled: false,
        onPressed: () => demoToast(context, 'Verbindungsdiagnose'))),
      const SizedBox(height: 15),
      BCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Eyebrow('DEMO: VERBINDUNG'),
        const SizedBox(height: 7),
        Text('Simuliert eine Wallbox, die offline geht und wieder online kommt.',
          style: TextStyle(fontSize: 10, color: BlitzStyle.muted(context))),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: BButton(label: 'Offline setzen',
            icon: Icons.power_settings_new, filled: false, compact: true,
            onPressed: () => setState(() => simulateOffline = true))),
          const SizedBox(width: 7),
          Expanded(child: BButton(label: 'Wieder online',
            icon: Icons.power_settings_new, compact: true,
            onPressed: () => setState(() => simulateOffline = false))),
        ]),
      ])),
      const SizedBox(height: 19),
      const Eyebrow('GERÄTEFUNKTIONEN'),
      const SizedBox(height: 10),
      for (final function in const [
        'WLAN', 'Ethernet', 'OCPP Smart Charging', 'Modbus TCP',
        'Modbus RTU', 'Digitale Eingänge', 'PLC', 'ISO 15118',
      ]) ...[
        BCard(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Row(children: [
            Expanded(child: Text(function, style: const TextStyle(
              fontSize: 10.5, fontWeight: FontWeight.w700))),
            BDot(color: const ['WLAN', 'Ethernet', 'OCPP Smart Charging'].contains(function)
              ? BlitzStyle.mint : BlitzStyle.amber, size: 6),
            const SizedBox(width: 5),
            Text(const ['WLAN', 'Ethernet', 'OCPP Smart Charging'].contains(function)
              ? 'Bestätigt (Demo)' : 'Unverifiziert',
              style: TextStyle(
                fontSize: 9, color: const ['WLAN', 'Ethernet', 'OCPP Smart Charging']
                  .contains(function) ? BlitzStyle.mint : BlitzStyle.amber)),
          ])),
        const SizedBox(height: 4),
      ],
      const SizedBox(height: 12),
      const BNotice('Gerätestatus und Funktionen auf dieser Seite sind Demo-Daten.'),
    ],
  );

  Widget _detail(String label, String value) => Row(children: [
    Expanded(child: Eyebrow(label)),
    const SizedBox(width: 10),
    Flexible(child: Text(value,
      textAlign: TextAlign.right,
      style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800))),
  ]);

  Widget _textInput(String label, TextEditingController controller) => Column(
    crossAxisAlignment: CrossAxisAlignment.start, children: [
      Eyebrow(label),
      const SizedBox(height: 7),
      SizedBox(height: 38, child: TextField(
        controller: controller,
        style: const TextStyle(fontSize: 11),
        decoration: const InputDecoration(
          contentPadding: EdgeInsets.symmetric(horizontal: 11),
          border: OutlineInputBorder()),
      )),
    ],
  );
}
