import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
    final latest = widget.store.sessions.isNotEmpty
        ? widget.store.sessions.first.date : DateTime.now();
    final from = range?.start ?? latest.subtract(Duration(
      days: period == 0 ? 7 : period == 1 ? 30 : 365));
    final to = range?.end.add(const Duration(days: 1)) ??
        latest.add(const Duration(days: 1));
    return widget.store.sessions.where((s) =>
      !s.date.isBefore(from) && s.date.isBefore(to) &&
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

  Future<void> copyCsv() async {
    final b = StringBuffer('\uFEFFDatum;Uhrzeit;Wallbox;Nutzer;RFID;Dauer_Minuten;kWh;Kosten_EUR\r\n');
    for (final s in results) {
      final name = widget.store.chargers.firstWhere(
        (c) => c.id == s.chargerId,
        orElse: () => widget.store.chargers.first).name;
      String quote(String value) => '"' + value.replaceAll('"', '""') + '"';
      b.write([germanDate(s.date), s.date.hour.toString().padLeft(2, '0') + ':' +
          s.date.minute.toString().padLeft(2, '0'),
        name, s.user, s.tag, s.durationMinutes.toString(),
        s.kwh.toStringAsFixed(3).replaceAll('.', ','),
        (s.kwh * widget.store.tariff).toStringAsFixed(2).replaceAll('.', ','),
      ].map(quote).join(';') + '\r\n');
    }
    await Clipboard.setData(ClipboardData(text: b.toString()));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Gefilterte Demo-CSV mit Nutzer und RFID kopiert. '
          'Datei-Download folgt mit dem Exportmodul.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final matches = results;
    final total = matches.fold<double>(0, (sum, s) => sum + s.kwh);
    final demoOriginal = period == 1 && range == null &&
        charger.isEmpty && user.isEmpty && tag.isEmpty;
    final displayedEnergy = demoOriginal ? 561.0 : total;
    final displayedCount = demoOriginal ? 32 : matches.length;
    final displayedPrice = displayedEnergy * widget.store.tariff;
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
          const SizedBox(height: 12),
          const Eyebrow('WALLBOX'),
          DropdownButton<String>(
            isExpanded: true, value: charger,
            items: [
              const DropdownMenuItem(value: '', child: Text('Alle Wallboxen')),
              for (final c in widget.store.chargers)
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
              for (final name in widget.store.sessions.map((s) => s.user).toSet())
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
              for (final uid in widget.store.sessions.map((s) => s.tag).where((v) => v.isNotEmpty).toSet())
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
              (demoOriginal ? 179.53 : displayedPrice).toStringAsFixed(2).replaceAll('.', ','),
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
            for (final n in const [38,7,29,56,52,32,85,22,35,29,30,43,29,12,50,31,43,29,14,10])
              Expanded(child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Container(
                  height: n.toDouble() + 5,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFF1A9F8A), Color(0xFF0B675B)]),
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                  ),
                ),
              )),
          ],
        )),
        const SizedBox(height: 8),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          for (final d in const ['10.10.', '16.10.', '18.10.', '25.10.', '01.11.', '07.11.'])
            Text(d, style: TextStyle(fontSize: 8, color: BlitzStyle.muted(context))),
        ]),
      ])),
      const SizedBox(height: 20),
      Row(children: [
        Expanded(child: Text('Alle Ladevorgänge (' + displayedCount.toString() + ')',
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800))),
        TextButton.icon(onPressed: copyCsv,
          icon: const Icon(Icons.download_outlined, size: 14),
          label: const Text('CSV', style: TextStyle(fontSize: 10))),
        const SizedBox(width: 5),
        BButton(label: 'XLSX', icon: Icons.table_chart,
          onPressed: () => demoToast(context,
            'XLSX-Dateiexport folgt, CSV enthält bereits alle Filter und Nutzer'),
          compact: true),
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
      const BNotice('Demo-Sessions: CSV kann kopiert werden. Live-Daten und Excel-Datei-Download '
        'werden später über die API ergänzt.'),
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
        Text(widget.store.chargers.firstWhere((c) => c.id == s.chargerId,
            orElse: () => widget.store.chargers.first).name + ' · ' +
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
