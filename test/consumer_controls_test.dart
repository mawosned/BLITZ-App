import 'dart:convert';
import 'package:blitz_app/config/build_config.dart';
import 'package:blitz_app/services/blitz_live_api.dart';
import 'package:blitz_app/services/consumer_api.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  if (!BlitzBuildConfig.blePilot ||
      !BlitzBuildConfig.liveControlsEnabled ||
      BlitzBuildConfig.demoOnly) return;
  setUp(() => FlutterSecureStorage.setMockInitialValues({
        'consumer_session_v1':
            jsonEncode({'accessToken': 'fixture', 'refreshToken': 'r'})
      }));
  test(
      'owner controls use scoped credentials, verified capabilities and unique operation IDs',
      () async {
    final ids = <String>{};
    final actions = <String>[];
    bool enabled = false;
    final api =
        BlitzLiveApi(consumer: ConsumerApi(client: MockClient((request) async {
      expect(request.headers['Authorization'], 'Bearer fixture');
      final path = request.url.path;
      if (path.endsWith('/capabilities')) {
        return http.Response(
            jsonEncode({
              'features': {
                'remoteStart': enabled,
                'remoteStop': enabled,
                'smartCharging': enabled
              }
            }),
            200);
      }
      ids.add(request.headers['Idempotency-Key']!);
      actions.add('${request.method} $path');
      if (request.method == 'PUT')
        expect(jsonDecode(request.body), {'amps': 10});
      return http.Response('{"status":"accepted"}', 200);
    })));
    await expectLater(api.command('sample', false), throwsStateError);
    expect(actions, isEmpty);
    enabled = true;
    expect((await api.command('sample', false))['status'], 'Accepted');
    await api.setCurrentLimit('sample', 10);
    await api.command('sample', true);
    expect(ids, hasLength(3));
    expect(actions, [
      'POST /api/blitz/v1/chargers/sample/commands/start',
      'PUT /api/blitz/v1/chargers/sample/current-limit',
      'POST /api/blitz/v1/chargers/sample/commands/stop'
    ]);
    api.dispose();
  });
  test('live telemetry preserves units and hides stale or disconnected values',
      () async {
    var stale = false;
    var online = true;
    final api =
        BlitzLiveApi(consumer: ConsumerApi(client: MockClient((request) async {
      final time = DateTime.now()
          .toUtc()
          .subtract(Duration(minutes: stale ? 3 : 0))
          .toIso8601String();
      return http.Response(
          jsonEncode({
            'online': online,
            'stale': stale,
            'transactionId': 1,
            'powerW': 7200,
            'powerMeasuredAt': time,
            'currentsMeasuredAt': time,
            'currentL1A': 10.2,
            'sessionEnergyWh': 1240,
            'durationSeconds': 620
          }),
          200);
    })));
    Future<dynamic> read() => api.get('/chargers/sample/live');
    final data = await read();
    expect(data['measured_power_kw'], 7.2);
    expect(data['session_energy_kwh'], 1.24);
    expect(data['duration_seconds'], 620);
    expect(data['measured_current_a'], 10.2);
    stale = true;
    expect((await read())['session_energy_kwh'], isNull);
    expect((await read())['measured_power_kw'], isNull);
    online = false;
    stale = false;
    expect((await read())['duration_seconds'], isNull);
    expect((await read())['measured_current_a'], isNull);
    api.dispose();
  });
}
