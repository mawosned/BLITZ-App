import 'package:flutter/material.dart';
import '../models/demo_store.dart';
import '../config/build_config.dart';
import 'brand.dart';

/// Live RFID users/cards are sourced only from the authenticated OCPP backend.
/// The demo RFID list never becomes a production authorization source.
class LiveRfidPanel extends StatefulWidget {
  const LiveRfidPanel({super.key, required this.store, required this.chargePointId});
  final BlitzDemoStore store;
  final String chargePointId;

  @override
  State<LiveRfidPanel> createState() => _LiveRfidPanelState();
}

class _LiveRfidPanelState extends State<LiveRfidPanel> {
  List<Map<String, dynamic>> users = [];
  List<Map<String, dynamic>> assigned = [];
  List<Map<String, dynamic>> pending = [];
  bool loading = false;
  bool writing = false;
  String? error;

  String get cpPath =>
      '/chargers/${Uri.encodeComponent(widget.chargePointId)}';

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void didUpdateWidget(covariant LiveRfidPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.chargePointId != widget.chargePointId) _refresh();
  }

  Future<void> _refresh() async {
    if (!widget.store.liveMode) return;
    setState(() { loading = true; error = null; });
    try {
      final fetchedUsers = await widget.store.liveApi.get('/users') as List<dynamic>;
      final cards = await widget.store.liveApi.get('$cpPath/rfid')
          as Map<String, dynamic>;
      if (!mounted) return;
      setState(() {
        users = fetchedUsers.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        assigned = ((cards['assigned'] as List<dynamic>?) ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map)).toList();
        pending = ((cards['pending'] as List<dynamic>?) ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map)).toList();
      });
    } catch (e) {
      if (mounted) setState(() { error = e.toString().replaceFirst('Bad state: ', ''); });
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _write(Future<void> Function() task) async {
    if (writing) return;
    setState(() => writing = true);
    try {
      await task();
      await _refresh();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(e.toString().replaceFirst('Bad state: ', ''))));
      }
    } finally {
      if (mounted) setState(() => writing = false);
    }
  }

  Future<void> _addUser() async {
    final field = TextEditingController();
    final name = await showDialog<String>(context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nutzer anlegen'),
        content: TextField(controller: field, maxLength: 200,
          decoration: const InputDecoration(labelText: 'Name')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx),
            child: const Text('Abbrechen')),
          FilledButton(onPressed: () => Navigator.pop(ctx, field.text.trim()),
            child: const Text('Anlegen')),
        ]));
    field.dispose();
    if (name == null || name.isEmpty || !mounted) return;
    await _write(() async {
      await widget.store.liveApi.operatorMutation(
        '/users', {'display_name': name});
    });
  }

  Future<void> _assign(Map<String, dynamic> scan) async {
    final options = users.where((u) => u['enabled'] == true).toList();
    if (options.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Bitte zuerst einen Nutzer anlegen.')));
      return;
    }
    int? selectedId = (options.first['user_id'] as num).toInt();
    final selected = await showDialog<int>(context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setLocal) =>
        AlertDialog(
          title: const Text('RFID-Karte zuordnen'),
          content: Column(mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Karte: ${scan['masked_tag']}'),
            const SizedBox(height: 12),
            DropdownButton<int>(
              isExpanded: true,
              value: selectedId,
              items: [
                for (final user in options)
                  DropdownMenuItem<int>(
                    value: (user['user_id'] as num).toInt(),
                    child: Text(user['display_name']?.toString() ?? 'Nutzer'),
                  ),
              ],
              onChanged: (value) => setLocal(() => selectedId = value),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx),
              child: const Text('Abbrechen')),
            FilledButton(
              onPressed: selectedId == null ? null
                : () => Navigator.pop(ctx, selectedId),
              child: const Text('Zuordnen')),
          ],
        )));
    if (selected == null || !mounted) return;
    await _write(() async {
      await widget.store.liveApi.operatorMutation(
        '$cpPath/rfid/assign', {
          'event_id': scan['event_id'],
          'user_id': selected,
        });
    });
  }

  Future<void> _setAccess(Map<String, dynamic> card, bool enabled) async {
    final assignmentId = (card['assignment_id'] as num).toInt();
    await _write(() async {
      await widget.store.liveApi.operatorMutation(
        '$cpPath/rfid/$assignmentId/access',
        {'enabled': enabled}, patch: true);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!BlitzBuildConfig.liveControlsEnabled) {
      return const BNotice('RFID-Verwaltung nur im Live-Steuerungsbuild.');
    }
    return BCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          const Expanded(child: Text('RFID & Nutzer (LIVE)',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800))),
          IconButton(onPressed: loading || writing ? null : _refresh,
            icon: const Icon(Icons.refresh_outlined), tooltip: 'RFID aktualisieren'),
          TextButton.icon(onPressed: writing ? null : _addUser,
            icon: const Icon(Icons.person_add_alt_outlined, size: 17),
            label: const Text('Nutzer')),
        ]),
        Text(widget.chargePointId, style: TextStyle(fontSize: 10,
          color: BlitzStyle.muted(context))),
        if (loading) const LinearProgressIndicator(),
        if (error != null) Padding(padding: const EdgeInsets.only(top: 8),
          child: BNotice(error!, warning: true)),
        const SizedBox(height: 11),
        Text('Zugeordnete Karten', style: TextStyle(fontSize: 11,
          color: BlitzStyle.foreground(context), fontWeight: FontWeight.w700)),
        if (assigned.isEmpty)
          const Padding(padding: EdgeInsets.symmetric(vertical: 10),
            child: Text('Noch keine zugeordneten RFID-Karten')),
        for (final card in assigned) ...[
          Row(children: [
            const Icon(Icons.credit_card, color: BlitzStyle.mint, size: 18),
            const SizedBox(width: 8),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(card['display_name']?.toString() ?? 'Nutzer',
                  style: const TextStyle(fontSize: 11,
                    fontWeight: FontWeight.w700)),
                Text(card['masked_tag']?.toString() ?? '****',
                  style: TextStyle(fontSize: 10, color: BlitzStyle.muted(context))),
              ])),
            Switch(
              value: card['enabled'] == true,
              onChanged: writing ? null : (on) => _setAccess(card, on),
              activeThumbColor: BlitzStyle.mint,
            ),
          ]),
          Divider(height: 8, color: BlitzStyle.line(context)),
        ],
        const SizedBox(height: 11),
        Text('Neue RFID-Scans (24 Stunden)',
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700,
            color: BlitzStyle.foreground(context))),
        if (pending.isEmpty)
          const Padding(padding: EdgeInsets.symmetric(vertical: 9),
            child: Text('Keine neuen unbekannten Karten')),
        for (final scan in pending)
          Row(children: [
            const Icon(Icons.nfc, size: 18, color: BlitzStyle.mint),
            const SizedBox(width: 8),
            Expanded(child: Text(scan['masked_tag']?.toString() ?? '****',
              style: const TextStyle(fontSize: 11))),
            TextButton(onPressed: writing ? null : () => _assign(scan),
              child: const Text('Zuordnen')),
          ]),
        const SizedBox(height: 9),
        Text('Neue Karte an der Wallbox scannen, dann hier einem Nutzer '
          'zuordnen. Zugriffe werden direkt im Backend gespeichert.',
          style: TextStyle(fontSize: 10, color: BlitzStyle.muted(context))),
      ],
    ));
  }
}
