import 'dart:convert';
import 'package:http/http.dart' as http;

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
    if (response.statusCode == 503) return 'BLITZ-Testzugang auf dem Server noch nicht freigeschaltet.';
    return 'Serverfehler (HTTP ${response.statusCode}).';
  }

  void disconnect() { _token = null; }
  void dispose() { _client.close(); }
}
