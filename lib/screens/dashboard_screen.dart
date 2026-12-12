import 'package:flutter/material.dart';
import '../models/demo_store.dart';
import '../config/build_config.dart';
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

  Future<void> runLiveCommand() async {
    final store = widget.store;
    if (!store.liveMode || !BlitzBuildConfig.liveControlsEnabled) return;
    // Explicit confirmation for every remote physical action.
    final cpId = store.activeChargerId;
    final stop = store.liveTransactionOpen;
    final approved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(stop ? 'Echten Ladevorgang stoppen?' :
          'Echten Ladevorgang starten?'),
        content: Text('Wallbox: $cpId\nModus: LIVE / TEST\n\n' +
          (stop ? 'OCPP-RemoteStop wird angefordert.' :
                  'OCPP-RemoteStart wird angefordert.') +
          ' Die OCPP-Antwort bestätigt noch keinen Stromfluss. '
          'Bitte die Wallbox und das Fahrzeug beobachten.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Abbrechen')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true),
            child: Text(stop ? 'Wirklich stoppen' : 'Wirklich starten')),
        ],
      ),
    );
    if (approved != true || !mounted || !store.liveMode ||
        store.liveError != null || store.activeChargerId != cpId ||
        store.liveTransactionOpen != stop) {
      return;
    }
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
    // In idle state, show the last completed session *for this charger*.
    // During / just after simulated charging, show its actual timer and energy.
    final recent = store.lastDemoSessionForActive;
    final useCurrent = store.charging || store.chargingElapsedSeconds > 0;
    final seconds = useCurrent ? store.chargingElapsedSeconds
        : (recent?.durationMinutes ?? 0) * 60;
    final energy = useCurrent ? store.chargingEnergyKwh : (recent?.kwh ?? 0);
    final elapsed = Duration(seconds: store.liveMode ? store.liveDurationSeconds ?? 0 : seconds);
    final pilot = store.liveMode && BlitzBuildConfig.blePilot;
    final adjustable = current.maxAmps > 6 && (!pilot || store.liveTransactionOpen);
    final elapsedText = [
      elapsed.inHours.toString().padLeft(2, '0'),
      (elapsed.inMinutes % 60).toString().padLeft(2, '0'),
      (elapsed.inSeconds % 60).toString().padLeft(2, '0'),
    ].join(':');
    final energyText = store.liveMode
        ? (store.liveEnergyKwh?.toStringAsFixed(2).replaceAll('.', ',') ?? '—')
        : energy.toStringAsFixed(2).replaceAll('.', ',');
    final activeSchedules = store.schedules.where((s) => s.enabled).toList();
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
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Flexible(child: Text(current.name,
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w800))),
                  const SizedBox(width: 10),
                  Icon(Icons.keyboard_arrow_down, size: 16,
                    color: BlitzStyle.muted(context)),
                ]),
              )),
              _statusPill(context,
                store.liveMode
                  ? (!current.online ? 'OFFLINE'
                    : store.chargerState(current) == ChargerDisplayState.fault
                      ? 'ERROR' : 'ONLINE')
                  : store.chargerStatusLabel(current),
                store.liveMode
                  ? (!current.online ? BlitzStyle.amber
                    : store.chargerState(current) == ChargerDisplayState.fault
                      ? Colors.redAccent : BlitzStyle.mint)
                  : (store.chargerState(current) == ChargerDisplayState.fault
                      ? Colors.redAccent : !current.online
                        ? BlitzStyle.amber : BlitzStyle.mint)),
            ]),
            const SizedBox(height: 20),
            LayoutBuilder(builder: (context, constraints) {
              final value = store.liveMode
                ? (store.livePowerKw?.toStringAsFixed(1).replaceAll('.', ',') ?? '—')
                : store.displayedPowerKw.toStringAsFixed(1).replaceAll('.', ',');
              final numberSize = constraints.maxWidth < 310 ? 46.0 : 53.0;
              return Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic, children: [
                    Text(value, style: TextStyle(
                      fontSize: numberSize, fontWeight: FontWeight.w800,
                      height: 1, letterSpacing: -2.3,
                      color: BlitzStyle.foreground(context))),
                    const SizedBox(width: 4),
                    Text('kW', style: TextStyle(
                      color: BlitzStyle.muted(context), fontSize: 14)),
                  ]),
                  const SizedBox(height: 3),
                  const Eyebrow('LADELEISTUNG'),
                ]),
                const SizedBox(width: 14),
                Expanded(child: SizedBox(height: 82,
                  child: store.liveMode
                    ? Center(child: Text('Messkurve\nfolgt',
                        textAlign: TextAlign.center, style: TextStyle(
                          color: BlitzStyle.muted(context), fontSize: 9)))
                    : CustomPaint(painter: _CurvePainter(
                        points: List<ChargingPoint>.of(store.chargingCurve),
                        elapsedSeconds: store.chargingElapsedSeconds,
                        maxKw: current.maxKw,
                        active: store.charging,
                        line: BlitzStyle.mint.withAlpha(store.charging ? 240 : 75),
                      )),
                )),
              ]);
            }),
            const SizedBox(height: 14),
            if (store.liveMode)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
                decoration: BoxDecoration(
                  color: BlitzStyle.panel2(context),
                  border: Border.all(color: BlitzStyle.line(context)),
                  borderRadius: BorderRadius.circular(12)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      const Icon(Icons.electrical_services_outlined,
                        size: 17, color: BlitzStyle.mint),
                      const SizedBox(width: 8),
                      const Expanded(child: Text('Aktive Ladephasen',
                        style: TextStyle(fontSize: 11,
                          fontWeight: FontWeight.w700))),
                      Text(store.liveObservedPhases == null
                        ? 'UNBEKANNT'
                        : '${store.liveObservedPhases}-PHASIG',
                        style: TextStyle(fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: store.liveObservedPhases == null
                            ? BlitzStyle.muted(context) : BlitzStyle.mint)),
                    ]),
                    const SizedBox(height: 7),
                    Text(store.liveObservedPhases == null
                      ? (store.liveTransactionOpen
                          ? 'Noch keine vollständigen Phasenstrom-Messwerte.'
                          : 'Kein aktiver Ladevorgang – Phasen nicht messbar.')
                      : 'Aus tatsächlich gemessenen Phasenströmen ermittelt.',
                      style: TextStyle(fontSize: 9,
                        color: BlitzStyle.muted(context))),
                    if (store.livePhaseCurrents.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Wrap(spacing: 12, runSpacing: 4, children: [
                        for (final phase in ['L1', 'L2', 'L3'])
                          if (store.livePhaseCurrents.containsKey(phase))
                            Text('$phase: ${store.livePhaseCurrents[phase]!.toStringAsFixed(1).replaceAll('.', ',')} A',
                              style: TextStyle(fontSize: 10,
                                color: BlitzStyle.foreground(context))),
                      ]),
                    ],
                  ]),
              ),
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
                  child: StatLabel('Dauer', store.liveMode && store.liveDurationSeconds == null ? '—' : elapsedText))),
                Container(width: 1, height: 53, color: BlitzStyle.line(context)),
                Expanded(child: Padding(padding: const EdgeInsets.all(12),
                  child: StatLabel('Sollstrom',
                    store.liveMode
                      ? (store.liveRequestedAmps == null ? '—' : '${store.liveRequestedAmps} A*')
                      : store.currentAmps.toString() + ' A'))),
              ]),
            ),
            const SizedBox(height: 11),
            Row(children: [
              Expanded(child: _connectionBox(context, 'NETZWERK', store.liveMode
                ? (current.online ? 'Verbunden' : 'Offline') : 'Simuliert',
                store.liveMode && current.online)),
              const SizedBox(width: 5),
              Expanded(child: _connectionBox(context, 'OCPP', store.liveMode
                ? (current.online ? 'Verbunden' : 'Getrennt') : 'Nur Demo',
                store.liveMode && current.online)),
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
                : 'DEMO · Keine echten Messwerte',
                style: TextStyle(fontSize: 9, color: BlitzStyle.muted(context)))),
              Text(current.serial,
                style: TextStyle(fontSize: 9, color: BlitzStyle.muted(context))),
            ]),
            const SizedBox(height: 16),
            SizedBox(width: double.infinity,
              child: BButton(
                label: store.liveMode
                  ? (!BlitzBuildConfig.liveControlsEnabled
                      ? 'Ladesteuerung im Lesetest gesperrt'
                      : store.liveCommandBusy
                        ? 'Warte auf OCPP-Rückmeldung…'
                        : store.liveTransactionOpen
                          ? 'Laden stoppen (LIVE)'
                          : 'Laden starten (LIVE)')
                  : (store.charging ? 'Laden stoppen' : 'Laden starten'),
                icon: (store.liveMode ? store.liveTransactionOpen : store.charging)
                    ? Icons.stop : Icons.play_arrow,
                onPressed: !current.online || store.liveCommandBusy || store.liveCurrentBusy ||
                    (store.liveMode && (store.liveError != null || !BlitzBuildConfig.liveControlsEnabled))
                  ? null
                  : store.liveMode ? runLiveCommand : store.toggleCharging,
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
        if (store.liveMode)
          BNotice(BlitzBuildConfig.liveControlsEnabled
            ? pilot
              ? 'ChargeVisor prüft die freigegebenen Funktionen der Wallbox vor jedem Befehl.'
              : 'LIVE: OCPP Start/Stop und Ladestrom (6–16 A) für laufende oder zukünftige Ladevorgänge.'
            : 'LIVE / NUR LESEN: Echte Verbindungs- und Messdaten werden angezeigt. Fernstart, Fernstopp und Ladestromregelung sind deaktiviert.'),
        if (!store.liveMode || BlitzBuildConfig.liveControlsEnabled) ...[
        BCard(child: Column(children: [
          Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Ladestrom', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text('6 A – ' + current.maxAmps.toString() + ' A',
                style: TextStyle(color: BlitzStyle.muted(context), fontSize: 10)),
            ])),
            Text((store.liveMode ? store.liveSelectedAmps.clamp(6, current.maxAmps) : store.currentAmps).toString(), style: const TextStyle(
              fontSize: 26, fontWeight: FontWeight.w800)),
            const SizedBox(width: 4),
            const Text('A', style: TextStyle(fontSize: 11)),
          ]),
          Align(alignment: Alignment.centerRight,
            child: Text(store.liveMode
                ? (store.liveRequestedAmps == null
                    ? (adjustable ? 'Stromwert auswählen und Regler loslassen' : 'Stromregler derzeit gesperrt')
                    : '${store.liveRequestedAmps} A von OCPP angenommen, nicht gemessen')
                : '${store.currentAmps} A eingestellt · keine OCPP-Bestätigung (Demo)',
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
              divisions: current.maxAmps > 6 ? current.maxAmps - 6 : null,
              value: (store.liveMode ? store.liveSelectedAmps.clamp(6, current.maxAmps) : store.currentAmps)
                .clamp(6, current.maxAmps).toDouble(),
              onChanged: store.liveMode
                ? (adjustable && current.online && !store.liveCurrentBusy &&
                    !store.liveCommandBusy && store.liveError == null
                    ? store.previewLiveCurrent : null)
                : store.setCurrent,
              onChangeEnd: store.liveMode && adjustable && current.online && !store.liveCommandBusy &&
                !store.liveCurrentBusy && store.liveError == null
                ? (amps) async {
                    try {
                      await store.requestLiveCurrent(amps.round());
                    } catch (e) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                          content: Text(e.toString().replaceFirst('Bad state: ', ''))));
                      }
                    }
                  }
                : null,
            )),
          // A Flutter Slider includes horizontal track padding. The 10 A
          // tick must be at 40% of a 6..16 A track, NOT at the center (11 A).
          LayoutBuilder(builder: (context, constraints) {
            final span = current.maxAmps - 6;
            final usable = (constraints.maxWidth - 48)
                .clamp(0.0, double.infinity).toDouble();
            final tenPosition = span > 0 ? 24 + usable * (4 / span) : 0.0;
            final labelLeft = (tenPosition - 13).clamp(
              0.0, (constraints.maxWidth - 30)
                  .clamp(0.0, double.infinity)).toDouble();
            return SizedBox(height: 17, child: Stack(children: [
              Positioned(left: 0, child: Text('6 A',
                style: TextStyle(fontSize: 9, color: BlitzStyle.muted(context)))),
              if (current.maxAmps > 10)
                Positioned(left: labelLeft, child: Text('10 A',
                  style: TextStyle(fontSize: 9, color: BlitzStyle.muted(context)))),
              Positioned(right: 0, child: Text('${current.maxAmps} A',
                style: const TextStyle(fontSize: 9, color: BlitzStyle.mint))),
            ]));
          }),
          if (store.liveMode) ...[
            const SizedBox(height: 10),
            Align(alignment: Alignment.centerLeft, child: Text(
              store.liveTransactionOpen
                ? 'Beim Loslassen: Stromgrenze für laufenden Ladevorgang setzen'
                : pilot ? 'Die Stromgrenze lässt sich während der Ladung einstellen.'
                : 'Beim Loslassen: Standardstrom für nächsten Ladevorgang setzen',
              style: TextStyle(fontSize: 10, color: BlitzStyle.muted(context)))),
            if (store.liveMeasuredAmps != null)
              Align(alignment: Alignment.centerLeft, child: Text(
                'Gemessener Strom: ${store.liveMeasuredAmps!.toStringAsFixed(1).replaceAll('.', ',')} A',
                style: TextStyle(fontSize: 10, color: BlitzStyle.mint))),
            if (store.liveCurrentMessage != null)
              BNotice(store.liveCurrentMessage!),
          ],
        ])),
        ],
        if (activeSchedules.isNotEmpty) ...[
          const SizedBox(height: 14),
          BCard(onTap: widget.openSchedule, child: Row(children: [
            Container(padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(color: BlitzStyle.mint.withAlpha(20),
                borderRadius: BorderRadius.circular(13)),
              child: const Icon(Icons.calendar_month_outlined,
                color: BlitzStyle.mint, size: 22)),
            const SizedBox(width: 12),
            Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Eyebrow('AKTIVER LADEZEITPLAN'),
                const SizedBox(height: 8),
                Text(activeSchedules.first.start + ' – ' + activeSchedules.first.end,
                  style: const TextStyle(fontSize: 11.5,
                    fontWeight: FontWeight.w800)),
              ])),
            Text(store.currentAmps.toString() + ' A',
              style: TextStyle(fontSize: 10,
                color: BlitzStyle.muted(context))),
          ])),
        ],
        const SizedBox(height: 13),
        if (store.liveMode && store.liveCommandMessage != null) ...[
          BNotice(store.liveCommandMessage!),
          const SizedBox(height: 9),
        ],
        BNotice(store.liveMode
          ? (store.liveError == null
              ? (BlitzBuildConfig.liveControlsEnabled
                ? pilot
              ? 'ChargeVisor prüft die freigegebenen Funktionen der Wallbox vor jedem Befehl.'
              : 'LIVE: OCPP Start/Stop + Strombegrenzung während und vor der Ladung. *Sollstrom ist ein quittierter OCPP-Wert, keine Messung.'
                : 'LIVE: Echte Lumina, nur Lesemodus. Eine offene OCPP-Transaktion ist kein Nachweis von Stromfluss.')
              : 'Verbindung gestört: ${store.liveError}. Angezeigte Serverdaten können veraltet sein.')
          : 'Simulierte Wallbox-Daten – keine Verbindung zu echter Hardware.'),
      ],
    );
  }

  Widget _statusPill(BuildContext context, String label, Color stateColor) =>
    Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: BlitzStyle.panel2(context),
        border: Border.all(color: BlitzStyle.line(context)),
        borderRadius: BorderRadius.circular(35)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        BDot(color: stateColor, size: 8),
        const SizedBox(width: 5),
        Text(label, style: TextStyle(fontSize: 9, letterSpacing: .8,
          color: stateColor, fontWeight: FontWeight.w800)),
      ]),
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
    if (active && points.isNotEmpty) {
      final fill = Path.from(path)
        ..lineTo(width, height - 6)
        ..lineTo(0, height - 6)
        ..close();
      canvas.drawPath(fill, Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter, end: Alignment.bottomCenter,
          colors: [BlitzStyle.mint.withAlpha(33), BlitzStyle.mint.withAlpha(4)],
        ).createShader(Offset.zero & size));
    }
    canvas.drawPath(path, Paint()..color = line
      ..style = PaintingStyle.stroke..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round);
  }

  @override
  bool shouldRepaint(covariant _CurvePainter old) =>
    old.elapsedSeconds != elapsedSeconds || old.active != active ||
    old.maxKw != maxKw || old.line != line ||
    old.points.length != points.length;
}
