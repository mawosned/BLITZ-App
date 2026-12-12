import 'ble/flosa_ble_client.dart';
import 'ble/flosa_protocol.dart';
import 'consumer_api.dart';

/// Only ChargeVisor can confirm that this provisioning attempt booted.
class Commissioning {
  Commissioning(this.api, {this.interval = const Duration(seconds: 2)});
  final ConsumerApi api;
  final Duration interval;

  Future<Map<String, dynamic>?> connect({
    required String serial,
    required Future<String> Function()? register,
    required Future<bool> Function(OcppBleConfig) matches,
    required Future<void> Function(OcppBleConfig) write,
    required bool Function() active,
    required void Function(String) report,
  }) async {
    final proof = await api.commissioningProof(serial);
    if (!active()) return null;
    final previous = await api.pendingId(serial);
    if (previous != null) {
      Map<String, dynamic>? state;
      try {
        state = await api.status(previous, proof);
      } on ConsumerApiException catch (e) {
        if (e.status != 410 && e.status != 404) rethrow;
      }
      if (!active()) return null;
      if (state != null && _verified(state)) return api.complete(previous, proof);
    }
    if (!active()) return null;
    if (register == null) {
      report(
        previous == null
            ? 'Noch keine Einrichtung auf diesem Gerät gestartet.'
            : 'Keine bestätigte Anmeldung. Automatisch verbinden zum Fortsetzen.',
      );
      return null;
    }
    final saved = await api.registration(serial);
    if (!active()) return null;
    final activation = saved ?? await register();
    if (!active()) return null;
    if (!RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(activation)) {
      report('Registrierung nicht bestätigt.');
      return null;
    }
    if (saved == null) await api.saveRegistration(serial, activation);
    if (!active()) return null;
    report('OCPP-Zugangsdaten von ChargeVisor abrufen …');
    final Map<String, dynamic> plan;
    try {
      plan = await api.start(serial, activation, proof);
    } on ConsumerApiException catch (e) {
      if (e.code == 'POSSESSION_REQUIRED') await api.clearRegistration(serial);
      rethrow;
    }
    if (!active()) return null;
    final id = plan['provisioningId'] as String;
    final data = plan['ocpp'] as Map<String, dynamic>;
    if (plan['serialNumber'] != serial ||
        data['wss'] != true ||
        data['path'] is! String ||
        !(data['path'] as String).endsWith('/${data['username']}')) {
      throw const BlePilotException(
        'Seriennummer oder sicheres OCPP-Ziel stimmt nicht. Übertragung gestoppt.',
      );
    }
    final config = OcppBleConfig(
      host: data['host'] as String,
      port: data['port'] as int,
      path: data['path'] as String,
      user: data['username'] as String,
      password: data['password'] as String,
    );
    await api.rememberId(serial, id);
    final state = await api.status(id, proof);
    if (!active()) return null;
    if (_verified(state)) return api.complete(id, proof);
    if (state['status'] != 'awaiting_connection') {
      throw const BlePilotException(
        'ChargeVisor erwartet keine Verbindung. Einrichtung prüfen.',
      );
    }
    report('OCPP-Einstellungen der Wallbox prüfen …');
    final same = await matches(config);
    if (!active()) return null;
    String detail = 'OCPP-Einstellungen stimmen überein.';
    if (!same) {
      report('OCPP-Einstellungen per Bluetooth übertragen …');
      try {
        await write(config);
        if (!active()) return null;
        if (!await matches(config)) {
          detail = 'OCPP-Daten nicht vollständig bestätigt.';
        }
      } on BlePilotException catch (e) {
        // A reboot can interrupt either BLE exchange. Never retry a write here.
        detail = e.message;
      }
    }
    if (!active()) return null;
    report('$detail Warte auf die Anmeldung bei ChargeVisor …');
    for (var attempt = 0; attempt < 30; attempt++) {
      await Future<void>.delayed(interval);
      if (!active()) return null;
      final current = await api.status(id, proof);
      if (!active()) return null;
      if (_verified(current)) return api.complete(id, proof);
      if (current['status'] != 'awaiting_connection') break;
    }
    report(
      '$detail Noch keine OCPP-Anmeldung. WLAN in der FRITZ!Box prüfen und den Verbindungsstatus erneut abrufen.',
    );
    return null;
  }

  static bool _verified(Map<String, dynamic> state) =>
      const ['boot_verified', 'completed'].contains(state['status']);
}
