import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/build_config.dart';

/// Staging only. Access token is kept in RAM, never localStorage or source.
class BlitzLiveApi {
  BlitzLiveApi({http.Client? client}) : _client = client ?? http.Client();
  static const baseUrl = 'https://walectra-ocpp-staging.onrender.com';
  final http.Client _client;
  String? _token;

  bool get connected => _token != null;

  Future<void> login(String password) async {
    final response = await _client.post(Uri.parse('$baseUrl/app/v1/login'),
      headers: const {'Content-Type': 'application/json'},
      body: jsonEncode({'password': password})).timeout(const Duration(seconds: 25));
    if (response.statusCode != 200) {
      throw StateError(_error(response));
    }
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    if (data['mode'] != 'read-only' || data['access_token'] is! String) {
      throw StateError('Server meldet kein freigegebenes Lesekonto.');
    }
    _token = data['access_token'] as String;
  }

  Future<Map<String,dynamic>> command(String chargePointId, bool stop) async {
    if (BlitzBuildConfig.demoOnly || !BlitzBuildConfig.liveControlsEnabled) {
      throw StateError('Fernsteuerung ist in diesem Test-Build deaktiviert.');
    }
    final token = _token;
    if (token == null) {
      throw StateError('Bitte einmal am Testserver anmelden.');
    }
    final action = stop ? 'remote-stop' : 'remote-start';
    final uri = Uri.parse('$baseUrl/app/v1/chargers/${Uri.encodeComponent(chargePointId)}/$action');
    final response = await _client.post(uri,
      headers: {'Authorization':'Bearer $token'})
      .timeout(const Duration(seconds: 38));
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
    if (amps < 6 || amps > 16) {
      throw RangeError.range(amps, 6, 16, 'amps');
    }
    final token = _token;
    if (token == null) throw StateError('Bitte am Testserver anmelden.');
    final uri = Uri.parse('$baseUrl/app/v1/chargers/'
      '${Uri.encodeComponent(chargePointId)}/current-limit');
    final response = await _client.post(uri,
      headers: {'Authorization': 'Bearer $token',
        'Content-Type': 'application/json'},
      body: jsonEncode({'current_a': amps}),
    ).timeout(const Duration(seconds: 38));
    if (response.statusCode != 200) {
      if (response.statusCode == 401) _token = null;
      throw StateError(_error(response));
    }
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  Future<dynamic> get(String path) async {
    final token = _token;
    if (token == null) throw StateError('Bitte zuerst am Testserver anmelden.');
    final response = await _client.get(Uri.parse('$baseUrl/app/v1$path'),
      headers: {'Authorization': 'Bearer $token'})
      .timeout(const Duration(seconds: 25));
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
    final token = _token;
    if (token == null) throw StateError('Bitte am Testserver anmelden.');
    final uri = Uri.parse('$baseUrl/app/v1$path');
    final headers = {'Authorization': 'Bearer $token',
      'Content-Type': 'application/json'};
    final response = await (patch
      ? _client.patch(uri, headers: headers, body: jsonEncode(body))
      : _client.post(uri, headers: headers, body: jsonEncode(body))
    ).timeout(const Duration(seconds: 25));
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

  void disconnect() { _token = null; }
  void dispose() { _client.close(); }
}
