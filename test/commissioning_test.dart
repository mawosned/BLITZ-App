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

  test('an assigned wallbox opens without new provisioning or a BLE write', () async {
    final api = ConsumerApi(client: MockClient((req) async {
      expect(req.method, 'GET');
      expect(req.url.path, endsWith('/chargers'));
      expect(req.headers['Authorization'], 'Bearer owner-access');
      return http.Response(jsonEncode({'items': [
        {'serialNumber': serial.toUpperCase(), 'id': 'existing-charger'},
      ]}), 200);
    }));
    addTearDown(api.dispose);
    await api.saveSession({'accessToken': 'owner-access', 'refreshToken': 'owner-refresh'});

    final result = await Commissioning(api).connect(
      serial: serial,
      deviceKey: null,
      matches: (_) async => fail('Existing access must not read the OCPP configuration.'),
      write: (_) async => fail('Existing access must not change the OCPP configuration.'),
      active: () => true,
      report: (_) {},
    );

    expect(result, {'status': 'completed', 'chargerId': 'existing-charger'});
    expect(await api.pendingId(serial), isNull);
  });

  test('recovery resumes after a disconnected write without rotating credentials again', () async {
    var recoveries = 0;
    final api = ConsumerApi(client: MockClient((req) async {
      if (req.url.path.endsWith('/auth/refresh') || req.headers['Authorization'] != null) {
        return http.Response('{}', 401);
      }
      expect(req.url.path, endsWith('/devices/recover'));
      expect(req.method, 'POST');
      expect(jsonDecode(req.body), {'serialNumber': serial, 'recoveryCode': code});
      recoveries++;
      return http.Response(jsonEncode({
        'installationId': 'recovered-installation',
        'accessToken': 'recovered-access',
        'refreshToken': 'recovered-refresh',
        'chargerId': 'recovered-charger',
        'recoveryCode': 'new-recovery-code',
        'ocpp': {
          'host': 'example.test', 'port': 443, 'path': '/ocpp/fixture',
          'username': 'fixture', 'password': 'updated-password', 'wss': true,
        },
      }), 200);
    }));
    addTearDown(api.dispose);
    await api.saveSession({
      'installationId': 'revoked-installation',
      'accessToken': 'revoked-access', 'refreshToken': 'revoked-refresh',
    });
    final commissioning = Commissioning(api);

    await expectLater(commissioning.recoverAccess(
      serial: serial, code: code, matches: (_) async => false,
      write: (_) async => throw const BlePilotException('Verbindung getrennt.'),
      active: () => true,
    ), throwsA(isA<BlePilotException>()));
    expect(await api.pendingRecovery(serial), isNotNull);

    var written = false;
    final id = await commissioning.recoverAccess(
      serial: serial, code: null, matches: (_) async => written,
      write: (config) async {
        expect(config.password, 'updated-password');
        expect(config.path, 'ocpp');
        written = true;
      },
      active: () => true,
    );
    expect(id, 'recovered-charger');
    expect(recoveries, 1);
    expect(await api.pendingRecovery(serial), isNull);
    expect((await api.session())?['installationId'], 'recovered-installation');
    expect(await api.recoveryCode('recovered-charger'), 'new-recovery-code');
  });

  for (final mode in [
    'disconnect',
    'cmd0',
    'readback failure',
    'wrong path',
    'denied',
    'masked',
    'same',
    'wrong serial',
    'offline',
    'resume'
  ]) {
    test('chargevisor commissioning $mode', () async {
      var writes = 0, polls = 0, completions = 0, reads = 0;
      final steps = <OcppStep>[];
      final api = ConsumerApi(client: MockClient((r) async {
        expect(r.headers.containsKey('Cookie'), false);
        final path = r.url.path;
        if (path.endsWith('/start')) {
          expect(mode, isNot('resume'));
          if (mode == 'denied') return http.Response('{}', 403);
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
                  'path': mode == 'wrong path' ? '/ocpp/another' : '/ocpp/test',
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
        return http.Response(jsonEncode({
          'status': 'completed', 'chargerId': 'test', 'recoveryCode': code,
        }), 200);
      }));
      if (mode == 'resume') await api.rememberId(serial, 'attempt');
      final result = Commissioning(api, interval: Duration.zero).connect(
          serial: serial,
          deviceKey: mode == 'resume' ? null : 'test-key',
          active: () => true,
          report: (_) {},
          trace: steps.add,
          matches: (config) async {
            reads++;
            if (reads == 2 && mode == 'readback failure') {
              throw const BlePilotException('Verbindung getrennt.');
            }
            return mode == 'same' || (mode == 'cmd0' && reads == 2);
          },
          write: (config) async {
            writes++;
            expect(config.path, 'ocpp');
            expect(config.user, 'test');
            if (mode == 'cmd0') {
              throw BleUnexpectedReplyException(
                  command: 34, expected: 35, received: 0);
            }
            if (mode == 'disconnect')
              throw const BlePilotException('Verbindung getrennt.');
          });
      final invalid = ['wrong serial', 'wrong path', 'denied'].contains(mode);
      if (invalid) {
        await expectLater(
            result,
            throwsA(mode == 'denied'
                ? isA<ConsumerApiException>()
                : isA<BlePilotException>()));
        expect(reads, 0);
      } else if (mode == 'offline') {
        expect(await result, isNull);
        expect(steps.last, OcppStep.pending);
      } else {
        expect((await result)?['status'], 'completed');
        expect(steps, containsAllInOrder([OcppStep.boot, OcppStep.complete]));
        await api.clearProof(serial);
        expect(await api.recoveryCode('test'), code);
      }
      expect(completions, invalid || mode == 'offline' ? 0 : 1);
      expect(writes, invalid || ['same', 'resume'].contains(mode) ? 0 : 1);
      if (mode == 'cmd0') expect(reads, 2);
      if (mode == 'disconnect') expect(reads, 1);
      if (mode == 'same') expect(steps, contains(OcppStep.skip));
      if (writes == 1) expect(steps, contains(OcppStep.waiting));
      api.dispose();
    });
  }
}
