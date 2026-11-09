import 'package:flutter/material.dart';
import '../models/demo_store.dart';
import '../ui/brand.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key, required this.store, required this.openSchedule});
  final BlitzDemoStore store;
  final VoidCallback openSchedule;
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
 {
  @override
  void initState() {
    super.initState();
    widget.store.addListener(onChanged);
  }
  void onChanged() { if (mounted) setState(() {}); }
  @override
  void dispose() {
    widget.store.removeListener(onChanged);
    super.dispose();
  }

  Future<void> unlockControl() async {
    final controller = TextEditingController();
    final password = await showDialog<String>(context: context, builder: (ctx) =>
      AlertDialog(title: const Text('Test-Lumina freigeben'),
        content: Column(mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Echte Hardwaresteuerung. Die zusätzliche Freigabe '
              'gilt 10 Minuten und berechtigt ausschließlich Start und Stop. '
              'Keine Stromregelung.'),
            const SizedBox(height: 10),
            TextField(controller: controller, obscureText: true,
              decoration: const InputDecoration(labelText: 'Steuerungs-Testpasswort'),
              onSubmitted: (value) => Navigator.pop(ctx, value)),
          ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Abbrechen')),
          FilledButton(onPressed: () => Navigator.pop(ctx, controller.text),
            child: const Text('Freigeben')),
        ]));
    controller.dispose();
    if (!mounted || password == null || password.isEmpty) return;
    try {
      await widget.store.unlockLiveControls(password);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(e.toString().replaceFirst('Bad state: ', ''))));
      }
    }
  }

  Future<void> confirmLiveCommand() async {
    final store = widget.store;
    final stop = store.liveTransactionOpen;
    final confirmed = await showDialog<bool>(context: context, builder: (ctx) =>
      AlertDialog(
        title: Text(stop ? 'Ladevorgang wirklich stoppen?' : 'Ladevorgang wirklich starten?'),
        content: Text('Wallbox: ${store.active.name}\n'
          + (stop
            ? 'Der Stop-Befehl wird an die echte Lumina gesendet. '
              'Die App prüft anschließend auf StopTransaction.'
            : 'Dies ist ein echter Ladebefehl. Fahrzeug und Ladekabel '
              'müssen sicher angeschlossen sein. Die App prüft '
              'anschließend auf StartTransaction.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Abbrechen')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true),
            child: Text(stop ? 'Echt stoppen' : 'Echt starten')),
        ]));
    if (confirmed != true || !mounted) return;
    try {
      await store.commandLive(stop: stop);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(e.toString().replaceFirst('Bad state: ', ''))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final current = store.active;
    final elapsed = Duration(seconds: store.chargingElapsedSeconds);
    final elapsedText = [
      elapsed.inHours.toString().padLeft(2, '0'),
      (elapsed.inMinutes % 60).toString().padLeft(2, '0'),
      (elapsed.inSeconds % 60).toString().padLeft(2, '0'),
    ].join(':');
    final energyText = store.liveMode ? '—' : store.charging
        ? store.chargingEnergyKwh.toStringAsFixed(2).replaceAll('.', ',')
        : '2,3';
    return ListView(
      padding: const EdgeInsets.fromLTRB(7, 14, 7, 30),
      children: [
        BCard(glow: true, padding: const EdgeInsets.all(17),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: PopupMenuButton<String>(
                padding: EdgeInsets.zero, tooltip: 'Aktive Wallbox auswählen',
                onSelected: store.selectCharger,
                itemBuilder: (_) => [
                  for (final c in store.visibleChargers)
                    PopupMenuItem(value: c.id, child: Text(c.name)),
                ],
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(current.name, style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w800)),
                    const SizedBox(width: 10),
                    Icon(Icons.keyboard_arrow_down, size: 16, color: BlitzStyle.muted(context)),
                  ]),
                  const SizedBox(height: 4),
                  Row(children: [
                    BDot(color: current.online ? BlitzStyle.mint : BlitzStyle.amber, size: 6),
                    const SizedBox(width: 5),
                    Text(current.model + ' · ' + (current.online ? 'Online' : 'Offline'),
                      style: TextStyle(fontSize: 10, color: BlitzStyle.muted(context))),
                  ]),
                ]),
              )),
              _statusPill(context, store.liveMode
                ? (store.liveTransactionOpen ? '● TRANSAKTION OFFEN' : '● KEINE TRANSAKTION')
                : (store.charging ? '● LÄDT' : '● ABGESCHLOSSEN')),
            ]),
            const SizedBox(height: 20),
            Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(store.liveMode
                  ? (store.livePowerKw?.toStringAsFixed(1).replaceAll('.', ',') ?? '—')
                  : store.displayedPowerKw.toStringAsFixed(1).replaceAll('.', ','), style: TextStyle(
                  fontSize: 56, fontWeight: FontWeight.w800, height: 1,
                  letterSpacing: -2.3, color: BlitzStyle.foreground(context))),
                const SizedBox(height: 3),
                const Eyebrow('LADELEISTUNG'),
              ])),
              Text('kW', style: TextStyle(color: BlitzStyle.muted(context), fontSize: 14)),
              const SizedBox(width: 13),
              SizedBox(width: 94, height: 63,
                child: store.liveMode
                  ? Center(child: Text('Messkurve\nfolgt',
                      textAlign: TextAlign.center, style: TextStyle(
                        color: BlitzStyle.muted(context), fontSize: 9)))
                  : CustomPaint(painter: _CurvePainter(
                  points: List<ChargingPoint>.of(store.chargingCurve),
                  elapsedSeconds: store.chargingElapsedSeconds,
                  maxKw: current.maxKw,
                  active: store.charging,
                  line: BlitzStyle.mint.withAlpha(store.charging ? 220 : 65),
                )),
              ),
            ]),
            const SizedBox(height: 20),
            Container(
              decoration: BoxDecoration(
                border: Border.all(color: BlitzStyle.line(context)),
                borderRadius: BorderRadius.circular(16),
                color: BlitzStyle.dark(context)
                    ? const Color(0xFF0D171A) : Colors.white.withAlpha(140),
              ),
              child: Row(children: [
                Expanded(child: Padding(padding: const EdgeInsets.all(12),
                  child: StatLabel('Geladen', energyText, unit: ' kWh'))),
                Container(width: 1, height: 53, color: BlitzStyle.line(context)),
                Expanded(child: Padding(padding: const EdgeInsets.all(12),
                  child: StatLabel('Dauer', store.liveMode ? '—' : elapsedText))),
                Container(width: 1, height: 53, color: BlitzStyle.line(context)),
                Expanded(child: Padding(padding: const EdgeInsets.all(12),
                  child: StatLabel('Ladestrom',
                    store.liveMode ? '—' : store.currentAmps.toString() + ' A'))),
              ]),
            ),
            const SizedBox(height: 11),
            Row(children: [
              Expanded(child: _connectionBox(context, 'NETZWERK', current.online ? 'Verbunden' : 'Offline',
                current.online)),
              const SizedBox(width: 5),
              Expanded(child: _connectionBox(context, 'OCPP',
                current.online ? 'Verbunden' : 'Getrennt', current.online)),
              const SizedBox(width: 5),
              Expanded(child: _connectionBox(context, 'LADEN',
                store.liveMode ? (store.liveTransactionOpen ? 'Offen' : 'Kein Vorgang')
                  : (store.charging ? 'Lädt' : 'Beendet'),
                store.liveMode ? store.liveTransactionOpen : store.charging)),
            ]),
            const SizedBox(height: 9),
            Row(children: [
              Expanded(child: Text(store.liveMode
                ? (store.liveFetchedAt == null ? 'Keine Serverdaten'
                    : 'Serverdaten: ' + store.liveFetchedAt!.hour.toString().padLeft(2, '0')
                      + ':' + store.liveFetchedAt!.minute.toString().padLeft(2, '0'))
                : 'Letzter Messwert vor 9 Sekunden',
                style: TextStyle(fontSize: 9, color: BlitzStyle.muted(context)))),
              Text(current.serial,
                style: TextStyle(fontSize: 9, color: BlitzStyle.muted(context))),
            ]),
            const SizedBox(height: 16),
            SizedBox(width: double.infinity,
              child: BButton(
                label: store.liveMode
                  ? (store.liveCommandBusy ? 'Warte auf OCPP-Rückmeldung…'
                      : !store.liveControlsUnlocked ? 'Fernsteuerung freigeben'
                      : store.liveTransactionOpen ? 'Laden stoppen (LIVE)' : 'Laden starten (LIVE)')
                  : (store.charging ? 'Laden stoppen' : 'Laden starten'),
                icon: store.liveMode && !store.liveControlsUnlocked
                    ? Icons.lock_open_outlined
                    : (store.liveMode ? store.liveTransactionOpen : store.charging)
                      ? Icons.stop : Icons.play_arrow,
                onPressed: !current.online || store.liveCommandBusy ||
                    (store.liveMode && store.liveError != null)
                  ? null
                  : store.liveMode
                    ? (store.liveControlsUnlocked ? confirmLiveCommand : unlockControl)
                    : store.toggleCharging,
              )),
            const SizedBox(height: 11),
            Row(children: [
              Expanded(child: Text('Aktualisiert jetzt',
                style: TextStyle(fontSize: 9, color: BlitzStyle.muted(context)))),
              GestureDetector(
                onTap: widget.openSchedule,
                child: const Text('Zeitplan öffnen',
                  style: TextStyle(color: BlitzStyle.mint, fontSize: 10, fontWeight: FontWeight.w700)),
              ),
            ]),
          ]),
        ),
        const SizedBox(height: 14),
        if (store.liveMode) const BNotice(
          'Stromregelung im Live-Modus gesperrt, bis OCPP-Kommandos und echte Messwertbestätigung sicher getestet wurden.'),
        if (!store.liveMode) ...[
        BCard(child: Column(children: [
          Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Ladestrom', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text('6 A – ' + current.maxAmps.toString() + ' A',
                style: TextStyle(color: BlitzStyle.muted(context), fontSize: 10)),
            ])),
            Text(store.currentAmps.toString(), style: const TextStyle(
              fontSize: 26, fontWeight: FontWeight.w800)),
            const SizedBox(width: 4),
            const Text('A', style: TextStyle(fontSize: 11)),
          ]),
          Align(alignment: Alignment.centerRight,
            child: Text(store.currentAmps.toString() + ' A bestätigt (Demo)',
              style: TextStyle(fontSize: 9, color: BlitzStyle.muted(context)))),
          const SizedBox(height: 8),
          SliderTheme(data: SliderTheme.of(context).copyWith(
              activeTrackColor: BlitzStyle.mint,
              thumbColor: BlitzStyle.mint,
              inactiveTrackColor: BlitzStyle.line(context),
              overlayColor: BlitzStyle.mint.withAlpha(25),
              trackHeight: 4,
            ),
            child: Slider(
              min: 6, max: current.maxAmps.toDouble(),
              value: store.currentAmps.clamp(6, current.maxAmps).toDouble(),
              onChanged: store.liveMode ? null : store.setCurrent,
            )),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text('6 A', style: TextStyle(fontSize: 9, color: BlitzStyle.muted(context))),
            Text('10 A', style: TextStyle(fontSize: 9, color: BlitzStyle.muted(context))),
            Text(current.maxAmps.toString() + ' A',
              style: const TextStyle(fontSize: 9, color: BlitzStyle.mint)),
          ]),
        ])),
        ],
        const SizedBox(height: 14),
        BCard(onTap: widget.openSchedule, child: Row(children: [
          Container(padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(color: BlitzStyle.mint.withAlpha(20),
              borderRadius: BorderRadius.circular(13)),
            child: const Icon(Icons.calendar_month_outlined, color: BlitzStyle.mint, size: 22)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Eyebrow('NÄCHSTER LADEVORGANG'),
            const SizedBox(height: 8),
            Text(store.schedules.isEmpty
              ? 'Kein Zeitplan vorhanden'
              : store.schedules.first.start + ' – ' + store.schedules.first.end,
              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
          ])),
          Text(store.currentAmps.toString() + ' A',
            style: TextStyle(fontSize: 10, color: BlitzStyle.muted(context))),
        ])),
        const SizedBox(height: 13),
        if (store.liveMode && store.liveCommandMessage != null) ...[
          BNotice(store.liveCommandMessage!),
          const SizedBox(height: 9),
        ],
        BNotice(store.liveMode
          ? (store.liveError == null
              ? 'LIVE: Echte Lumina. Start/Stop nur nach separater Freigabe und Sicherheitsbestätigung. Stromregelung bleibt gesperrt. Eine offene OCPP-Transaktion ist kein Nachweis von Stromfluss.'
              : 'Verbindung gestört: ${store.liveError}. Angezeigte Serverdaten können veraltet sein.')
          : 'Simulierte Wallbox-Daten – keine Verbindung zu echter Hardware.'),
      ],
    );
  }

  Widget _statusPill(BuildContext context, String label) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
    decoration: BoxDecoration(
      color: BlitzStyle.panel2(context),
      border: Border.all(color: BlitzStyle.line(context)),
      borderRadius: BorderRadius.circular(35)),
    child: Text(label, style: TextStyle(fontSize: 9, letterSpacing: .8,
      color: BlitzStyle.muted(context), fontWeight: FontWeight.w800)),
  );

  Widget _connectionBox(BuildContext context, String title, String status, bool on) =>
    Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: BlitzStyle.dark(context) ? const Color(0xFF0E191B) : Colors.white,
        border: Border.all(color: BlitzStyle.line(context)),
        borderRadius: BorderRadius.circular(11)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          BDot(color: on ? BlitzStyle.mint : BlitzStyle.muted(context), size: 6),
          const SizedBox(width: 4),
          Expanded(child: Text(title, maxLines: 1, style: TextStyle(fontSize: 9,
            color: BlitzStyle.muted(context), letterSpacing: 1))),
        ]),
        const SizedBox(height: 5),
        Text(status, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
      ]),
    );
}

