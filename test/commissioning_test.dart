import 'dart:convert';
import 'package:blitz_app/services/ble/flosa_ble_client.dart';
import 'package:blitz_app/services/commissioning.dart';
import 'package:blitz_app/services/consumer_api.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  const serial = 'yt0000000000001';
  final code = 'a' * 43;
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  test('matches the ChargeVisor HMAC vector and binds the phone secret', () {
    expect(ConsumerApi.deviceProof(serial, 'synthetic-device-secret', code),
        'oyJJMOVAAU68MiptSN7bMohO1posQQ4m5zt6Ikch4Ws');
    expect(
        ConsumerApi.deviceProof(serial, 'synthetic-device-secret', 'b' * 43),
        isNot(
            ConsumerApi.deviceProof(serial, 'synthetic-device-secret', code)));
  });
  test('installation fingerprint is stable, scoped and not the secret',
      () async {
    final api = ConsumerApi();
    final fingerprint = await api.phoneFingerprint(serial);
    expect(fingerprint, hasLength(64));
    expect(fingerprint, await api.phoneFingerprint(serial));
    expect(fingerprint, isNot(await api.phoneFingerprint('different')));
    expect(fingerprint, isNot(await api.commissioningProof(serial)));
    api.dispose();
  });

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
          final body = jsonDecode(r.body);
          expect(
              body.keys,
              unorderedEquals(
                  ['deviceProof', 'serialNumber', 'provisioningSecret']));
          expect(
              body['deviceProof'],
              ConsumerApi.deviceProof(
                  serial, 'test-key', body['provisioningSecret']));
          expect(r.body, isNot(contains('test-key')));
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
          deviceKey: mode == 'resume' ? null : 'test-key',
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
