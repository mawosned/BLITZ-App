import 'dart:convert';
import 'package:flutter/material.dart';
import '../models/demo_store.dart';
import '../config/build_config.dart';
import 'brand.dart';

/// Exposes precisely the existing allowlisted OCPP operator functions.
/// No raw tenant X-API-Key or arbitrary OCPP action name is accepted.
class LiveOcppTools extends StatefulWidget {
  const LiveOcppTools({super.key, required this.store,
    required this.chargePointId});
  final BlitzDemoStore store;
  final String chargePointId;

  @override
  State<LiveOcppTools> createState() => _LiveOcppToolsState();
}

class _LiveOcppToolsState extends State<LiveOcppTools> {
  bool busy = false;
  String? result;
  int defaultAmps = 16;

  String get route => '/chargers/${Uri.encodeComponent(widget.chargePointId)}/ops';

  Future<bool> _confirm(String title, String description) async {
    return await showDialog<bool>(context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(description),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Abbrechen')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Ausführen')),
        ],
      )) ?? false;
  }

  Future<void> _act(String label, Future<dynamic> Function() operation,
      {bool confirm = false}) async {
    if (busy || !widget.store.liveMode) return;
    if (confirm) {
      final accepted = await _confirm(label,
        'OCPP-Befehl für ${widget.chargePointId}. '
        'Der Ladevorgang beziehungsweise die Netzwerkverbindung kann unterbrochen werden.');
      if (!accepted || !mounted) return;
    }
    setState(() { busy = true; result = '$label wird ausgeführt…'; });
    try {
      final response = await operation();
      if (!mounted) return;
      const encoder = JsonEncoder.withIndent('  ');
      setState(() {
        result = '$label\n${encoder.convert(response)}';
      });
      await widget.store.refreshLive();
    } catch (e) {
      if (mounted) setState(() =>
        result = '$label: ${e.toString().replaceFirst('Bad state: ', '')}');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _trigger(String message) async {
    await _act('TriggerMessage: $message',
      () => widget.store.liveApi.operatorMutation(
        '$route/trigger', {'message': message}));
  }

  Widget _action(String label, VoidCallback onPressed) {
    return OutlinedButton(
      onPressed: busy ? null : onPressed,
      child: Text(label, textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 10)),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.store.liveMode || !BlitzBuildConfig.liveControlsEnabled) {
      return const SizedBox.shrink();
    }
    return BCard(child: ExpansionTile(
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 8),
      title: const Text('OCPP Diagnose & Steuerung',
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
      subtitle: Text('Trigger, Reset, Konfiguration und Standard-Ladestrom',
        style: TextStyle(fontSize: 10, color: BlitzStyle.muted(context))),
      children: [
        const Align(alignment: Alignment.centerLeft, child: Text(
          'Status & Messwerte anfordern',
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700))),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 4, children: [
          _action('Status', () => _trigger('StatusNotification')),
          _action('MeterValues', () => _trigger('MeterValues')),
          _action('Heartbeat', () => _trigger('Heartbeat')),
          _action('BootNotification', () => _trigger('BootNotification')),
        ]),
        const SizedBox(height: 13),
        const Align(alignment: Alignment.centerLeft, child: Text(
          'OCPP-Abfragen',
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700))),
        Wrap(spacing: 6, runSpacing: 4, children: [
          _action('Messkonfiguration', () => _act('GetConfiguration (Meter)',
            () => widget.store.liveApi.get('$route/configuration?kind=meter'))),
          _action('Gerätekonfiguration', () => _act('GetConfiguration (Gerät)',
            () => widget.store.liveApi.get('$route/configuration?kind=identity'))),
          _action('Ladeprofil lesen', () => _act('GetCompositeSchedule',
            () => widget.store.liveApi.get('$route/schedule'))),
        ]),
        const SizedBox(height: 13),
        const Align(alignment: Alignment.centerLeft, child: Text(
          'Standard-Stromgrenze für neue Ladevorgänge',
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700))),
        Row(children: [
          Expanded(child: Slider(
            min: 6, max: 16, divisions: 10, value: defaultAmps.toDouble(),
            onChanged: busy ? null
              : (v) => setState(() => defaultAmps = v.round()),
          )),
          SizedBox(width: 42,
            child: Text('$defaultAmps A',
              style: const TextStyle(fontWeight: FontWeight.w700))),
        ]),
        Wrap(spacing: 6, runSpacing: 4, children: [
          _action('Standard setzen', () => _act('TxDefaultProfile $defaultAmps A',
            () => widget.store.liveApi.operatorMutation(
              '$route/default-current', {'current_a': defaultAmps}))),
          _action('Standard entfernen', () => _act('ClearChargingProfile',
            () => widget.store.liveApi.operatorMutation(
              '$route/clear-default-current', {}))),
        ]),
        const SizedBox(height: 13),
        const Align(alignment: Alignment.centerLeft, child: Text(
          'Wallbox zurücksetzen',
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700))),
        Wrap(spacing: 6, runSpacing: 4, children: [
          _action('Soft Reset', () => _act('Soft Reset',
            () => widget.store.liveApi.operatorMutation(
              '$route/reset', {'reset_type': 'Soft'}), confirm: true)),
          _action('Hard Reset', () => _act('Hard Reset',
            () => widget.store.liveApi.operatorMutation(
              '$route/reset', {'reset_type': 'Hard'}), confirm: true)),
        ]),
        if (busy) const LinearProgressIndicator(),
        if (result != null) ...[
          const SizedBox(height: 11),
          Container(
            constraints: const BoxConstraints(maxHeight: 210),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: BlitzStyle.panel2(context),
              borderRadius: BorderRadius.circular(12)),
            width: double.infinity,
            child: SingleChildScrollView(child: SelectableText(result!,
              style: TextStyle(fontSize: 10, color: BlitzStyle.foreground(context)))),
          ),
        ],
      ],
    ));
  }
}
