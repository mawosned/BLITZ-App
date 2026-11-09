import 'dart:convert';
import 'package:http/http.dart' as http;

/// Staging only. Access token is kept in RAM, never localStorage or source.
class BlitzLiveApi {
  BlitzLiveApi({http.Client? client}) : _client = client ?? http.Client();
  static const baseUrl = 'https://walectra-ocpp-staging.onrender.com';
  final http.Client _client;
  String? _token;
  String? _controlToken;
  DateTime? _controlExpiry;

  bool get connected => _token != null;
  bool get controlsUnlocked => _controlToken != null &&
      _controlExpiry != null && DateTime.now().isBefore(_controlExpiry!);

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

  /// A separate password creates a ten-minute hardware-control capability.
  /// The ordinary read-only session can never command a charger.
  Future<void> unlockControls(String password) async {
    final readToken = _token;
    if (readToken == null) throw StateError('Bitte zuerst am Testserver anmelden.');
    final response = await _client.post(Uri.parse('$baseUrl/app/v1/controls/unlock'),
      headers: {'Content-Type':'application/json',
        'Authorization':'Bearer $readToken'},
      body: jsonEncode({'password':password}))
      .timeout(const Duration(seconds: 25));
    if (response.statusCode != 200) throw StateError(_error(response));
    final data = jsonDecode(response.body) as Map<String,dynamic>;
    if (data['control_token'] is! String || data['expires_in'] is! num) {
      throw StateError('Ungültige Serverantwort für die Steuerungsfreigabe.');
    }
    _controlToken = data['control_token'] as String;
    _controlExpiry = DateTime.now().add(
      Duration(seconds: (data['expires_in'] as num).toInt()));
  }

  void lockControls() {
    _controlToken = null;
    _controlExpiry = null;
  }

  Future<Map<String,dynamic>> command(String chargePointId, bool stop) async {
    if (!controlsUnlocked) {
      lockControls();
      throw StateError('Steuerungsfreigabe abgelaufen. Erneut entsperren.');
    }
    final action = stop ? 'remote-stop' : 'remote-start';
    final uri = Uri.parse('$baseUrl/app/v1/chargers/${Uri.encodeComponent(chargePointId)}/$action');
    final response = await _client.post(uri,
      headers: {'Authorization':'Bearer $_controlToken'})
      .timeout(const Duration(seconds: 38));
    if (response.statusCode != 200) {
      if (response.statusCode == 401 || response.statusCode == 403) lockControls();
      throw StateError(_error(response));
    }
    final data = jsonDecode(response.body) as Map<String,dynamic>;
    // OCPP Accepted is NOT evidence the transaction has changed.
    return data;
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

  String _error(http.Response response) {
    if (response.statusCode == 401) return 'Anmeldung ungültig oder abgelaufen.';
    if (response.statusCode == 429) return 'Zu viele Anmeldeversuche. Später erneut versuchen.';
    if (response.statusCode == 503) return 'Fernsteuerung auf dem Testserver noch nicht freigeschaltet.';
    if (response.statusCode == 403) return 'Keine Steuerungsberechtigung für diese Wallbox.';
    if (response.statusCode == 409) return 'Befehl aktuell nicht möglich – Status der Wallbox prüfen.';
    if (response.statusCode == 502) return 'Keine gültige OCPP-Antwort der Wallbox.';
    return 'Serverfehler (HTTP ${response.statusCode}).';
  }

  void disconnect() { _token = null; lockControls(); }
  void dispose() { _client.close(); }
}
