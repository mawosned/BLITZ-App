import 'package:flutter/material.dart';
import '../models/demo_store.dart';
import '../ui/brand.dart';

class ScheduleScreen extends StatefulWidget {
  const ScheduleScreen({super.key, required this.store});
  final BlitzDemoStore store;
  @override
  State<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends State<ScheduleScreen> {
  @override
  void initState() { super.initState(); widget.store.addListener(refresh); }
  @override
  void dispose() { widget.store.removeListener(refresh); super.dispose(); }
  void refresh() { if (mounted) setState(() {}); }

  Future<void> createSchedule() async {
    TimeOfDay start = const TimeOfDay(hour: 22, minute: 0);
    TimeOfDay end = const TimeOfDay(hour: 6, minute: 0);
    String days = 'Täglich';
    if (!mounted) return;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, update) =>
        AlertDialog(
          title: const Text('Zeitplan anlegen'),
          content: Column(mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Laden innerhalb eines Zeitfensters erlauben',
              style: TextStyle(fontSize: 12)),
            const SizedBox(height: 14),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Beginn'),
              trailing: Text(start.format(ctx)),
              onTap: () async {
                final value = await showTimePicker(context: ctx, initialTime: start);
                if (value != null) update(() => start = value);
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Ende'),
              trailing: Text(end.format(ctx)),
              onTap: () async {
                final value = await showTimePicker(context: ctx, initialTime: end);
                if (value != null) update(() => end = value);
              },
            ),
            DropdownButton<String>(
              isExpanded: true, value: days,
              items: const [
                DropdownMenuItem(value: 'Täglich', child: Text('Täglich')),
                DropdownMenuItem(value: 'Mo–Fr', child: Text('Montag bis Freitag')),
                DropdownMenuItem(value: 'Sa–So', child: Text('Wochenende')),
              ],
              onChanged: (v) => update(() => days = v ?? days),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Abbrechen')),
            FilledButton(onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Speichern')),
          ],
        )),
    );
    if (accepted == true && mounted) {
      String format(TimeOfDay t) =>
        t.hour.toString().padLeft(2, '0') + ':' + t.minute.toString().padLeft(2, '0');
      widget.store.addSchedule(format(start), format(end), days);
    }
  }

  @override
  Widget build(BuildContext context) {
    final schedules = widget.store.schedules;
    return ListView(padding: const EdgeInsets.fromLTRB(7, 14, 7, 30), children: [
      Row(children: [
        const Expanded(child: BHeading('Zeitplan', subtitle: 'Ladezeiten automatisieren')),
        BButton(label: 'Zeitplan anlegen', icon: Icons.add,
          compact: true, onPressed: createSchedule),
      ]),
      const SizedBox(height: 18),
      BCard(glow: true, child: Column(
        crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Eyebrow('NÄCHSTER LADEVORGANG'),
          const SizedBox(height: 14),
          Text(schedules.where((s) => s.enabled).isEmpty
            ? 'Kein Ladevorgang geplant'
            : schedules.firstWhere((s) => s.enabled).days + ' · ' +
              schedules.firstWhere((s) => s.enabled).start + ' – ' +
              schedules.firstWhere((s) => s.enabled).end,
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15,
              color: BlitzStyle.muted(context))),
        ]),
      ),
      const SizedBox(height: 13),
      BCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: const [
          Expanded(child: Text('Wofür Zeitpläne gedacht sind',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800))),
          DemoPill(tiny: true),
        ]),
        const SizedBox(height: 13),
        _hint(Icons.nights_stay_outlined, 'Nachtladen innerhalb eines festen Zeitfensters.'),
        const SizedBox(height: 10),
        _hint(Icons.trending_down, 'Laden zu günstigen Off-Peak-Stromtarifen.'),
        const SizedBox(height: 10),
        _hint(Icons.cloud_outlined, 'Später übernimmt das BLITZ-Backend oder die Wallbox die Ausführung – unabhängig davon, ob dein Smartphone online ist.'),
      ])),
      const SizedBox(height: 13),
      if (schedules.isEmpty)
        Container(
          constraints: const BoxConstraints(minHeight: 245),
          decoration: BoxDecoration(
            color: BlitzStyle.panel(context).withAlpha(90),
            border: Border.all(color: BlitzStyle.line(context),
              style: BorderStyle.solid),
            borderRadius: BorderRadius.circular(20)),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Container(padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(color: BlitzStyle.mint.withAlpha(22),
                borderRadius: BorderRadius.circular(13)),
              child: const Icon(Icons.calendar_month_outlined,
                color: BlitzStyle.mint, size: 25)),
            const SizedBox(height: 16),
            const Text('Kein Zeitplan vorhanden',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            Text('Plane deine Ladezeiten – zum Beispiel nachts\nzu günstigen Tarifen.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, height: 1.5,
                color: BlitzStyle.muted(context))),
            const SizedBox(height: 16),
            BButton(label: 'Zeitplan anlegen', compact: true,
              onPressed: createSchedule),
          ]),
        )
      else ...[
        for (final entry in schedules) ...[
          BCard(child: Row(children: [
            const Icon(Icons.calendar_month_outlined, color: BlitzStyle.mint),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(entry.start + ' – ' + entry.end,
                style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(entry.days + ' · Simulierter Zeitplan',
                style: TextStyle(fontSize: 10, color: BlitzStyle.muted(context))),
            ])),
            Switch(value: entry.enabled, activeThumbColor: BlitzStyle.mint,
              onChanged: (on) => widget.store.toggleSchedule(entry, on)),
            IconButton(icon: const Icon(Icons.delete_outline),
              onPressed: () => widget.store.deleteSchedule(entry)),
          ])),
          const SizedBox(height: 10),
        ],
      ],
      const SizedBox(height: 13),
      const BNotice('Zeitpläne werden derzeit simuliert. Die Ausführung übernimmt später das BLITZ-Backend.'),
    ]);
  }

  Widget _hint(IconData icon, String label) => Row(
    crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, color: BlitzStyle.mint, size: 13),
      const SizedBox(width: 8),
      Expanded(child: Text(label, style: TextStyle(
        fontSize: 10.5, height: 1.5, color: BlitzStyle.muted(context)))),
    ],
  );
}
