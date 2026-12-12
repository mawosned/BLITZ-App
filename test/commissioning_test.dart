import 'dart:convert';
import 'package:blitz_app/services/ble/flosa_ble_client.dart';
import 'package:blitz_app/services/commissioning.dart';
import 'package:blitz_app/services/consumer_api.dart';
import 'package:blitz_app/services/pilot_registration.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  const serial = 'yt0000000000001';
  final code = 'a' * 43;
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  for (final duplicate in [true, false]) {
    test('owner registration scopes session and logs out, duplicate=$duplicate',
        () async {
      final calls = <String>[];
      final portal = PilotRegistration(MockClient((r) async {
        expect(r.url.origin, 'https://www.chargevisor.de');
        expect(r.followRedirects, false);
        calls.add(r.url.path);
        if (r.url.path == '/api/auth/login') {
          return http.Response('{}', 200,
              headers: {'set-cookie': 'cv_session=${'b' * 43}; HttpOnly'});
        }
        expect(r.headers['Cookie'], 'cv_session=${'b' * 43}');
        if (r.url.path.endsWith('logout')) return http.Response('{}', 200);
        expect(jsonDecode(r.body), {
          'serialNumber': serial,
          'model': 'Test',
          'maxCurrentA': 16,
          'installationLimitA': 10
        });
        if (duplicate) return http.Response('{}', 409);
        return http.Response(
            jsonEncode({'activationCode': code, 'serialNumber': serial}), 200);
      }));
      final result = portal.register(
          email: 'pilot@example.test',
          password: 'test',
          serial: serial,
          model: 'Test',
          maximum: 16,
          limit: 10);
      if (duplicate) {
        await expectLater(result, throwsA(isA<BlePilotException>()));
      } else {
        expect(await result, code);
      }
      expect(calls, [
        '/api/auth/login',
        '/api/blitz/v1/admin/devices',
        '/api/auth/logout'
      ]);
    });
  }

  for (final mode in [
    'disconnect',
    'masked',
    'same',
    'wrong serial',
    'offline',
    'resume'
  ]) {
    test('chargevisor commissioning $mode', () async {
      var writes = 0, polls = 0, completions = 0;
      final api = ConsumerApi(client: MockClient((r) async {
        expect(r.headers.containsKey('Cookie'), false);
        final path = r.url.path;
        if (path.endsWith('/start')) {
          expect(mode, isNot('resume'));
          expect(jsonDecode(r.body)['activationCode'], code);
          return http.Response(
              jsonEncode({
                'serialNumber': mode == 'wrong serial' ? 'other' : serial,
                'provisioningId': 'attempt',
                'ocpp': {
                  'host': 'example.test',
                  'port': 443,
                  'path': '/ocpp/test',
                  'username': 'test',
                  'password': 'secret',
                  'wss': true
                }
              }),
              200);
        }
        if (path.endsWith('/status')) {
          polls++;
          return http.Response(
              jsonEncode({
                'status': mode == 'resume'
                    ? 'completed'
                    : polls > 1 && mode != 'offline'
                        ? 'boot_verified'
                        : 'awaiting_connection'
              }),
              200);
        }
        expect(path, endsWith('/complete'));
        completions++;
        return http.Response('{"status":"completed","chargerId":"test"}', 200);
      }));
      if (mode == 'resume') await api.rememberId(serial, 'attempt');
      final result = Commissioning(api, interval: Duration.zero).connect(
          serial: serial,
          register: mode == 'resume' ? null : () async => code,
          active: () => true,
          report: (_) {},
          matches: (config) async => mode == 'same',
          write: (config) async {
            writes++;
            expect(config.path, '/ocpp/test');
            if (mode == 'disconnect')
              throw const BlePilotException('Verbindung getrennt.');
          });
      if (mode == 'wrong serial') {
        await expectLater(result, throwsA(isA<BlePilotException>()));
      } else if (mode == 'offline') {
        expect(await result, isNull);
      } else {
        expect((await result)?['status'], 'completed');
      }
      expect(completions, ['wrong serial', 'offline'].contains(mode) ? 0 : 1);
      expect(writes, ['same', 'wrong serial', 'resume'].contains(mode) ? 0 : 1);
      api.dispose();
    });
  }
}
