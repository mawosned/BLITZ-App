import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

class ConsumerApiException implements Exception {
  ConsumerApiException(this.status, [this.code]);
  final String? code;
  String get message => switch (code) {
    'POSSESSION_REQUIRED' => 'Gerätefreigabe fehlt oder die Box ist bereits zugeordnet. Seriennummer und Gerätezugang prüfen.',
    'INVENTORY_UNAVAILABLE' => 'ChargeVisor kann die Geräteliste nicht lesen.',
    'ALREADY_REGISTERED' => 'Seriennummer bereits vergeben. Bestehende Zuordnung prüfen.',
    'ACTIVATION_IN_PROGRESS' => 'Einrichtung läuft bereits. Am ursprünglichen Smartphone fortsetzen.',
    'WSS_NOT_CONFIGURED' => 'Bei ChargeVisor fehlt die sichere OCPP-Adresse.',
    'BOOT_REQUIRED' => 'Wallbox nicht mehr online. OCPP-Anmeldung erneut prüfen.',
    'PERMISSION_DENIED' => 'Dein Zugang erlaubt diese Aktion nicht.',
    'RECOVERY_INVALID' => 'Der Wiederherstellungscode passt nicht zu dieser Wallbox.',
    'NO_CAPTURED_TAG' => 'Keine Karte erkannt. Starte das Anlernen erneut.',
    'LEARN_NOT_FOUND' => 'Das Anlernen ist abgelaufen. Starte es erneut.',
    'INVALID_RFID' => 'Prüfe Kartenname und Nutzername.',
    _ => switch (status) {
      401 => 'ChargeVisor-Anmeldung abgelaufen. Zugang prüfen.',
      410 => 'Einrichtung abgelaufen. Wähle erneut „Wallbox verbinden“.',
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

  Future<String?> assignedChargerId(String serial, {bool reconnect = false}) async {
    Map<String, dynamic>? response;
    if (await session() != null) {
      try {
        response = await authorized('GET', 'chargers');
      } on ConsumerApiException catch (error) {
        if (error.status != 401) rethrow;
      }
    }
    for (final item in (response?['items'] as List?) ?? const []) {
      if (item is Map &&
          item['serialNumber']?.toString().toLowerCase() == serial.toLowerCase() &&
          item['id'] is String) {
        return item['id'] as String;
      }
    }
    return reconnect ? _reconnect(serial, hasActiveSession: response != null) : null;
  }

  String _reconnectKey(String serial) => 'consumer_reconnect_${serial.toLowerCase()}';

  Future<String> _reconnectSecret(String serial) async {
    final key = _reconnectKey(serial);
    var requestSecret = await _storage.read(key: key);
    if (requestSecret == null) {
      requestSecret = secret();
      await _storage.write(key: key, value: requestSecret);
    }
    return requestSecret;
  }

  Future<String> reconnectReference(String serial) async {
    final proof = await _reconnectSecret(serial);
    return sha256.convert(utf8.encode('blitz-app-reconnect-v1/${serial.toLowerCase()}/$proof')).toString();
  }

  Future<String?> _reconnect(String serial, {required bool hasActiveSession}) async {
    final previous = await session();
    final bearer = hasActiveSession ? (previous?['accessToken'] as String?) : null;
    final refreshToken = bearer == null ? (previous?['refreshToken']) : null;
    final Map<String, dynamic> result;
    try {
      result = await request('POST', 'auth/app-reconnect', bearer: bearer, body: {
        'serialNumber': serial,
        if (refreshToken is String) 'refreshToken': refreshToken,
        'requestSecret': await _reconnectSecret(serial),
      });
    } on ConsumerApiException catch (error) {
      if (const [401, 403, 404].contains(error.status)) return null;
      rethrow;
    }
    final id = result['chargerId'];
    if (id is! String || id.isEmpty || result['installationId'] is! String) {
      throw const FormatException('Ungültige Online-Freigabe.');
    }
    if (result['accessToken'] != null) {
      await saveSession(result);
    } else if (bearer == null || result['installationId'] != previous?['installationId']) {
      throw const FormatException('Ungültige Online-Freigabe.');
    }
    await _storage.delete(key: _reconnectKey(serial));
    return id;
  }

  Future<Map<String, dynamic>> _withOptionalSession(String path,
      Map<String, dynamic> body) async {
    if (await session() != null) {
      try {
        return await authorized('POST', path, body: body);
      } on ConsumerApiException catch (error) {
        if (error.status != 401) rethrow;
      }
    }
    return request('POST', path, body: body);
  }

  Future<String> phoneFingerprint(String serial) async =>
      sha256.convert(utf8.encode(await commissioningProof(serial))).toString();

  static String deviceProof(String serial, String deviceKey, String proof) {
    final verifier = Hmac(sha256, utf8.encode(deviceKey))
        .convert(utf8.encode('blitz-device-v1/$serial'));
    final mac = Hmac(sha256, verifier.bytes)
        .convert(utf8.encode('blitz-start-v1/$serial/$proof'));
    return base64UrlEncode(mac.bytes).replaceAll('=', '');
  }

  Future<Map<String, dynamic>> start(String serial, String deviceKey,
      String proof) async {
    return _withOptionalSession('provisioning/start', {
      'serialNumber': serial,
      'deviceProof': deviceProof(serial, deviceKey, proof),
      'provisioningSecret': proof,
    });
  }

  Future<Map<String, dynamic>> status(String id, String proof) =>
      request('GET', 'provisioning/${Uri.encodeComponent(id)}/status',
          bearer: proof);

  Future<Map<String, dynamic>> complete(String id, String proof) async {
    final result = await request('POST',
      'provisioning/${Uri.encodeComponent(id)}/complete', bearer: proof);
    if (result['accessToken'] != null) await saveSession(result);
    final chargerId = result['chargerId'];
    final recovery = result['recoveryCode'];
    if (result['status'] == 'completed' && chargerId is String && recovery is String) {
      await _storage.write(key: 'consumer_recovery_$chargerId', value: recovery);
    }
    return result;
  }

  Future<String?> recoveryCode(String chargerId) =>
      _storage.read(key: 'consumer_recovery_$chargerId');

  Future<Map<String, dynamic>?> pendingRecovery(String serial) async {
    final value = await _storage.read(key: 'consumer_recovery_pending_$serial');
    return value == null ? null : jsonDecode(value) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> recover(String serial, String code) async {
    final result = await _withOptionalSession('devices/recover', {
      'serialNumber': serial,
      'recoveryCode': code,
    });
    // Keep the new credentials if Bluetooth disconnects after ownership recovery.
    await _storage.write(key: 'consumer_recovery_pending_$serial',
      value: jsonEncode(result));
    return result;
  }

  Future<void> restoreRecoveredAccess(Map<String, dynamic> result) async {
    final current = await session();
    if (result['accessToken'] != null &&
        current?['installationId'] != result['installationId']) {
      await saveSession(result);
    }
    final chargerId = result['chargerId'];
    final code = result['recoveryCode'];
    if (chargerId is String && code is String) {
      await _storage.write(key: 'consumer_recovery_$chargerId', value: code);
    }
  }

  Future<void> clearRecovery(String serial) =>
      _storage.delete(key: 'consumer_recovery_pending_$serial');

  Future<String?> pendingId(String serial) =>
      _storage.read(key: 'consumer_id_$serial');

  Future<void> rememberId(String serial, String id) =>
      _storage.write(key: 'consumer_id_$serial', value: id);

  Future<void> clearProof(String serial) async {
    await _storage.delete(key: 'consumer_id_$serial');
    await _storage.delete(key: 'consumer_pending_$serial');
  }

  void dispose() => _client.close();
}
