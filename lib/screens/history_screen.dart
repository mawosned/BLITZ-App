import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../services/session_exports.dart';
import '../services/charging_pdf_report.dart';
import '../models/demo_store.dart';
import '../ui/brand.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key, required this.store});
  final BlitzDemoStore store;
  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  int period = 1;
  DateTimeRange? range;
  TimeOfDay fromTime = const TimeOfDay(hour: 0, minute: 0);
  TimeOfDay untilTime = const TimeOfDay(hour: 23, minute: 59);
  String charger = '';
  String user = '';
  String tag = '';
  bool filtersOpen = false;
  @override
  void initState() { super.initState(); widget.store.addListener(refresh); }
  @override
  void dispose() { widget.store.removeListener(refresh); super.dispose(); }
  void refresh() { if (mounted) setState(() {}); }

  List<BlitzSession> get results {
    final latest = widget.store.visibleSessions.isNotEmpty
        ? widget.store.visibleSessions.first.date : DateTime.now();
    final from = range == null ? latest.subtract(Duration(
        days: period == 0 ? 7 : period == 1 ? 30 : 365))
        : DateTime(range!.start.year, range!.start.month, range!.start.day,
            fromTime.hour, fromTime.minute);
    final to = range == null ? latest.add(const Duration(days: 1))
        : DateTime(range!.end.year, range!.end.month, range!.end.day,
            untilTime.hour, untilTime.minute, 59, 999);
    return widget.store.visibleSessions.where((s) =>
      !s.date.isBefore(from) && !s.date.isAfter(to) &&
      (charger.isEmpty || s.chargerId == charger) &&
      (user.isEmpty || s.user == user) &&
      (tag.isEmpty || s.tag == tag)
    ).toList();
  }

  String germanDate(DateTime d) => d.day.toString().padLeft(2, '0') + '.' +
    d.month.toString().padLeft(2, '0') + '.' + d.year.toString();

  Future<void> customDate() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020), lastDate: DateTime(2035),
      initialDateRange: range,
    );
    if (picked != null && mounted) {
      setState(() { range = picked; filtersOpen = true; });
    }
  }


  Future<void> editTime({required bool start}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: start ? fromTime : untilTime,
      helpText: start ? 'Beginn des Zeitraums' : 'Ende des Zeitraums',
    );
    if (picked != null && mounted) {
      setState(() {
        if (start) {
          fromTime = picked;
        } else {
          untilTime = picked;
        }
      });
    }
  }

  String clock(TimeOfDay time) =>
      time.hour.toString().padLeft(2, '0') + ':' +
      time.minute.toString().padLeft(2, '0');

  Future<void> exportCsv() async {
    try {
      final saved = await SessionExportService.csv(results, widget.store);
      if (mounted && saved) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('CSV-Datei gespeichert.')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('CSV-Export fehlgeschlagen. Bitte erneut versuchen.')));
      }
    }
  }

  Future<void> exportXlsx() async {
    try {
      final saved = await SessionExportService.xlsx(results, widget.store);
      if (mounted && saved) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('XLSX-Datei gespeichert.')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('XLSX-Export fehlgeschlagen. Bitte erneut versuchen.')));
      }
    }
  }

  Future<void> exportPdf() async {
    try {
      final saved = await ChargingPdfReport.export(results, widget.store);
      if (mounted && saved) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('PDF-Bericht gespeichert.')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('PDF-Export fehlgeschlagen. Bitte erneut versuchen.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final matches = results;
    final total = matches.fold<double>(0, (sum, s) => sum + s.kwh);
    final displayedEnergy = total;
    final displayedCount = matches.length;
    final displayedPrice = displayedEnergy * widget.store.tariff;
    final anchor = widget.store.visibleSessions.isEmpty
        ? DateTime.now() : widget.store.visibleSessions.first.date;
    final chartFrom = range?.start ?? anchor.subtract(
      Duration(days: period == 0 ? 6 : period == 1 ? 29 : 364));
    final chartTo = range?.end ?? anchor;
    final spanSeconds = math.max(1,
      chartTo.difference(chartFrom).inSeconds + 86400);
    final bucketTotals = List<double>.filled(20, 0);
    for (final session in matches) {
      final position = session.date.difference(chartFrom).inSeconds;
      final index = (position / spanSeconds * bucketTotals.length)
          .floor().clamp(0, bucketTotals.length - 1);
      bucketTotals[index] += session.kwh;
    }
    final maxBucket = bucketTotals.fold<double>(0, math.max);
    return ListView(padding: const EdgeInsets.fromLTRB(7, 14, 7, 30), children: [
      const BHeading('Verlauf', subtitle: 'Ladevorgänge und Energie'),
      const SizedBox(height: 13),
      BSegment(labels: const ['7 Tage', '30 Tage', 'Jahr'],
        selected: period,
        onSelected: (index) => setState(() { period = index; range = null; })),
      const SizedBox(height: 12),
      BCard(padding: EdgeInsets.zero, onTap: () => setState(() => filtersOpen = !filtersOpen),
        child: Padding(padding: const EdgeInsets.all(12), child: Row(children: [
          const Icon(Icons.tune, size: 15),
          const SizedBox(width: 8),
          const Expanded(child: Text('Filter', style: TextStyle(
            fontSize: 12, fontWeight: FontWeight.w800))),
          Text(range == null ? (period == 0 ? '7 Tage' : period == 1 ? '30 Tage' : 'Jahr')
              : germanDate(range!.start) + '–' + germanDate(range!.end),
            style: TextStyle(fontSize: 10, color: BlitzStyle.muted(context))),
          Icon(filtersOpen ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
            size: 18, color: BlitzStyle.muted(context)),
        ]))),
      if (filtersOpen) ...[
        const SizedBox(height: 9),
        BCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Eyebrow('GENAUER ZEITRAUM'),
          const SizedBox(height: 9),
          SizedBox(width: double.infinity, child: BButton(
            label: range == null ? 'Start- und Enddatum auswählen' :
              germanDate(range!.start) + ' – ' + germanDate(range!.end),
            icon: Icons.date_range_outlined, filled: false, compact: true,
            onPressed: customDate)),
          if (range != null) ...[
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: BButton(
                label: 'Von ' + clock(fromTime),
                icon: Icons.schedule,
                filled: false, compact: true,
                onPressed: () => editTime(start: true))),
              const SizedBox(width: 8),
              Expanded(child: BButton(
                label: 'Bis ' + clock(untilTime),
                icon: Icons.schedule,
                filled: false, compact: true,
                onPressed: () => editTime(start: false))),
            ]),
          ],
          const SizedBox(height: 12),
          const Eyebrow('WALLBOX'),
          DropdownButton<String>(
            isExpanded: true, value: charger,
            items: [
              const DropdownMenuItem(value: '', child: Text('Alle Wallboxen')),
              for (final c in widget.store.visibleChargers)
                DropdownMenuItem(value: c.id, child: Text(c.name)),
            ],
            onChanged: (value) => setState(() => charger = value ?? ''),
          ),
          const SizedBox(height: 9),
          const Eyebrow('NUTZER'),
          DropdownButton<String>(
            isExpanded: true, value: user,
            items: [
              const DropdownMenuItem(value: '', child: Text('Alle Nutzer')),
              for (final name in widget.store.visibleSessions.map((s) => s.user).toSet())
                DropdownMenuItem(value: name, child: Text(name)),
            ],
            onChanged: (value) => setState(() => user = value ?? ''),
          ),
          const SizedBox(height: 9),
          const Eyebrow('RFID'),
          DropdownButton<String>(
            isExpanded: true, value: tag,
            items: [
              const DropdownMenuItem(value: '', child: Text('Alle RFID-Tags')),
              for (final uid in widget.store.visibleSessions.map((s) => s.tag).where((v) => v.isNotEmpty).toSet())
                DropdownMenuItem(value: uid, child: Text(uid)),
            ],
            onChanged: (value) => setState(() => tag = value ?? ''),
          ),
          const SizedBox(height: 12),
          Align(alignment: Alignment.centerRight, child: TextButton(
            onPressed: () => setState(() {
              range = null; charger = ''; user = ''; tag = '';
            }), child: const Text('Filter zurücksetzen'))),
        ])),
      ],
      const SizedBox(height: 13),
      Row(children: [
        Expanded(child: BCard(child: StatLabel('Energie',
          displayedEnergy.toStringAsFixed(1).replaceAll('.', ','),
          unit: ' kWh', big: true))),
        const SizedBox(width: 8),
        Expanded(child: BCard(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start, children: [
            StatLabel('Kosten',
              displayedPrice.toStringAsFixed(2).replaceAll('.', ','),
              unit: ' €', big: true),
            const SizedBox(height: 3),
            Text(widget.store.tariff.toStringAsFixed(2).replaceAll('.', ',') +
              ' €/kWh', style: TextStyle(fontSize: 9, color: BlitzStyle.muted(context))),
          ]),
        )),
      ]),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(child: BCard(child: StatLabel('Ladevorgänge',
          displayedCount.toString(), big: true))),
        const SizedBox(width: 8),
        Expanded(child: BCard(child: StatLabel('Ø pro Ladevorgang',
          displayedCount == 0 ? '0,0' :
          (displayedEnergy / displayedCount).toStringAsFixed(1).replaceAll('.', ','),
          unit: ' kWh', big: true))),
      ]),
      const SizedBox(height: 13),
      BCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Expanded(child: Text('Energie pro Tag', style: TextStyle(
            fontSize: 12, fontWeight: FontWeight.w800))),
          Text('KWH', style: TextStyle(fontSize: 10,
            letterSpacing: 1, color: BlitzStyle.muted(context))),
        ]),
        const SizedBox(height: 19),
        SizedBox(height: 140, child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final totalKwh in bucketTotals)
              Expanded(child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 240),
                  height: maxBucket <= 0 ? 3 :
                    math.max(3, totalKwh / maxBucket * 122),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFF1AB99B), Color(0xFF096454)]),
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(4)),
                  ),
                ),
              )),
          ],
        )),
        const SizedBox(height: 9),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(germanDate(chartFrom).substring(0, 6),
            style: TextStyle(fontSize: 8, color: BlitzStyle.muted(context))),
          Text('Energie: ' +
            total.toStringAsFixed(1).replaceAll('.', ',') + ' kWh',
            style: TextStyle(fontSize: 9, color: BlitzStyle.muted(context))),
          Text(germanDate(chartTo).substring(0, 6),
            style: TextStyle(fontSize: 8, color: BlitzStyle.muted(context))),
        ]),
      ])),
      const SizedBox(height: 20),
      Text('Alle Ladevorgänge (' + displayedCount.toString() + ')',
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(child: BButton(label: 'CSV', icon: Icons.download_outlined,
          onPressed: exportCsv, compact: true, filled: false)),
        const SizedBox(width: 6),
        Expanded(child: BButton(label: 'XLSX', icon: Icons.table_chart,
          onPressed: exportXlsx, compact: true, filled: false)),
        const SizedBox(width: 6),
        Expanded(child: BButton(label: 'PDF-Bericht', icon: Icons.picture_as_pdf_outlined,
          onPressed: exportPdf, compact: true)),
      ]),
      const SizedBox(height: 8),
      BCard(padding: EdgeInsets.zero,
        child: Column(children: [
          if (matches.isEmpty) const Padding(
            padding: EdgeInsets.all(22), child: Text('Keine Ladesessions im ausgewählten Zeitraum')),
          for (var i = 0; i < matches.length; i++) ...[
            _sessionRow(matches[i]),
            if (i != matches.length - 1)
              Divider(height: 1, color: BlitzStyle.line(context)),
          ],
        ]),
      ),
      const SizedBox(height: 13),
      BNotice(widget.store.liveMode
        ? 'LIVE / LESEMODUS: Es werden nur abgeschlossene, vom Backend gelesene Sessions exportiert. Keine eichrechtliche Bestätigung.'
        : 'Die Demo-Exporte verwenden nur angezeigte, gefilterte Daten. Echte Ladesessions werden später sicher vom Backend geladen.'),
    ]);
  }

  Widget _sessionRow(BlitzSession s) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 13),
    child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
      Container(width: 32, height: 32,
        decoration: BoxDecoration(
          color: BlitzStyle.panel2(context), borderRadius: BorderRadius.circular(10)),
        child: const Icon(Icons.bolt_outlined, color: BlitzStyle.mint, size: 18)),
      const SizedBox(width: 10),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(germanDate(s.date).substring(0, 6) + '  ' +
            s.date.hour.toString().padLeft(2, '0') + ':' +
            s.date.minute.toString().padLeft(2, '0'),
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text(widget.store.visibleChargers.firstWhere((c) => c.id == s.chargerId,
            orElse: () => widget.store.visibleChargers.first).name + ' · ' +
          s.durationMinutes.toString() + ' min',
          style: TextStyle(fontSize: 9, color: BlitzStyle.muted(context))),
        const SizedBox(height: 5),
        Text(s.user + (s.tag.isEmpty ? '' : '  ·  ' + s.tag),
          style: TextStyle(fontSize: 9,
            color: s.tag.isEmpty ? BlitzStyle.muted(context) : BlitzStyle.mint)),
      ])),
      Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Text(s.kwh.toStringAsFixed(1).replaceAll('.', ',') + ' kWh',
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text((s.kwh * widget.store.tariff).toStringAsFixed(2)
          .replaceAll('.', ',') + ' €',
          style: TextStyle(fontSize: 9, color: BlitzStyle.muted(context))),
      ]),
    ]),
  );
}
