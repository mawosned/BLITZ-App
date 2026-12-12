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
    if (previous != null) {
      Map<String, dynamic>? state;
      try {
        trace?.call(OcppStep.status);
        state = await api.status(previous, proof);
      } on ConsumerApiException catch (e) {
        if (e.status != 410 && e.status != 404) rethrow;
      }
      if (!active()) return null;
      if (state != null && _verified(state)) return finish(previous);
    }
    if (!active()) return null;
    if (deviceKey == null) {
      trace?.call(OcppStep.pending);
      report(
        previous == null
            ? 'Noch keine Einrichtung auf diesem Gerät gestartet.'
            : 'Keine bestätigte Anmeldung. Automatisch verbinden zum Fortsetzen.',
      );
      return null;
    }
    if (deviceKey.isEmpty) throw const BlePilotException('Gerätezugang fehlt.');
    report('Wallbox registrieren und OCPP-Zugangsdaten abrufen …');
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
          'Ungültige ChargeVisor-Antwort. Keine Übertragung.');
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
          'ChargeVisor-Pfad passt nicht zur Geräte-ID. Keine Übertragung.');
    } on ArgumentError {
      throw const BlePilotException(
          'OCPP-Daten außerhalb der Flosa-Grenzen. Keine Übertragung.');
    }
    trace?.call(OcppStep.ready);
    await api.rememberId(serial, id);
    final state = await api.status(id, proof);
    if (!active()) return null;
    if (_verified(state)) return finish(id);
    if (state['status'] != 'awaiting_connection') {
      throw const BlePilotException(
        'ChargeVisor erwartet keine Verbindung. Einrichtung prüfen.',
      );
    }
    report('OCPP-Einstellungen der Wallbox prüfen …');
    final same = await matches(config);
    if (!active()) return null;
    String detail = 'OCPP-Einstellungen stimmen überein.';
    if (same) {
      trace?.call(OcppStep.skip);
    } else {
      report('OCPP-Einstellungen per Bluetooth übertragen …');
      var readBack = true;
      String? unexpected;
      try {
        await write(config);
      } on BleUnexpectedReplyException catch (e) {
        unexpected = 'CMD ${e.received} statt ${e.expected}.';
      } on BlePilotException catch (e) {
        // A transport failure can mean a reboot. Only poll the server now.
        readBack = false;
        detail = e.message;
      }
      if (!active()) return null;
      if (readBack) {
        trace?.call(OcppStep.readback);
        report('Gespeicherte OCPP-Einstellungen prüfen …');
        try {
          if (!await matches(config)) {
            detail = 'OCPP-Daten nicht vollständig bestätigt.';
          }
        } on BlePilotException {
          detail = 'OCPP-Daten konnten nicht erneut gelesen werden.';
        }
        if (unexpected != null) detail = '$unexpected $detail';
      }
    }
    if (!active()) return null;
    trace?.call(OcppStep.waiting);
    report('$detail Warte auf die Anmeldung bei ChargeVisor …');
    for (var attempt = 0; attempt < 30; attempt++) {
      await Future<void>.delayed(interval);
      if (!active()) return null;
      final current = await api.status(id, proof);
      if (!active()) return null;
      if (_verified(current)) return finish(id);
      if (current['status'] != 'awaiting_connection') break;
    }
    trace?.call(OcppStep.pending);
    report(
      '$detail Noch keine OCPP-Anmeldung. WLAN in der FRITZ!Box prüfen und den Verbindungsstatus erneut abrufen.',
    );
    return null;
  }

  static bool _verified(Map<String, dynamic> state) =>
      const ['boot_verified', 'completed'].contains(state['status']);
}
