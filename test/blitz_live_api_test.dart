import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:blitz_app/services/blitz_live_api.dart';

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

  test('hardware commands require separate unlock and never expose admin key', () async {
    final requests = <http.Request>[];
    final client = MockClient((request) async {
      requests.add(request);
      if (request.url.path.endsWith('/login')) {
        return http.Response(jsonEncode({
          'access_token':'read-only',
          'mode':'read-only',
        }), 200);
      }
      if (request.url.path.endsWith('/controls/unlock')) {
        return http.Response(jsonEncode({
          'control_token':'limited-control', 'expires_in':600,
        }), 200);
      }
      return http.Response(jsonEncode({
        'command':'RemoteStartTransaction', 'status':'Accepted',
        'confirmed':false,
      }), 200);
    });
    final api = BlitzLiveApi(client: client);
    await api.login('reader-pass');
    await expectLater(api.command('WAL-TEST-001', false), throwsStateError);
    expect(requests.length, 1); // no OCPP command sent
    await api.unlockControls('separate-control-pass');
    expect(api.controlsUnlocked, true);
    final response = await api.command('WAL-TEST-001', false);
    expect(response['confirmed'], false);
    expect(requests.last.headers['Authorization'], 'Bearer limited-control');
    expect(requests.last.headers.containsKey('X-API-Key'), false);
    api.lockControls();
    expect(api.controlsUnlocked, false);
    await expectLater(api.command('WAL-TEST-001', true), throwsStateError);
    api.dispose();
  });

}
