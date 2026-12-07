import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:blitz_app/services/blitz_live_api.dart';
import 'package:blitz_app/config/build_config.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test('staging login stores refresh token, never admin API key', () async {
    final seen = <http.Request>[];
    final client = MockClient((request) async {
      seen.add(request);
      if (request.url.path == '/app/v1/login') {
        return http.Response(jsonEncode({
          'access_token': 'test-session', 'refresh_token': 'persist-test-refresh', 'mode': 'read-only',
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
    await api.disconnect();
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

  test('login refuses sessions without a refresh token', () async {
    final api = BlitzLiveApi(client: MockClient((request) async =>
      http.Response(jsonEncode({
        'access_token': 'incomplete', 'mode': 'read-only',
      }), 200)));
    await expectLater(api.login('test-password'), throwsStateError);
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
          'refresh_token':'persist-operator-refresh', 'mode':'read-only',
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
    await api.disconnect();
    await expectLater(api.command('WAL-TEST-001', true), throwsStateError);
    api.dispose();
  });

  test('live 10 A and 16 A use authenticated current-limit endpoint', () async {
    final requests = <http.Request>[];
    final api = BlitzLiveApi(client: MockClient((request) async {
      requests.add(request);
      if (request.url.path.endsWith('/login')) {
        return http.Response(jsonEncode({
          'access_token': 'operator-test', 'refresh_token':'persist-operator-refresh', 'mode': 'read-only',
        }), 200);
      }
      if (request.url.path.endsWith('/current-limit')) {
        return http.Response(jsonEncode({
          'command': 'SetChargingProfile',
          'status': 'Accepted', 'confirmed': false,
          'requested_current_a':
            (jsonDecode(request.body) as Map<String, dynamic>)['current_a'],
          'safe_max_current_a': 16,
        }), 200);
      }
      return http.Response('not found', 404);
    }));
    await api.login('operator-password');
    if (BlitzBuildConfig.liveControlsEnabled && !BlitzBuildConfig.demoOnly) {
      final lower = await api.setCurrentLimit('WAL-TEST-001', 10);
      final upper = await api.setCurrentLimit('WAL-TEST-001', 16);
      expect(lower['requested_current_a'], 10);
      expect(upper['requested_current_a'], 16);
      expect(lower['confirmed'], false);
      expect(requests.length, 3);
      expect(requests[1].url.path, '/app/v1/chargers/WAL-TEST-001/current-limit');
      expect(requests[1].headers['Authorization'], 'Bearer operator-test');
      expect((jsonDecode(requests[1].body) as Map)['current_a'], 10);
      expect((jsonDecode(requests[2].body) as Map)['current_a'], 16);
      expect(requests.every((r) => !r.headers.containsKey('X-API-Key')), true);
      await expectLater(api.setCurrentLimit('WAL-TEST-001', 17), throwsRangeError);
    } else {
      await expectLater(api.setCurrentLimit('WAL-TEST-001', 10), throwsStateError);
      expect(requests.length, 1);
    }
    api.dispose();
  });

  test('RFID user creation and access changes require live control build', () async {
    final requests = <http.Request>[];
    final api = BlitzLiveApi(client: MockClient((request) async {
      requests.add(request);
      if (request.url.path.endsWith('/login')) {
        return http.Response(jsonEncode({
          'access_token': 'operator-test', 'refresh_token': 'persist-rfid-refresh',
          'mode': 'read-only',
        }), 200);
      }
      return http.Response(jsonEncode({'ok': true}), 201);
    }));
    await api.login('operator-password');
    if (BlitzBuildConfig.liveControlsEnabled && !BlitzBuildConfig.demoOnly) {
      await api.operatorMutation('/users', {'display_name': 'Testnutzer'});
      await api.operatorMutation(
        '/chargers/WAL-TEST-001/rfid/7/access',
        {'enabled': false}, patch: true);
      expect(requests.length, 3);
      expect(requests[1].method, 'POST');
      expect(requests[2].method, 'PATCH');
      expect(requests[1].headers['Authorization'], 'Bearer operator-test');
      expect(requests.every((r) => !r.headers.containsKey('X-API-Key')), true);
    } else {
      await expectLater(
        api.operatorMutation('/users', {'display_name': 'Testnutzer'}),
        throwsStateError);
      expect(requests.length, 1);
    }
    api.dispose();
  });

}
