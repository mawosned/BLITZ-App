import 'dart:convert';
import 'dart:math';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

class ConsumerApiException implements Exception {
  ConsumerApiException(this.status, [this.code]);
  final String? code;
  String get message => switch (code) {
    'POSSESSION_REQUIRED' => 'ChargeVisor erkennt Seriennummer und Aktivierungscode nicht. Registrierung prüfen.',
    'ACTIVATION_IN_PROGRESS' => 'Einrichtung läuft bereits. Am ursprünglichen Smartphone fortsetzen.',
    'WSS_NOT_CONFIGURED' => 'Bei ChargeVisor fehlt die sichere OCPP-Adresse.',
    'BOOT_REQUIRED' => 'Wallbox nicht mehr online. OCPP-Anmeldung erneut prüfen.',
    _ => switch (status) {
      401 => 'ChargeVisor-Anmeldung abgelaufen. Zugang prüfen.',
      410 => 'Einrichtung abgelaufen. Mit dem Aktivierungscode neu starten.',
      429 => 'Zu viele Anfragen. Bitte eine Minute warten.',
      _ => 'ChargeVisor meldet HTTP $status. Verbindung und Einrichtung prüfen.',
    },
  };
  final int status;
  @override
  String toString() => 'Consumer API: HTTP $status';
}

class ConsumerApi {
  ConsumerApi({http.Client? client, FlutterSecureStorage? storage})
      : _client = client ?? http.Client(),
        _storage = storage ?? const FlutterSecureStorage();
  static const base = String.fromEnvironment('BLITZ_CONSUMER_URL',
      defaultValue: 'https://ocpp.chargevisor.de/api/blitz/v1/');
  final http.Client _client;
  final FlutterSecureStorage _storage;
  static String secret() => base64UrlEncode(List<int>.generate(
      32, (_) => Random.secure().nextInt(256))).replaceAll('=', '');

  Future<Map<String, dynamic>> request(String method, String path,
      {String? bearer, Map<String, dynamic>? body, String? operation}) async {
    final uri = Uri.parse(base).resolve(path);
    if (uri.scheme != 'https') throw StateError('HTTPS erforderlich');
    final req = http.Request(method, uri)..followRedirects = false;
    req.headers['Accept'] = 'application/json';
    if (bearer != null) req.headers['Authorization'] = 'Bearer $bearer';
    if (operation != null) req.headers['Idempotency-Key'] = operation;
    if (body != null) {
      req.headers['Content-Type'] = 'application/json';
      req.body = jsonEncode(body);
    }
    final response = await _client.send(req).then(http.Response.fromStream)
        .timeout(const Duration(seconds: 40));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      String? code;
      try {
        final data = jsonDecode(response.body);
        if (data is Map && data['error'] is Map && data['error']['code'] is String) {
          code = data['error']['code'] as String;
        }
      } on FormatException {
        // Do not display arbitrary proxy responses.
      }
      throw ConsumerApiException(response.statusCode, code);
    }
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  Future<String> commissioningProof(String serial) async {
    final key = 'consumer_pending_$serial';
    final saved = await _storage.read(key: key);
    if (saved != null) return saved;
    final value = secret();
    await _storage.write(key: key, value: value);
    return value;
  }

  Future<Map<String, dynamic>?> session() async {
    final raw = await _storage.read(key: 'consumer_session_v1');
    return raw == null ? null : jsonDecode(raw) as Map<String, dynamic>;
  }

  Future<void> saveSession(Map<String, dynamic> data) async {
    if (data['accessToken'] is! String || data['refreshToken'] is! String) {
      throw StateError('Ungültige Consumer-Sitzung');
    }
    await _storage.write(key: 'consumer_session_v1', value: jsonEncode({
      'accessToken': data['accessToken'], 'refreshToken': data['refreshToken'],
      'installationId': data['installationId'],
    }));
  }

  static Future<void>? _refreshing;
  Future<void> refresh(String previous) async {
    if (_refreshing != null) return _refreshing!;
    final task = _rotate(previous);
    _refreshing = task;
    try { await task; } finally { _refreshing = null; }
  }

  Future<void> _rotate(String previous) async {
    final current = await session();
    if (current == null) throw StateError('Keine Consumer-Anmeldung');
    if (current['accessToken'] != previous) return;
    await saveSession(await request('POST', 'auth/refresh',
      body: {'refreshToken': current['refreshToken']}));
  }

  Future<Map<String, dynamic>> authorized(String method, String path,
      {Map<String, dynamic>? body, String? operation}) async {
    final current = await session();
    if (current == null) throw StateError('Wallbox zuerst einrichten');
    final token = current['accessToken'] as String;
    try {
      return await request(method, path, bearer: token,
        body: body, operation: operation);
    } on ConsumerApiException catch (e) {
      if (e.status != 401) rethrow;
      await refresh(token);
      final renewed = await session();
      return request(method, path, bearer: renewed!['accessToken'] as String,
        body: body, operation: operation);
    }
  }

  Future<void> logout() async {
    if (await session() != null) {
      await authorized('POST', 'auth/logout');
      await _storage.delete(key: 'consumer_session_v1');
    }
  }

  Future<Map<String, dynamic>> start(String serial, String activation,
      String proof) async {
    final existing = await session();
    final body = {'serialNumber': serial, 'activationCode': activation,
        'provisioningSecret': proof};
    return existing == null
        ? request('POST', 'provisioning/start', body: body)
        : authorized('POST', 'provisioning/start', body: body);
  }

  Future<Map<String, dynamic>> status(String id, String proof) =>
      request('GET', 'provisioning/${Uri.encodeComponent(id)}/status',
          bearer: proof);

  Future<Map<String, dynamic>> complete(String id, String proof) async {
    final result = await request('POST',
      'provisioning/${Uri.encodeComponent(id)}/complete', bearer: proof);
    if (result['accessToken'] != null) await saveSession(result);
    return result;
  }

  Future<String?> registration(String serial) =>
      _storage.read(key: 'consumer_registration_$serial');

  Future<void> saveRegistration(String serial, String value) =>
      _storage.write(key: 'consumer_registration_$serial', value: value);

  Future<void> clearRegistration(String serial) =>
      _storage.delete(key: 'consumer_registration_$serial');

  Future<String?> pendingId(String serial) =>
      _storage.read(key: 'consumer_id_$serial');

  Future<void> rememberId(String serial, String id) =>
      _storage.write(key: 'consumer_id_$serial', value: id);

  Future<void> clearProof(String serial) async {
    await _storage.delete(key: 'consumer_registration_$serial');
    await _storage.delete(key: 'consumer_id_$serial');
    await _storage.delete(key: 'consumer_pending_$serial');
  }

  void dispose() => _client.close();
}
