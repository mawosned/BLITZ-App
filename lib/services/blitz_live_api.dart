import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../config/build_config.dart';
import 'consumer_api.dart';

/// Staging only. Short-lived access tokens remain in RAM. A renewable,\n/// revocable-by-password-rotation credential persists in preferences.\n/// Browser preferences are not secure hardware storage; do not use this\n/// mechanism for production customer accounts.
class BlitzLiveApi {
  BlitzLiveApi({http.Client? client, ConsumerApi? consumer})
      : _client = client ?? http.Client(), _consumer = consumer ?? ConsumerApi();
  static const baseUrl = 'https://walectra-ocpp-staging.onrender.com';
  final http.Client _client;
  String? _token;
  String? _refreshToken;
  static const _refreshKey = 'blitz_staging_refresh_v1';

  final ConsumerApi _consumer;
  bool _consumerConnected = false;
  bool get connected => BlitzBuildConfig.blePilot ? _consumerConnected : _token != null;

  Future<Map<String, dynamic>> _consumerCommand(String id, String action,
      {int? amps}) async {
    final path = 'chargers/${Uri.encodeComponent(id)}';
    final capabilities = await _consumer.authorized('GET', '$path/capabilities');
    final feature = action == 'current-limit' ? 'smartCharging'
        : action == 'start' ? 'remoteStart' : 'remoteStop';
    if ((capabilities['features'] as Map?)?[feature] != true) {
      throw StateError('Diese Funktion ist für die Wallbox noch nicht verifiziert.');
    }
    var reply = await _consumer.authorized(
      amps == null ? 'POST' : 'PUT',
      amps == null ? '$path/commands/$action' : '$path/current-limit',
      body: amps == null ? null : {'amps': amps},
      operation: ConsumerApi.secret());
    final commandId = reply['id'];
    for (var i = 0; i < 10 && reply['status'] == 'pending'; i++) {
      await Future<void>.delayed(const Duration(seconds: 2));
      reply = await _consumer.authorized('GET', 'commands/$commandId');
    }
    if (reply['status'] == 'timeout' || reply['status'] == 'pending') {
      throw StateError('OCPP-Ergebnis offen. Vor erneutem Senden den Status prüfen.');
    }
    return {...reply, 'status': ['accepted', 'confirmed'].contains(reply['status'])
        ? 'Accepted' : reply['status']};
  }

  bool _fresh(dynamic value) {
    final at = DateTime.tryParse(value?.toString() ?? '');
    if (at == null) return false;
    final age = DateTime.now().difference(at).inMilliseconds;
    return age >= -30000 && age <= 120000;
  }

  Future<dynamic> _consumerGet(String path) async {
    if (path == '/chargers') {
      final result = await _consumer.authorized('GET', 'chargers');
      return (result['items'] as List).map((raw) {
        final m = raw as Map;
        return {'charge_point_id': m['id'], 'name': m['name'],
          'serial': m['serialNumber'], 'model': m['model'],
          'online': m['online'], 'status': m['status'],
          'max_amps': m['installationLimitA'], 'max_kw': (m['maxPowerW'] as num) / 1000,
          'firmware': m['firmware'], 'last_seen': m['lastCommunication']};
      }).toList();
    }
    if (path.startsWith('/sessions?')) {
      final items = <dynamic>[];
      int? offset = 0;
      for (var page = 0; page < 2 && offset != null; page++) {
        final result = await _consumer.authorized('GET',
          'sessions?status=completed&limit=100&offset=$offset');
        items.addAll(result['items'] as List);
        offset = (result['nextOffset'] as num?)?.toInt();
      }
      return {'items': items.map((raw) {
        final m = raw as Map;
        return {'status': m['status'], 'charge_point_id': m['chargerId'],
          'started_at': m['startedAt'], 'duration_seconds': m['durationSeconds'],
          'energy_kwh': (m['energyWh'] as num?)?.toDouble() == null
            ? null : (m['energyWh'] as num) / 1000,
          'user_name': m['person'], 'rfid_tag': m['cardLabel']};
      }).toList()};
    }
    if (path.endsWith('/live')) {
      final m = await _consumer.authorized('GET', path.substring(1));
      final currents = <String, double>{};
      if (m['online'] == true && _fresh(m['currentsMeasuredAt'])) {
        for (final phase in ['L1', 'L2', 'L3']) {
          final value = m['current${phase}A'];
          if (value is num) currents[phase] = value.toDouble();
        }
      }
      final running = m['online'] == true && m['transactionId'] != null;
      return {'online': m['online'], 'status': m['status'],
        'session_energy_kwh': running && m['stale'] == false && m['sessionEnergyWh'] is num
            ? (m['sessionEnergyWh'] as num) / 1000 : null,
        'duration_seconds': running ? m['durationSeconds'] : null,
        'ocpp_transaction_open': m['transactionId'] != null,
        'measured_power_kw': m['online'] == true && _fresh(m['powerMeasuredAt'])
          && m['powerW'] is num ? (m['powerW'] as num) / 1000 : null,
        'measured_current_a': currents.isEmpty ? null :
          currents.values.reduce((a,b) => a > b ? a : b),
        'observed_active_phases': currents.length == 3 ? m['activePhases'] : null,
        'measured_phase_currents_a': currents};
    }
    throw StateError('Consumer-Funktion noch nicht angebunden.');
  }

