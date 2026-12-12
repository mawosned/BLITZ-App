import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blitz_app/services/ble/flosa_protocol.dart';
import 'package:blitz_app/services/ble/flosa_ble_client.dart';
void main() {
  final date = DateTime(2025, 12, 17, 16, 21, 18);
  final p = FlosaProtocol(key: '888888');
  test('documented four signature vectors', () {
    expect(FlosaProtocol.timestamp(date), '251217162118');
    expect(p.wifi('xq', '12345678', date)['sign'], 'c70222da');
    expect(p.read(57, date), {'cmd': 57, 't': '251217162118', 'sign': 'f05d13dc'});
    expect(p.read(36, date), {'cmd': 36, 't': '251217162118', 'sign': '9e19eec6'});
    final c = OcppBleConfig(host: 'iot.karstcom.hk', port: 5786,
      path: 'spark', user: 'ks0117200000001', password: '123456', wss: false);
    expect(p.ocpp(c, date)['sign'], '3970f6f2');
    expect(p.ocpp(c, date)['ocpp_ver'], 1);
    expect(FlosaProtocol(key: '888888', ocppSignatureSpace: true)
        .ocpp(c, date)['sign'], '0c6c5633');
  });
  test('local start command from manufacturer APK (not hardware validated)', () {
    final message = p.start(1, 'user1', date);
    expect(message['cmd'], 48);
    expect(message['connectorId'], 1);
    expect(message['idTag'], 'user1');
    expect(message['t'], '251217162118');
    expect((message['sign'] as String).length, 8);
  });
  test('read compatibility and WSS readback', () {
    expect(FlosaProtocol(key: 'test', includeReadTimestamp: true).read(36, date)['t'],
      '251217162118');
    final c = OcppBleConfig(host: 'example.com', port: 443, path: 'ocpp',
      user: 'test-id', password: 'test-only');
    final data = p.ocpp(c, date);
    expect(data['server_wss'], 2);
    expect(c.matches({...data, 'cmd': 37}), true);
    expect(c.matches({...data, 'cmd': 37, 'server_pwd': 'wrong'}), false);
    expect(c.matches({...data, 'cmd': 37, 'server_wss': 1}), false);
  });
  test('network enums and sanitized result', () {
    final result = BleNetworkStatus.fromResponse({'cmd': 58, 'net_type': 0,
      'online': 2, 'lan_ip': '192.0.2.1', 'pwd': 'test-only'});
    expect(result.online, true);
    expect(result.type, 0);
    expect(result.lanIp, '192.0.2.1');
    expect(BleNetworkStatus.fromResponse({'online': 1}).online, false);
  });
  test('fragmented UTF-8 response and buffer bound', () {
    final r = BleJsonResponse();
    final bytes = utf8.encode('{"cmd":58,"ssid":"Grün"}');
    final split = bytes.indexOf(195) + 1;
    expect(r.add(bytes.sublist(0, split)), isNull);
    expect(r.add(bytes.sublist(split)), {'cmd': 58, 'ssid': 'Grün'});
    expect(() => r.add(List<int>.filled(4097, 0)), throwsFormatException);
  });
  test('iOS advertisement with no local name can be a Flosa candidate', () {
    final device = DiscoveredDevice(
      id: 'ios-test-peripheral',
      name: '',
      serviceUuids: [Uuid.parse('ffe00000-3728-0000-0000-56340000f536')],
      manufacturerData: Uint8List(0),
      serviceData: {},
      rssi: -43,
    );
    expect(FlosaBleClient.candidate(device), true);
    final unknown = DiscoveredDevice(
      id: 'other-peripheral',
      name: '',
      serviceUuids: [Uuid.parse('180f')],
      manufacturerData: Uint8List(0),
      serviceData: {},
      rssi: -55,
    );
    expect(FlosaBleClient.candidate(unknown), false);
  });

  test('device name and custom UUID prefixes', () {
    expect(FlosaBleClient.deviceName('ble_ks0117225120001'), true);
    expect(FlosaBleClient.deviceName('ble_yt0117226110001'), true);
    expect(FlosaBleClient.deviceName('ble_yt011722611000'), false);
    expect(FlosaBleClient.deviceName('ble_ks0117400000001'), true);
    expect(FlosaBleClient.deviceName('random-device'), false);
    expect(FlosaBleClient.uuidMatches('ffe00000-3728-0000-0000-56340000f536', 'ffe0'), true);
    expect(FlosaBleClient.uuidMatches('0000ffe0-0000-1000-8000-00805f9b34fb', 'ffe0'), true);
    expect(FlosaBleClient.uuidMatches('ffe10000-3728-0000-0000-56340000ff15', 'ffe0'), false);
  });
}
