import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:blitz_app/services/blitz_live_api.dart';
import 'package:blitz_app/config/build_config.dart';

void main() {
  test('staging login uses no admin API key and token stays transient', () async {
    final seen = <http.Request>[];
    final client = MockClient((request) async {
      seen.add(request);
      if (request.url.path == '/app/v1/login') {
        return http.Response(jsonEncode({
          'access_token': 'test-session', 'mode': 'read-only',
          'expires_in': 3600,
        }), 200);
      }
      return http.Response(jsonEncode([
        {'charge_point_id': 'WAL-TEST-001', 'online': true},
      ]), 200);
    });
    final api = BlitzLiveApi(client: client);
    await api.login('test-password');
    expect(api.connected, true);
    final devices = await api.get('/chargers') as List<dynamic>;
    expect(devices.length, 1);
    expect(seen.first.url.path, '/app/v1/login');
    expect(seen.first.headers.containsKey('X-API-Key'), false);
    expect(seen.last.headers['Authorization'], 'Bearer test-session');
    expect(seen.last.headers.containsKey('X-API-Key'), false);
    api.disconnect();
    expect(api.connected, false);
    await expectLater(api.get('/chargers'), throwsStateError);
    api.dispose();
  });

  test('login refuses non-readonly sessions', () async {
    final api = BlitzLiveApi(client: MockClient((request) async =>
      http.Response(jsonEncode({
        'access_token': 'bad', 'mode': 'admin',
      }), 200)));
    await expectLater(api.login('bad'), throwsStateError);
    expect(api.connected, false);
    api.dispose();
  });

  test('physical remote commands depend on the signed build capability', () async {
    final requests = <http.Request>[];
    final client = MockClient((request) async {
      requests.add(request);
      if (request.url.path.endsWith('/login')) {
        return http.Response(jsonEncode({
          'access_token':'operator-test',
          'mode':'read-only',
        }), 200);
      }
      return http.Response(jsonEncode({
        'command':'RemoteStartTransaction', 'status':'Accepted',
        'confirmed':false,
      }), 200);
    });
    final api = BlitzLiveApi(client: client);
    await expectLater(api.command('WAL-TEST-001', false), throwsStateError);
    expect(requests, isEmpty); // Authentication is mandatory in both modes.
    await api.login('operator-password');
    if (BlitzBuildConfig.liveControlsEnabled && !BlitzBuildConfig.demoOnly) {
      final start = await api.command('WAL-TEST-001', false);
      final stop = await api.command('WAL-TEST-001', true);
      expect(start['confirmed'], false);
      expect(stop['confirmed'], false);
      expect(requests.length, 3);
      expect(requests[1].url.path, contains('remote-start'));
      expect(requests[2].url.path, contains('remote-stop'));
      expect(requests[1].headers['Authorization'], 'Bearer operator-test');
      expect(requests[2].headers['Authorization'], 'Bearer operator-test');
      expect(requests.every((req) => !req.headers.containsKey('X-API-Key')), true);
    } else {
      await expectLater(api.command('WAL-TEST-001', false), throwsStateError);
      await expectLater(api.command('WAL-TEST-001', true), throwsStateError);
      expect(requests.length, 1); // Only login request.
    }
    api.disconnect();
    await expectLater(api.command('WAL-TEST-001', true), throwsStateError);
    api.dispose();
  });

}
