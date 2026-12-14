import 'ble/flosa_ble_client.dart';
import 'ble/flosa_protocol.dart';
import 'consumer_api.dart';

/// Only ChargeVisor can confirm that this provisioning attempt booted.
class Commissioning {
  Commissioning(this.api, {this.interval = const Duration(seconds: 2)});
  final ConsumerApi api;
  final Duration interval;

  Future<Map<String, dynamic>?> connect({
    void Function(OcppStep)? trace,
    required String serial,
    required String? deviceKey,
    required Future<bool> Function(OcppBleConfig) matches,
    required Future<void> Function(OcppBleConfig) write,
    required bool Function() active,
    required void Function(String) report,
  }) async {
    final proof = await api.commissioningProof(serial);
    Future<Map<String, dynamic>> finish(String id) async {
      trace?.call(OcppStep.boot);
      final result = await api.complete(id, proof);
      if (result['status'] == 'completed') trace?.call(OcppStep.complete);
      return result;
    }

    if (!active()) return null;
    final previous = await api.pendingId(serial);
    bool expired = false;
    if (previous != null) {
      Map<String, dynamic>? state;
      try {
        trace?.call(OcppStep.status);
        state = await api.status(previous, proof);
      } on ConsumerApiException catch (e) {
        if (e.status != 410 && e.status != 404) rethrow;
        expired = true;
      }
      if (!active()) return null;
      if (state != null && _verified(state)) return finish(previous);
    }
    if (!active()) return null;
    if (deviceKey == null) {
      trace?.call(OcppStep.pending);
      report(expired
        ? 'Einrichtung abgelaufen. Wähle erneut „Wallbox verbinden“.'
        : 'Die Wallbox hat sich noch nicht angemeldet.');
      return null;
    }
    if (deviceKey.isEmpty) throw const BlePilotException('Gerätezugang fehlt.');
    report('Wallbox wird eingerichtet …');
    trace?.call(OcppStep.start);
    final plan = await api.start(serial, deviceKey, proof);
    if (!active()) return null;
    final id = plan['provisioningId'];
    final data = plan['ocpp'];
    if (plan['serialNumber'] != serial ||
        id is! String ||
        id.isEmpty ||
        data is! Map<String, dynamic> ||
        data['wss'] != true ||
        data['host'] is! String ||
        data['port'] is! int ||
        data['path'] is! String ||
        data['username'] is! String ||
        data['password'] is! String) {
      throw const BlePilotException(
          'Die Einrichtung konnte nicht gestartet werden.');
    }
    final OcppBleConfig config;
    try {
      final user = data['username'] as String;
      config = OcppBleConfig(
        host: data['host'] as String,
        port: data['port'] as int,
        path: OcppBleConfig.chargeVisorBase(data['path'] as String, user),
        user: user,
        password: data['password'] as String,
      );
    } on FormatException {
      throw const BlePilotException(
          'Die Einrichtung konnte nicht gestartet werden.');
    } on ArgumentError {
      throw const BlePilotException(
          'Die Wallbox kann diese Einstellungen nicht übernehmen.');
    }
    trace?.call(OcppStep.ready);
    await api.rememberId(serial, id);
    final state = await api.status(id, proof);
    if (!active()) return null;
    if (_verified(state)) return finish(id);
    if (state['status'] != 'awaiting_connection') {
      throw const BlePilotException(
        'Die Einrichtung konnte nicht fortgesetzt werden.',
      );
    }
    final same = await matches(config);
    if (!active()) return null;
    if (same) {
      trace?.call(OcppStep.skip);
    } else {
      report('Einstellungen werden übertragen …');
      var readBack = true;
      try {
        await write(config);
      } on BleUnexpectedReplyException {
        // Check the settings even when the device did not acknowledge the write.
      } on BlePilotException {
        // A transport failure can mean a reboot. Only poll the server now.
        readBack = false;
      }
      if (!active()) return null;
      if (readBack) {
        trace?.call(OcppStep.readback);
        try {
          await matches(config);
        } on BlePilotException {
          // A successful connection can still confirm the write.
        }
      }
    }
    if (!active()) return null;
    trace?.call(OcppStep.waiting);
    report('Warte auf die Verbindung zur Wallbox …');
    for (var attempt = 0; attempt < 30; attempt++) {
      await Future<void>.delayed(interval);
      if (!active()) return null;
      final current = await api.status(id, proof);
      if (!active()) return null;
      if (_verified(current)) return finish(id);
      if (current['status'] != 'awaiting_connection') break;
    }
    trace?.call(OcppStep.pending);
    report('Die Wallbox ist noch nicht online. Prüfe ihr WLAN oder LAN.');
    return null;
  }

  static bool _verified(Map<String, dynamic> state) =>
      const ['boot_verified', 'completed'].contains(state['status']);
}
