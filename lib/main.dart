import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

void main() => runApp(const BlitzApp());

class BlitzTheme {
  static const Color bg = Color(0xFF061411);
  static const Color panel = Color(0xFF10231F);
  static const Color border = Color(0xFF28413B);
  static const Color mint = Color(0xFF11D9B6);
  static const Color muted = Color(0xFF94AAA5);
  static const Color amber = Color(0xFFD8A34B);
}

class BlitzApp extends StatelessWidget {
  const BlitzApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'BLITZ',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: BlitzTheme.bg,
        colorScheme: ColorScheme.fromSeed(
          seedColor: BlitzTheme.mint, brightness: Brightness.dark,
          surface: BlitzTheme.bg,
        ),
        appBarTheme: const AppBarTheme(backgroundColor: BlitzTheme.bg),
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: BlitzTheme.panel,
          indicatorColor: BlitzTheme.mint.withAlpha(40),
          labelTextStyle: WidgetStateProperty.all(
            const TextStyle(fontSize: 10, color: Colors.white),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true, fillColor: BlitzTheme.panel,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      home: const MainShell(),
    );
  }
}

class BlitzLogo extends StatelessWidget {
  const BlitzLogo({super.key});
  @override
  Widget build(BuildContext context) => const Text('BLITZ',
    style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800,
      fontStyle: FontStyle.italic, letterSpacing: -2));
}

class DemoBadge extends StatelessWidget {
  const DemoBadge({super.key});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: BlitzTheme.amber.withAlpha(25),
      border: Border.all(color: BlitzTheme.amber.withAlpha(65)),
      borderRadius: BorderRadius.circular(16),
    ),
    child: const Text('● DEMO-MODUS',
      style: TextStyle(color: BlitzTheme.amber, fontSize: 10, fontWeight: FontWeight.w700)),
  );
}

class Panel extends StatelessWidget {
  final Widget child;
  const Panel({super.key, required this.child});
  @override
  Widget build(BuildContext context) => Material(
    color: BlitzTheme.panel,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: const BorderSide(color: BlitzTheme.border),
    ),
    child: Padding(
      padding: const EdgeInsets.all(17),
      child: child,
    ),
  );
}

class SectionTitle extends StatelessWidget {
  final String title;
  final String subtitle;
  const SectionTitle(this.title, {super.key, this.subtitle = ''});
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
      if (subtitle.isNotEmpty) Text(subtitle,
        style: const TextStyle(color: BlitzTheme.muted, fontSize: 12)),
    ],
  );
}

class Metric extends StatelessWidget {
  final String caption;
  final String value;
  const Metric(this.caption, this.value, {super.key});
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(caption.toUpperCase(), style: const TextStyle(
        color: BlitzTheme.muted, fontSize: 10, letterSpacing: .5)),
      const SizedBox(height: 7),
      Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
    ],
  );
}

void demoMessage(BuildContext context, String action) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text('$action – Demo ohne echte Wallbox-Steuerung.')));
}

class MainShell extends StatefulWidget {
  const MainShell({super.key});
  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int selected = 0;
  bool demoCharging = false;
  double currentAmps = 16;
  final List<String> demoSchedules = [];

