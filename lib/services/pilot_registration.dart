import 'dart:convert';

import 'package:http/http.dart' as http;

import 'ble/flosa_ble_client.dart';

/// Internal owner pilot only. Never share the portal cookie with the consumer
/// client, accept a redirect, or persist the portal password or session.
class PilotRegistration {
  PilotRegistration(this.client);
  final http.Client client;
  static const origin = 'https://www.chargevisor.de';

  Future<String> register({
    required String email,
    required String password,
    required String serial,
    required String model,
    required int maximum,
    required int limit,
  }) async {
    if (!RegExp(
          r'^((ks|yt)[0-9]{13})$',
          caseSensitive: false,
        ).hasMatch(serial) ||
        model.isEmpty ||
        model.length > 100 ||
        ![16, 32].contains(maximum) ||
        limit < 6 ||
        limit > maximum ||
        email.isEmpty ||
        password.isEmpty) {
      throw const BlePilotException(
        'ChargeVisor-Anmeldung, Modell und Stromgrenzen prüfen. Zulässig sind 6 A bis zum Nennstrom.',
      );
    }
    Future<http.Response> send(
      String path,
      Map<String, dynamic> body, [
      String? cookie,
    ]) async {
      final req = http.Request('POST', Uri.parse('$origin/api/$path'))
        ..followRedirects = false
        ..headers.addAll({
          'Origin': origin,
          'Content-Type': 'application/json',
          if (cookie != null) 'Cookie': cookie,
        })
        ..body = jsonEncode(body);
      return client
          .send(req)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 20));
    }

    final login = await send('auth/login', {
      'email': email,
      'password': password,
    });
    final cookie = login.headers['set-cookie']?.split(';').first ?? '';
    if (login.statusCode != 200 ||
        !RegExp(r'^cv_session=[A-Za-z0-9_-]{43}$').hasMatch(cookie)) {
      throw BlePilotException(
        'ChargeVisor-Anmeldung fehlgeschlagen (HTTP ${login.statusCode}). Portalzugang prüfen.',
      );
    }
    try {
      final response = await send(
          'blitz/v1/admin/devices',
          {
            'serialNumber': serial,
            'model': model,
            'maxCurrentA': maximum,
            'installationLimitA': limit,
          },
          cookie);
      if (response.statusCode == 409) {
        throw const BlePilotException(
          'Bereits registriert. Vorhandene Zuordnung in ChargeVisor prüfen. Es wurden keine Zugangsdaten ersetzt.',
        );
      }
      if (response.statusCode == 403) {
        throw const BlePilotException(
          'ChargeVisor verlangt eine Superadmin-Freigabe vom Portal.',
        );
      }
      if (response.statusCode != 200 && response.statusCode != 201) {
        throw BlePilotException(
          'Registrierung nicht bestätigt (HTTP ${response.statusCode}). Bestand in ChargeVisor prüfen.',
        );
      }
      final data = jsonDecode(response.body);
      if (data['serialNumber'] != serial ||
          data['activationCode'] is! String ||
          !RegExp(r'^[A-Za-z0-9_-]{43}$')
              .hasMatch(data['activationCode'] as String)) {
        throw const BlePilotException(
          'Registrierung nicht eindeutig bestätigt. Bestand in ChargeVisor prüfen.',
        );
      }
      return data['activationCode'] as String;
    } finally {
      try {
        await send('auth/logout', {}, cookie);
      } catch (_) {
        // The cookie remains in this invocation only. Never retry registration.
      }
    }
  }
}