class _CurvePainter extends CustomPainter {
  const _CurvePainter({required this.points, required this.elapsedSeconds,
    required this.maxKw, required this.active, required this.line});
  final List<ChargingPoint> points;
  final int elapsedSeconds;
  final double maxKw;
  final bool active;
  final Color line;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();
    final width = size.width;
    final height = size.height;
    final visibleSeconds = (elapsedSeconds + 4).clamp(8, 3600).toDouble();
    final maxPower = maxKw <= 0 ? 11.0 : maxKw;
    double x(int seconds) => seconds.clamp(0, visibleSeconds).toDouble()
        / visibleSeconds * width;
    double y(double kw) => height - 6 -
        kw.clamp(0.0, maxPower) / maxPower * (height - 12);
    if (!active || points.isEmpty) {
      path.moveTo(0, height - 6);
      path.lineTo(width, height - 6);
    } else {
      path.moveTo(x(points.first.seconds), y(points.first.kw));
      for (final point in points.skip(1)) {
        path.lineTo(x(point.seconds), y(point.kw));
      }
      // A constant current creates a plateau, never an artificial sine wave.
      final last = points.last;
      path.lineTo(x(elapsedSeconds > last.seconds ? elapsedSeconds : last.seconds),
          y(last.kw));
      path.lineTo(width, y(last.kw));
    }
    canvas.drawPath(path, Paint()..color = line
      ..style = PaintingStyle.stroke..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round);
  }

  @override
  bool shouldRepaint(covariant _CurvePainter old) =>
    old.elapsedSeconds != elapsedSeconds || old.active != active ||
    old.maxKw != maxKw || old.line != line ||
    old.points.length != points.length;
}