  void openOnboarding() {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => const OnboardingWizard()));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      toolbarHeight: 66,
      title: const BlitzLogo(),
      actions: const [DemoBadge(), SizedBox(width: 18)],
    ),
    body: IndexedStack(index: selected, children: [
      dashboard(), history(), schedules(), chargers(), settings(),
    ]),
    bottomNavigationBar: NavigationBar(
      selectedIndex: selected,
      onDestinationSelected: (index) => setState(() => selected = index),
      destinations: const [
        NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Start'),
        NavigationDestination(icon: Icon(Icons.bar_chart_outlined), label: 'Verlauf'),
        NavigationDestination(icon: Icon(Icons.calendar_month_outlined), label: 'Zeitplan'),
        NavigationDestination(icon: Icon(Icons.ev_station_outlined), label: 'Wallboxen'),
        NavigationDestination(icon: Icon(Icons.settings_outlined), label: 'Einstellungen'),
      ],
    ),
  );

  Widget dashboard() => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Row(children: [
          Expanded(child: Text('BLITZ Zuhause',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
          Text('● ONLINE', style: TextStyle(color: BlitzTheme.mint, fontSize: 11)),
        ]),
        const SizedBox(height: 22),
        Text(demoCharging ? '3,3 kW' : '0,0 kW',
          style: const TextStyle(fontSize: 47, fontWeight: FontWeight.w700)),
        const Text('LADELEISTUNG',
          style: TextStyle(color: BlitzTheme.muted, fontSize: 10)),
        const SizedBox(height: 18),
        const Row(mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [Metric('Geladen', '2,3 kWh'),
            Metric('Dauer', '00:19:00'), Metric('Ladestrom', '16 A')]),
        const SizedBox(height: 18),
        const Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text('● NETZWERK', style: TextStyle(color: BlitzTheme.mint, fontSize: 10)),
          Text('● OCPP', style: TextStyle(color: BlitzTheme.mint, fontSize: 10)),
          Text('● LADEN', style: TextStyle(color: BlitzTheme.mint, fontSize: 10)),
        ]),
        const SizedBox(height: 22),
        SizedBox(width: double.infinity, child: FilledButton.icon(
          onPressed: () => setState(() => demoCharging = !demoCharging),
          icon: Icon(demoCharging ? Icons.stop : Icons.play_arrow),
          label: Text(demoCharging ? 'Laden stoppen (Demo)' : 'Laden starten (Demo)'),
        )),
      ])),
      const SizedBox(height: 14),
      Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          const Text('Ladestrom'),
          Text('${currentAmps.round()} A',
            style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
        ]),
        Slider(value: currentAmps, min: 6, max: 16, divisions: 10,
          onChanged: (value) => setState(() => currentAmps = value)),
        const Text('Nur Simulation – keine echte Strombegrenzung.',
          style: TextStyle(color: BlitzTheme.amber, fontSize: 11)),
      ])),
      const SizedBox(height: 14),
      const Panel(child: ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(Icons.calendar_month, color: BlitzTheme.mint),
        title: Text('Nächster Ladevorgang'),
        subtitle: Text('Noch kein Zeitplan hinterlegt'),
      )),
    ],
  );

  Widget history() => ListView(padding: const EdgeInsets.all(16), children: [
    const SectionTitle('Verlauf', subtitle: 'Ladevorgänge und Energie'),
    const SizedBox(height: 16),
    const Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Metric('Energie', '561,0 kWh'), Metric('Kosten', '179,53 €'),
        ]),
        SizedBox(height: 20),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Metric('Ladevorgänge', '32'), Metric('Ø pro Vorgang', '17,5 kWh'),
        ]),
      ])),
    const SizedBox(height: 14),
    Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Energie pro Tag',
        style: TextStyle(fontWeight: FontWeight.bold)),
      const SizedBox(height: 14),
      SizedBox(height: 120, child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [26,35,52,43,77,41,58,29,45,60,38,22,29,41]
          .map((n) => Expanded(child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 3),
            height: n.toDouble(),
            decoration: BoxDecoration(color: BlitzTheme.mint.withAlpha(170),
              borderRadius: BorderRadius.circular(4)),
          ))).toList(),
      )),
    ])),
    const SizedBox(height: 18),
    Row(children: [
      const Expanded(child: Text('Alle Ladevorgänge',
        style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold))),
      TextButton.icon(
        onPressed: () async {
          const csv = 'Datum,Nutzer,RFID,kWh\n'
            '07.11.2026,Anna,****8C22,2.3\n'
            '07.11.2026,Ben,****7129,0.8\n';
          await Clipboard.setData(const ClipboardData(text: csv));
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('Demo-CSV in die Zwischenablage kopiert.')));
          }
        },
        icon: const Icon(Icons.copy), label: const Text('Demo-CSV'),
      ),
    ]),
    for (final session in const [
      ('07. Nov. · 18:03', 'Anna', '2,3 kWh'),
      ('07. Nov. · 14:42', 'Ben', '0,8 kWh'),
      ('06. Nov. · 20:21', 'Anna', '7,8 kWh'),
    ]) ...[
      Panel(child: ListTile(contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.bolt, color: BlitzTheme.mint),
        title: Text(session.$1),
        subtitle: Text('${session.$2} · RFID zugeordnet'),
        trailing: Text(session.$3),
      )),
      const SizedBox(height: 8),
    ],
  ]);

  Widget schedules() => ListView(padding: const EdgeInsets.all(16), children: [
    Row(children: [
      const Expanded(child: SectionTitle('Zeitplan',
        subtitle: 'Ladezeiten automatisieren')),
      IconButton.filled(
        tooltip: 'Zeitplan anlegen',
        onPressed: () => setState(() =>
          demoSchedules.add('22:00 – 06:00 (Demo)')),
        icon: const Icon(Icons.add)),
    ]),
    const SizedBox(height: 15),
    const Panel(child: ListTile(contentPadding: EdgeInsets.zero,
      title: Text('NÄCHSTER LADEVORGANG'),
      subtitle: Text('Kein echter Ladevorgang geplant'),
      leading: Icon(Icons.calendar_today, color: BlitzTheme.mint),
    )),
    const SizedBox(height: 14),
    const Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Wofür Zeitpläne gedacht sind',
        style: TextStyle(fontWeight: FontWeight.bold)),
      SizedBox(height: 10),
      Text('• Nachts mit günstigem Strom laden.\n'
        '• Laden in günstigen Zeitfenstern.\n'
        '• Steuerung später über das BLITZ-Backend.',
        style: TextStyle(color: BlitzTheme.muted)),
    ])),
    const SizedBox(height: 14),
    for (final schedule in demoSchedules) Panel(child: ListTile(
      leading: const Icon(Icons.access_time, color: BlitzTheme.mint),
      title: Text(schedule), subtitle: const Text('Nur lokal simuliert'),
      trailing: const Icon(Icons.check_circle, color: BlitzTheme.mint))),
  ]);

  Widget chargers() => ListView(padding: const EdgeInsets.all(16), children: [
    Row(children: [
      const Expanded(child: SectionTitle('Wallboxen', subtitle: 'Geräte und Zugriff')),
      IconButton.filled(
        tooltip: 'Wallbox hinzufügen',
        onPressed: openOnboarding, icon: const Icon(Icons.add)),
    ]),
    const SizedBox(height: 14),
    for (final charger in const [
      ('BLITZ Zuhause', 'BLITZ 11', '11,0 kW', 'ONLINE'),
      ('BLITZ Garage', 'BLITZ 22', '22,1 kW', 'OFFLINE'),
    ]) ...[
      Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(charger.$1,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
          Text(charger.$4, style: const TextStyle(
            color: BlitzTheme.mint, fontSize: 10)),
        ]),
        const SizedBox(height: 15),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Metric('Modell', charger.$2), Metric('Max. Leistung', charger.$3),
        ]),
        const SizedBox(height: 12),
        OutlinedButton(onPressed: () => demoMessage(context, 'Gerät verwalten'),
          child: const Text('Gerät verwalten (Demo)')),
      ])),
      const SizedBox(height: 12),
    ],
    const SizedBox(height: 13),
    const SectionTitle('RFID & Nutzer', subtitle: 'Wer darf an dieser Wallbox laden?'),
    const SizedBox(height: 12),
    const Panel(child: Column(children: [
      ListTile(contentPadding: EdgeInsets.zero,
        leading: Icon(Icons.badge, color: BlitzTheme.mint),
        title: Text('Karte Anna'), subtitle: Text('****8C22 · Privat')),
      Divider(),
      ListTile(contentPadding: EdgeInsets.zero,
        leading: Icon(Icons.badge, color: BlitzTheme.mint),
        title: Text('Firmenwagen Ben'), subtitle: Text('****7129 · Firmenwagen')),
    ])),
  ]);

  Widget settings() => ListView(padding: const EdgeInsets.all(16), children: [
    const SectionTitle('Einstellungen'),
    const SizedBox(height: 14),
    const Panel(child: ListTile(contentPadding: EdgeInsets.zero,
      title: Text('Info'), subtitle: Text('info@walectra.de'),
      leading: Icon(Icons.info_outline, color: BlitzTheme.mint))),
    const SizedBox(height: 12),
    const Panel(child: ListTile(contentPadding: EdgeInsets.zero,
      title: Text('Sprache'), subtitle: Text('Deutsch (Englisch geplant)'),
      leading: Icon(Icons.language, color: BlitzTheme.mint))),
    const SizedBox(height: 12),
    const Panel(child: ListTile(contentPadding: EdgeInsets.zero,
      title: Text('Strompreis'), subtitle: Text('0,32 € / kWh · Demo'),
      leading: Icon(Icons.euro, color: BlitzTheme.mint))),
    const SizedBox(height: 12),
    Panel(child: ListTile(contentPadding: EdgeInsets.zero,
      title: const Text('Installateur / Fachbetrieb'),
      subtitle: const Text('Netzwerk, OCPP, Modbus, PLC / ISO 15118, Diagnose'),
      leading: const Icon(Icons.build, color: BlitzTheme.mint),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => const InstallerPreview())),
    )),
    const SizedBox(height: 12),
    const Panel(child: ListTile(contentPadding: EdgeInsets.zero,
      title: Text('Zugriff & Eigentum'),
      subtitle: Text('Gerätezuordnung benötigt eine sichere Eigentumsprüfung.'),
      leading: Icon(Icons.verified_user_outlined, color: BlitzTheme.mint))),
    const SizedBox(height: 12),
    const Panel(child: ListTile(contentPadding: EdgeInsets.zero,
      title: Text('Impressum'), subtitle: Text('Walectra · rechtliche Angaben folgen'))),
    const SizedBox(height: 15),
    const Center(child: Text('BLITZ · UI-Prototyp', style:
      TextStyle(color: BlitzTheme.muted, fontSize: 12))),
  ]);
}

