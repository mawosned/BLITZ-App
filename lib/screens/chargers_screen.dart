import 'package:flutter/material.dart';
import '../models/demo_store.dart';
import '../services/rfid_exports.dart';
import '../ui/brand.dart';
import '../ui/consumer_rfid_panel.dart';
import '../ui/live_rfid_panel.dart';
import '../ui/live_ocpp_tools.dart';
import '../config/build_config.dart';

class ChargersScreen extends StatefulWidget {
  const ChargersScreen({super.key, required this.store, required this.onAdd});
  final BlitzDemoStore store;
  final VoidCallback onAdd;
  @override
  State<ChargersScreen> createState() => _ChargersScreenState();
}

class _ChargersScreenState extends State<ChargersScreen> {
  final List<String> pendingDemoScans = [];
  @override
  void initState() { super.initState(); widget.store.addListener(refresh); }
  @override
  void dispose() { widget.store.removeListener(refresh); super.dispose(); }
  void refresh() { if (mounted) setState(() {}); }

  Future<void> rename(BlitzCharger charger) async {
    final name = TextEditingController(text: charger.name);
    final result = await showDialog<String>(context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Wallbox umbenennen'),
        content: TextField(controller: name,
          maxLength: 60, decoration: const InputDecoration(labelText: 'Name')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Abbrechen')),
          FilledButton(onPressed: () => Navigator.pop(ctx, name.text),
            child: const Text('Speichern')),
        ]));
    name.dispose();
    if (result != null) widget.store.renameCharger(charger, result);
  }

  Future<void> remove(BlitzCharger charger) async {
    final ok = await showDialog<bool>(context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Wallbox entfernen?'),
        content: Text('Nur die Demo-Wallbox ' + charger.name +
          ' wird aus dieser Ansicht entfernt.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Abbrechen')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Entfernen')),
        ]));
    if (ok == true) widget.store.removeCharger(charger.id);
  }

  void openDeviceSettings(BlitzCharger charger) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            title: Text(charger.name,
              style: const TextStyle(fontWeight: FontWeight.w800)),
            subtitle: const Text('Geräteeinstellungen')),
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: const Text('Wallbox umbenennen'),
            onTap: () {
              Navigator.pop(sheetContext);
              rename(charger);
            }),
          const ListTile(
            leading: Icon(Icons.move_up_outlined),
            title: Text('Wallbox übertragen'),
            subtitle: Text('Noch nicht verfügbar: Erfordert sichere '
              'Eigentümer- und Berechtigungsprüfung im Backend.'),
            enabled: false),
          ListTile(
            leading: const Icon(Icons.delete_outline),
            title: const Text('Wallbox entfernen'),
            onTap: () {
              Navigator.pop(sheetContext);
              remove(charger);
            }),
        ]),
      )),
    );
  }

  Future<void> addCard({String? scannedUid}) async {
    final name = TextEditingController();
    final owner = TextEditingController();
    String kind = 'PRIVAT';
    final ok = await showDialog<bool>(context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(scannedUid == null ? 'RFID-Karte hinzufügen' : 'Neue Karte zuordnen'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            if (scannedUid != null) Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text('Erkanntes Test-Tag: ' + scannedUid)),
            TextField(controller: name, decoration: const InputDecoration(
              labelText: 'Kartenbezeichnung', hintText: 'z. B. Firmenwagen')),
            const SizedBox(height: 10),
            TextField(controller: owner, decoration: const InputDecoration(
              labelText: 'Nutzername', hintText: 'z. B. Anna Berger')),
            const SizedBox(height: 10),
            DropdownButton<String>(value: kind, isExpanded: true,
              items: const [
                DropdownMenuItem(value: 'PRIVAT', child: Text('Privat')),
                DropdownMenuItem(value: 'FIRMENWAGEN', child: Text('Firmenwagen')),
                DropdownMenuItem(value: 'GAST', child: Text('Gast')),
              ],
              onChanged: (v) => setLocal(() => kind = v ?? kind)),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Abbrechen')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Zuordnen')),
          ],
        ),
      ),
    );
    if (ok == true && name.text.trim().isNotEmpty && owner.text.trim().isNotEmpty) {
      widget.store.addCard(name.text, owner.text, kind, scannedUid: scannedUid);
      if (scannedUid != null) setState(() => pendingDemoScans.remove(scannedUid));
    } else if (ok == true && mounted) {
      demoToast(context, 'Kartenname und Nutzername sind Pflichtfelder');
    }
    name.dispose(); owner.dispose();
  }

  Future<void> exportRfid() async {
    final visibleCards = widget.store.rfids.where(
      (card) => card.chargePointId == widget.store.activeChargerId,
    ).toList();
    try {
      await RfidExportService.csv(visibleCards, widget.store);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('RFID-CSV konnte nicht gespeichert werden.')));
    }
  }

  void fakeScan() {
    final tag = 'DEMO-SCAN-' + (pendingDemoScans.length + 1).toString().padLeft(2, '0');
    setState(() => pendingDemoScans.add(tag));
  }

  @override
  Widget build(BuildContext context) =>
    widget.store.liveMode ? _liveChargerList(context) : ListView(
    padding: const EdgeInsets.fromLTRB(7, 14, 7, 30), children: [
      Row(children: [
        const Expanded(child: BHeading('Wallboxen', subtitle: 'Geräte und Zugriff')),
        BButton(label: 'Wallbox hinzufügen', icon: Icons.add,
          compact: true, onPressed: widget.onAdd),
      ]),
      const SizedBox(height: 13),
      for (final box in widget.store.chargers) ...[
        BCard(glow: box.id == widget.store.activeChargerId,
          borderColor: box.id == widget.store.activeChargerId
            ? BlitzStyle.mint.withAlpha(90) : null,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(box.name, style: const TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 5),
                  Row(children: [
                    if (box.id == widget.store.activeChargerId) ...[
                      _tinyStatus('AKTIV', BlitzStyle.mint),
                      const SizedBox(width: 5),
                    ],
                    Expanded(child: Text(box.model + ' · ' + box.serial,
                      style: TextStyle(fontSize: 9, color: BlitzStyle.muted(context)))),
                  ]),
                ])),
              _tinyStatus('● ' + widget.store.chargerStatusLabel(box),
                !box.online ? BlitzStyle.amber :
                  widget.store.chargerState(box) == ChargerDisplayState.charging
                    ? BlitzStyle.mint : BlitzStyle.muted(context)),
            ]),
            const SizedBox(height: 13),
            Container(padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: BlitzStyle.panel2(context),
                borderRadius: BorderRadius.circular(14)),
              child: Row(children: [
                Expanded(child: StatLabel('MAX. LEISTUNG',
                  box.maxKw.toStringAsFixed(1).replaceAll('.', ',') + ' kW')),
                Expanded(child: StatLabel('MAX. STROM',
                  box.maxAmps.toString() + ' A')),
                Expanded(child: StatLabel('FIRMWARE', box.firmware)),
              ]),
            ),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: Text('Zuletzt gesehen ' + box.lastSeen,
                style: TextStyle(fontSize: 9, color: BlitzStyle.muted(context)))),
              if (box.id != widget.store.activeChargerId)
                TextButton.icon(
                  onPressed: () => widget.store.selectCharger(box.id),
                  icon: const Icon(Icons.bolt, size: 12),
                  label: const Text('Zur aktiven Wallbox'),
                  style: TextButton.styleFrom(
                    textStyle: const TextStyle(fontSize: 9),
                    foregroundColor: BlitzStyle.mint)),
              IconButton(onPressed: () => openDeviceSettings(box),
                icon: const Icon(Icons.settings_outlined, size: 19),
                tooltip: 'Geräteeinstellungen'),
            ]),
          ])),
        const SizedBox(height: 10),
      ],
      const SizedBox(height: 13),
      Row(children: [
        Expanded(child: BHeading('RFID & Nutzer',
          subtitle: widget.store.active.name + ' · Wer darf an dieser Wallbox laden?')),
        IconButton(
          onPressed: exportRfid,
          icon: const Icon(Icons.download_outlined, size: 18),
          tooltip: 'RFID-Nutzer als CSV exportieren',
        ),
        TextButton.icon(onPressed: () => addCard(),
          icon: const Icon(Icons.add, size: 14),
          label: const Text('Karte')),
      ]),
      const SizedBox(height: 10),
      BCard(padding: EdgeInsets.zero, child: Column(children: [
        if (widget.store.rfids.where(
          (c) => c.chargePointId == widget.store.activeChargerId).isEmpty)
            const Padding(
          padding: EdgeInsets.all(20), child: Text('Noch keine RFID-Karten')),
        for (final card in widget.store.rfids.where(
          (c) => c.chargePointId == widget.store.activeChargerId)) ...[
          Padding(padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
            child: Row(children: [
              Container(width: 33, height: 33, alignment: Alignment.center,
                decoration: BoxDecoration(color: BlitzStyle.mint.withAlpha(20),
                  borderRadius: BorderRadius.circular(11)),
                child: const Icon(Icons.credit_card, color: BlitzStyle.mint, size: 17)),
              const SizedBox(width: 9),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(card.name, style: const TextStyle(fontSize: 11,
                  fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(card.user + ' · ' + card.uid,
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 9, color: BlitzStyle.muted(context))),
              ])),
              _tinyStatus(card.kind, card.kind == 'PRIVAT'
                ? BlitzStyle.mint : const Color(0xFFB38BE7)),
              const SizedBox(width: 5),
              IconButton(onPressed: () => widget.store.deleteCard(card),
                tooltip: 'Karte löschen',
                icon: const Icon(Icons.delete_outline, size: 17)),
              Switch(value: card.enabled,
                activeThumbColor: BlitzStyle.mint,
                onChanged: (on) => widget.store.toggleCard(card, on)),
            ]),
          ),
          Divider(height: 1, color: BlitzStyle.line(context)),
        ],
      ])),
      const SizedBox(height: 12),
      BCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Expanded(child: Text('Neue RFID-Tags',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800))),
          BButton(label: 'Scan simulieren', icon: Icons.nfc,
            compact: true, filled: false, onPressed: fakeScan),
        ]),
        const SizedBox(height: 7),
        Text('Ein echter Scan erscheint später automatisch vom OCPP-Backend. '
          'Die Karte bleibt gesperrt, bis sie einem Nutzer zugeordnet wird.',
          style: TextStyle(fontSize: 10, color: BlitzStyle.muted(context))),
        const SizedBox(height: 8),
        for (final tag in pendingDemoScans)
          Row(children: [
            const Icon(Icons.nfc, color: BlitzStyle.amber),
            const SizedBox(width: 10),
            Expanded(child: Text(tag, style: const TextStyle(fontSize: 11))),
            TextButton(onPressed: () => addCard(scannedUid: tag),
              child: const Text('Zuordnen')),
          ]),
      ])),
      const SizedBox(height: 13),
      const BNotice('Die RFID-Liste und der CSV-Export beziehen sich auf die aktuell ausgewählte '
        'Wallbox. Nutzername und RFID-UID werden gemeinsam exportiert. '
        'Demo: Daten nur lokal, noch nicht mit dem Backend synchronisiert.'),
    ]);

  Widget _tinyStatus(String label, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
    decoration: BoxDecoration(
      color: color.withAlpha(20),
      border: Border.all(color: color.withAlpha(42)),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(label, style: TextStyle(fontSize: 8.3,
      color: color, fontWeight: FontWeight.w800)),
  );
  Widget _liveChargerList(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(7, 14, 7, 30),
    children: [
      const BHeading('Wallboxen', subtitle: BlitzBuildConfig.blePilot
        ? null : 'Echte Geräte vom Walectra-Testserver'),
      const SizedBox(height: 13),
      if (BlitzBuildConfig.blePilot)
        BButton(label: 'Wallbox hinzufügen', icon: Icons.add, onPressed: widget.onAdd)
      else
        BNotice(BlitzBuildConfig.liveControlsEnabled
          ? 'LIVE: Status, Ladevorgänge und RFID-Berechtigungen kommen direkt vom Backend.'
          : 'LIVE / LESEMODUS: Es sind nur Statusdaten sichtbar. RFID-Änderungen und Gerätekonfiguration bleiben gesperrt.'),
      const SizedBox(height: 12),
      for (final box in widget.store.visibleChargers) ...[
        BCard(glow: box.id == widget.store.activeChargerId,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(box.name, style: const TextStyle(
              fontSize: 13, fontWeight: FontWeight.w800)),
            const SizedBox(height: 5),
            Text(box.model + ' · ' + box.serial, style: TextStyle(
              fontSize: 10, color: BlitzStyle.muted(context))),
            const SizedBox(height: 9),
            Text(box.online ? '● OCPP verbunden' : '● OCPP offline',
              style: TextStyle(fontSize: 11,
                color: box.online ? BlitzStyle.mint : BlitzStyle.amber)),
            const SizedBox(height: 9),
            SizedBox(width: double.infinity, child: BButton(
              label: box.id == widget.store.activeChargerId
                ? 'Aktive Wallbox' : 'Im Dashboard anzeigen',
              filled: box.id != widget.store.activeChargerId,
              onPressed: box.id == widget.store.activeChargerId
                ? null : () => widget.store.selectCharger(box.id),
              compact: true)),
          ])),
        const SizedBox(height: 10),
      ],
      if (widget.store.visibleChargers.isNotEmpty) ...[
        const SizedBox(height: 13),
        if (BlitzBuildConfig.blePilot)
          ConsumerRfidPanel(
            key: ValueKey(widget.store.activeChargerId),
            chargerId: widget.store.activeChargerId,
          )
        else ...[
          LiveRfidPanel(
            key: ValueKey('rfid-live-${widget.store.activeChargerId}'),
            store: widget.store,
            chargePointId: widget.store.activeChargerId,
          ),
          const SizedBox(height: 13),
          LiveOcppTools(
            key: ValueKey('ocpp-live-${widget.store.activeChargerId}'),
            store: widget.store,
            chargePointId: widget.store.activeChargerId,
          ),
        ],
      ],
    ],
  );

}