  Future<void> _acceptSession(Map<String, dynamic> data) async {
    if (data['mode'] != 'read-only' || data['access_token'] is! String ||
        data['refresh_token'] is! String) {
      throw StateError('Server liefert keine gültige Sitzung.');
    }
    _token = data['access_token'] as String;
    _refreshToken = data['refresh_token'] as String;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_refreshKey, _refreshToken!);
  }

  Future<bool> restoreSession() async {
    if (BlitzBuildConfig.blePilot) {
      _consumerConnected = await _consumer.session() != null;
      return _consumerConnected;
    }
    final preferences = await SharedPreferences.getInstance();
    _refreshToken = preferences.getString(_refreshKey);
    if (_refreshToken == null || _refreshToken!.isEmpty) return false;
    try {
      await _renewSession();
      return true;
    } catch (_) {
      // An expired/revoked token is cleared by _renewSession. Transient
      // network failures leave the stored credential for a future retry.
      return false;
    }
  }

  Future<void> _renewSession() async {
    final saved = _refreshToken;
    if (saved == null) throw StateError('Keine gespeicherte Anmeldung.');
    final response = await _client.post(Uri.parse('$baseUrl/app/v1/session/refresh'),
      headers: const {'Content-Type': 'application/json'},
      body: jsonEncode({'refresh_token': saved}))
      .timeout(const Duration(seconds: 25));
    if (response.statusCode == 401 || response.statusCode == 422) {
      await disconnect();
      throw StateError('Gespeicherte Anmeldung abgelaufen.');
    }
    if (response.statusCode != 200) throw StateError(_error(response));
    await _acceptSession(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<http.Response> _authorized(
      Future<http.Response> Function(String token) send) async {
    var token = _token;
    if (token == null && _refreshToken != null) {
      await _renewSession();
      token = _token;
    }
    if (token == null) throw StateError('Bitte einmal am Testserver anmelden.');
    var response = await send(token);
    if (response.statusCode == 401 && _refreshToken != null) {
      await _renewSession();
      response = await send(_token!);
    }
    if (response.statusCode == 401) _token = null;
    return response;
  }

  Future<void> login(String password) async {
    if (BlitzBuildConfig.blePilot) {
      throw StateError('Bitte Wallbox über die BLiTZ-Einrichtung aktivieren.');
    }
    final response = await _client.post(Uri.parse('$baseUrl/app/v1/login'),
      headers: const {'Content-Type': 'application/json'},
      body: jsonEncode({'password': password})).timeout(const Duration(seconds: 25));
    if (response.statusCode != 200) {
      throw StateError(_error(response));
    }
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    await _acceptSession(data);
  }

  Future<Map<String,dynamic>> command(String chargePointId, bool stop) async {
    if (BlitzBuildConfig.demoOnly || !BlitzBuildConfig.liveControlsEnabled) {
      throw StateError('Fernsteuerung ist in diesem Test-Build deaktiviert.');
    }
    if (BlitzBuildConfig.blePilot) return _consumerCommand(chargePointId, stop ? 'stop' : 'start');
    final action = stop ? 'remote-stop' : 'remote-start';
    final uri = Uri.parse('$baseUrl/app/v1/chargers/${Uri.encodeComponent(chargePointId)}/$action');
    final response = await _authorized((token) => _client.post(uri,
      headers: {'Authorization':'Bearer $token'})
      .timeout(const Duration(seconds: 38)));
    if (response.statusCode != 200) {
      if (response.statusCode == 401) _token = null;
      throw StateError(_error(response));
    }
    final data = jsonDecode(response.body) as Map<String,dynamic>;
    // OCPP Accepted is NOT evidence the transaction has changed.
    return data;
  }

  /// Operator-scoped OCPP SetChargingProfile while a transaction is open.
  Future<Map<String, dynamic>> setCurrentLimit(String chargePointId, int amps) async {
    if (BlitzBuildConfig.demoOnly || !BlitzBuildConfig.liveControlsEnabled) {
      throw StateError('Dieser Build unterstützt keine Live-Steuerung.');
    }
    if (BlitzBuildConfig.blePilot) return _consumerCommand(chargePointId, 'current-limit', amps: amps);
    if (amps < 6 || amps > 16) {
      throw RangeError.range(amps, 6, 16, 'amps');
    }
    final uri = Uri.parse('$baseUrl/app/v1/chargers/'
      '${Uri.encodeComponent(chargePointId)}/current-limit');
    final response = await _authorized((token) => _client.post(uri,
      headers: {'Authorization': 'Bearer $token',
        'Content-Type': 'application/json'},
      body: jsonEncode({'current_a': amps}),
    ).timeout(const Duration(seconds: 38)));
    if (response.statusCode != 200) {
      if (response.statusCode == 401) _token = null;
      throw StateError(_error(response));
    }
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  Future<dynamic> get(String path) async {
    if (BlitzBuildConfig.blePilot) return _consumerGet(path);
    final response = await _authorized((token) =>
      _client.get(Uri.parse('$baseUrl/app/v1$path'),
        headers: {'Authorization': 'Bearer $token'})
        .timeout(const Duration(seconds: 25)));
    if (response.statusCode != 200) {
      if (response.statusCode == 401) _token = null;
      throw StateError(_error(response));
    }
    return jsonDecode(response.body);
  }

  /// Operator-authenticated app mutations; backend validates tenant/CP again.
  Future<dynamic> operatorMutation(String path,
      Map<String, dynamic> body, {bool patch = false}) async {
    if (BlitzBuildConfig.demoOnly || !BlitzBuildConfig.liveControlsEnabled) {
      throw StateError('Im Demo-/Lesemodus nicht verfügbar.');
    }
    if (BlitzBuildConfig.blePilot) {
      throw StateError('Diese Consumer-Funktion ist noch nicht angebunden.');
    }
    final uri = Uri.parse('$baseUrl/app/v1$path');
    final response = await _authorized((token) {
      final headers = {'Authorization': 'Bearer $token',
        'Content-Type': 'application/json'};
      return (patch
        ? _client.patch(uri, headers: headers, body: jsonEncode(body))
        : _client.post(uri, headers: headers, body: jsonEncode(body))
      ).timeout(const Duration(seconds: 25));
    });
    if (response.statusCode < 200 || response.statusCode >= 300) {
      if (response.statusCode == 401) _token = null;
      throw StateError(_error(response));
    }
    return jsonDecode(response.body);
  }

  String _error(http.Response response) {
    if (response.statusCode == 401) return 'Anmeldung ungültig oder abgelaufen.';
    if (response.statusCode == 429) return 'Zu viele Anmeldeversuche. Später erneut versuchen.';
    if (response.statusCode == 503) return 'Serversteuerung oder geprüfte Stromgrenze ist noch nicht konfiguriert.';
    if (response.statusCode == 422) return 'Gewünschter Ladestrom überschreitet die erlaubte Stromgrenze oder ist ungültig.';
    if (response.statusCode == 403) return 'Keine Steuerungsberechtigung für diese Wallbox.';
    if (response.statusCode == 409) return 'Befehl aktuell nicht möglich – Status der Wallbox prüfen.';
    if (response.statusCode == 502) return 'Keine gültige OCPP-Antwort der Wallbox.';
    return 'Serverfehler (HTTP ${response.statusCode}).';
  }

  Future<void> disconnect() async {
    if (BlitzBuildConfig.blePilot) {
      await _consumer.logout();
      _consumerConnected = false;
      return;
    }
    _token = null;
    _refreshToken = null;
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(_refreshKey);
  }
  void dispose() { _client.close(); _consumer.dispose(); }
}