class OnboardingWizard extends StatefulWidget {
  const OnboardingWizard({super.key});
  @override
  State<OnboardingWizard> createState() => _OnboardingWizardState();
}

class _OnboardingWizardState extends State<OnboardingWizard> {
  int step = 0;
  String network = 'Ethernet';
  final ssid = TextEditingController();
  final password = TextEditingController();
  @override
  void dispose() {
    ssid.dispose();
    password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const BlitzLogo(), actions: const [DemoBadge(),
      SizedBox(width: 15)]),
    body: SafeArea(child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SectionTitle('Wallbox einrichten'),
        const SizedBox(height: 8),
        Text('SCHRITT ${step + 1} VON 6',
          style: const TextStyle(color: BlitzTheme.muted, fontSize: 11)),
        const SizedBox(height: 12),
        LinearProgressIndicator(value: (step + 1) / 6,
          backgroundColor: BlitzTheme.panel),
        const SizedBox(height: 22),
        Expanded(child: SingleChildScrollView(child: stepContent())),
        SizedBox(width: double.infinity, child: FilledButton(
          onPressed: () {
            if (step == 5) {
              Navigator.of(context).pop();
            } else {
              setState(() => step++);
            }
          },
          child: Text(step == 5 ? 'Zur Übersicht' : 'Weiter (Demo)'),
        )),
      ]),
    )),
  );

  Widget stepContent() {
    switch (step) {
    case 0: return Column(children: [
      const SizedBox(height: 30),
      const Icon(Icons.bolt, color: BlitzTheme.mint, size: 68),
      const SizedBox(height: 14),
      const SectionTitle('Wallbox hinzufügen'),
      const SizedBox(height: 18),
      const Text('Starte die Einrichtung deiner BLITZ Wallbox.\n'
        'Stelle sicher, dass die Wallbox mit Strom versorgt ist.',
        textAlign: TextAlign.center),
      const SizedBox(height: 25),
      SizedBox(width: double.infinity, child: OutlinedButton.icon(
        onPressed: () => demoMessage(context, 'QR-Code scannen'),
        icon: const Icon(Icons.qr_code_scanner),
        label: const Text('QR-Code scannen (folgt)'),
      )),
      SizedBox(width: double.infinity, child: OutlinedButton.icon(
        onPressed: () => setState(() => step++),
        icon: const Icon(Icons.bluetooth),
        label: const Text('Wallbox in der Nähe finden'),
      )),
      const SizedBox(height: 15),
      const Text('Bluetooth-Hardwareerkennung ist noch nicht aktiviert.',
        textAlign: TextAlign.center,
        style: TextStyle(color: BlitzTheme.amber, fontSize: 12)),
    ]);
    case 1: return Column(children: [
      const SectionTitle('Gefundene Wallboxen', subtitle: 'Nur simulierte Bluetooth-Geräte'),
      const SizedBox(height: 18),
      for (final name in const ['BLITZ 11', 'BLITZ 22']) ...[
        Panel(child: ListTile(contentPadding: EdgeInsets.zero,
          title: Text('$name · Demo'),
          subtitle: const Text('Seriennummer nur Platzhalter'),
          leading: const Icon(Icons.bluetooth, color: BlitzTheme.mint),
          onTap: () => setState(() => step++))),
        const SizedBox(height: 10),
      ],
    ]);
    case 2: return const Panel(child: Column(children: [
      Icon(Icons.check_circle_outline, size: 62, color: BlitzTheme.mint),
      SizedBox(height: 18),
      SectionTitle('Verbunden (simuliert)'),
      SizedBox(height: 10),
      Text('Keine echte Bluetooth-Verbindung hergestellt.',
        style: TextStyle(color: BlitzTheme.amber)),
    ]));
    case 3: return Column(children: [
      const SectionTitle('Netzwerk verbinden',
        subtitle: 'Wähle WLAN oder Ethernet'),
      const SizedBox(height: 15),
      for (final name in const ['WLAN', 'Ethernet']) ...[
        Panel(child: ListTile(
          title: Text(name),
          leading: Icon(name == 'WLAN' ? Icons.wifi : Icons.settings_ethernet,
            color: BlitzTheme.mint),
          trailing: Icon(network == name
            ? Icons.radio_button_checked : Icons.radio_button_unchecked),
          onTap: () => setState(() => network = name))),
        const SizedBox(height: 10),
      ],
    ]);
    case 4: return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SectionTitle('$network verbinden'),
      const SizedBox(height: 12),
      const Text('Noch keine Hardwareübertragung.',
        style: TextStyle(color: BlitzTheme.amber)),
      const SizedBox(height: 15),
      if (network == 'WLAN') ...[
        TextField(controller: ssid, decoration: const InputDecoration(
          labelText: 'WLAN-Name (SSID)')),
        const SizedBox(height: 10),
        TextField(controller: password, obscureText: true,
          decoration: const InputDecoration(labelText: 'WLAN-Passwort')),
      ] else const Panel(child: Text('Ethernet mit DHCP – Simulation')),
      const SizedBox(height: 14),
      const Panel(child: Text(
        'Später: Backend-Registrierung → individuelle OCPP-Zugangsdaten'
        ' → Übertragung via BLE → Verbindungsprüfung.',
        style: TextStyle(color: BlitzTheme.muted))),
    ]);
    default: return const Panel(child: Column(children: [
      Icon(Icons.check_circle, color: BlitzTheme.mint, size: 64),
      SizedBox(height: 16),
      SectionTitle('Einrichtung abgeschlossen (Demo)'),
      SizedBox(height: 12),
      Text('Dies ist eine Vorschau. Es wurde keine echte Wallbox konfiguriert.',
        textAlign: TextAlign.center),
    ]));
    }
  }
}

class InstallerPreview extends StatelessWidget {
  const InstallerPreview({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Installateur / Fachbetrieb')),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      const Panel(child: Text(
        'GESCHÜTZTER BEREICH · VORSCHAU\n'
        'PIN/rollenbasierter Zugriff muss serverseitig geprüft werden.',
        style: TextStyle(color: BlitzTheme.amber))),
      const SizedBox(height: 14),
      for (final title in const ['Netzwerk', 'OCPP', 'Modbus',
        'Eingänge', 'PLC / ISO 15118', 'Diagnose']) ...[
        Panel(child: ListTile(
          title: Text(title),
          subtitle: const Text('Keine Änderung an Hardware möglich'),
          trailing: const Icon(Icons.lock_outline))),
        const SizedBox(height: 9),
      ],
    ]),
  );
}
