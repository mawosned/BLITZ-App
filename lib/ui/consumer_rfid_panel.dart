import 'dart:async';

import 'package:flutter/material.dart';

import '../services/consumer_api.dart';
import 'brand.dart';

class ConsumerRfidPanel extends StatefulWidget {
  const ConsumerRfidPanel({super.key, required this.chargerId, this.api});

  final String chargerId;
  final ConsumerApi? api;

  @override
  State<ConsumerRfidPanel> createState() => _ConsumerRfidPanelState();
}

class _ConsumerRfidPanelState extends State<ConsumerRfidPanel> {
  late final _api = widget.api ?? ConsumerApi();
  final _label = TextEditingController();
  final _person = TextEditingController();

  List<Map<String, dynamic>> _cards = [];
  Timer? _pollTimer;
  String? _learnId;
  String? _error;
  bool _captured = false;
  bool _busy = false;

  String get _path => 'chargers/${Uri.encodeComponent(widget.chargerId)}/rfid';

  @override
  void initState() {
    super.initState();
    unawaited(_run(_refresh));
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _label.dispose();
    _person.dispose();
    final id = _learnId;
    if (id == null) {
      if (widget.api == null) _api.dispose();
    } else {
      unawaited(_cancel(id).whenComplete(() {
        if (widget.api == null) _api.dispose();
      }));
    }
    super.dispose();
  }

  Future<void> _run(Future<void> Function() task) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await task();
    } on ConsumerApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted)
        setState(() => _error = 'RFID-Karten sind gerade nicht erreichbar.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _refresh() async {
    final result = await _api.authorized('GET', _path);
    final items = (result['items'] as List).cast<Map<String, dynamic>>();
    if (mounted) setState(() => _cards = items);
  }

  Future<void> _start() async {
    final result = await _api.authorized('POST', '$_path/learn');
    final id = result['id'] as String;
    if (!mounted) return;
    setState(() {
      _learnId = id;
      _captured = false;
    });
    _schedulePoll(id);
  }

  String _learnPath(String id) => '$_path/learn/${Uri.encodeComponent(id)}';

  void _schedulePoll(String id) {
    _pollTimer = Timer(const Duration(seconds: 1), () => _poll(id));
  }

  Future<void> _poll(String id) async {
    try {
      final result = await _api.authorized('GET', _learnPath(id));
      if (!mounted || _learnId != id) return;
      switch (result['status']) {
        case 'waiting':
          _schedulePoll(id);
        case 'captured':
          setState(() => _captured = true);
        default:
          setState(() {
            _learnId = null;
            _error = 'Zeit abgelaufen. Starte das Anlernen erneut.';
          });
      }
    } catch (_) {
      if (mounted && _learnId == id) {
        setState(() => _error =
            'Kartenleser nicht erreichbar. Starte das Anlernen erneut.');
      }
    }
  }

  Future<void> _cancel(String id) async {
    try {
      await _api.authorized('POST', '${_learnPath(id)}/cancel');
    } catch (_) {
      // The server expires abandoned learn sessions.
    }
  }

  Future<void> _stop() async {
    final id = _learnId;
    if (id == null) return;
    _pollTimer?.cancel();
    setState(() {
      _learnId = null;
      _captured = false;
      _error = null;
    });
    await _cancel(id);
  }

  Future<void> _save() async {
    final id = _learnId;
    final label = _label.text.trim();
    if (id == null || !_captured || label.isEmpty) return;
    await _api.authorized('POST', _path, body: {
      'learnId': id,
      'label': label,
      if (_person.text.trim().isNotEmpty) 'person': _person.text.trim(),
    });
    if (!mounted) return;
    _label.clear();
    _person.clear();
    setState(() {
      _learnId = null;
      _captured = false;
    });
    await _refresh();
  }

  Future<void> _setEnabled(String id, bool enabled) async {
    await _api.authorized('PATCH', '$_path/${Uri.encodeComponent(id)}',
        body: {'enabled': enabled});
    await _refresh();
  }

  @override
  Widget build(BuildContext context) => BCard(
          child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Expanded(child: BHeading('RFID-Karten')),
            IconButton(
              tooltip: 'Karten aktualisieren',
              onPressed: _busy ? null : () => _run(_refresh),
              icon: const Icon(Icons.refresh),
            ),
          ]),
          if (_error != null) BNotice(_error!, warning: true),
          if (_busy) const LinearProgressIndicator(),
          if (_cards.isEmpty && !_busy && _error == null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 9),
              child: Text('Noch keine Karten gespeichert.'),
            ),
          for (final card in _cards)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(card['label']?.toString() ?? 'RFID-Karte'),
              subtitle: card['person'] is String
                  ? Text(card['person'] as String)
                  : null,
              value: card['enabled'] == true,
              onChanged: _busy
                  ? null
                  : (enabled) =>
                      _run(() => _setEnabled(card['id'] as String, enabled)),
            ),
          if (_learnId == null)
            BButton(
                label: 'Karte anlernen',
                icon: Icons.nfc,
                onPressed: _busy ? null : () => _run(_start))
          else ...[
            if (_captured) ...[
              const BNotice('Karte erkannt.'),
              TextField(
                  controller: _label,
                  maxLength: 80,
                  enabled: !_busy,
                  decoration: const InputDecoration(labelText: 'Kartenname'),
                  onChanged: (_) => setState(() {})),
              TextField(
                  controller: _person,
                  maxLength: 100,
                  enabled: !_busy,
                  decoration: const InputDecoration(
                      labelText: 'Nutzername (optional)')),
              BButton(
                  label: 'Karte speichern',
                  onPressed: _busy || _label.text.trim().isEmpty
                      ? null
                      : () => _run(_save)),
            ] else if (_error == null)
              const BNotice(
                  'Halte die Karte innerhalb von 60 Sekunden an die Wallbox.'),
            TextButton(
                onPressed: _busy ? null : () => _run(_stop),
                child: const Text('Abbrechen')),
          ],
        ],
      ));
}
