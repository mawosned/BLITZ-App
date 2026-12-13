import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blitz_app/services/ble/flosa_protocol.dart';
import 'package:blitz_app/services/ble/flosa_ble_client.dart';
void main() {
  test('OCPP blocks preserve bytes and wait for each GATT acknowledgement', () async {
    final payload = utf8.encode('{"cmd":34,"server_path":"${'ü' * 24}"}');
    final blocks = <List<int>>[];
    final firstAcknowledgement = Completer<void>();
    final transfer = FlosaBleClient.writeOcppBlocks(payload,
      canSend: () => true,
      write: (block) async {
        blocks.add(block);
        if (blocks.length == 1) await firstAcknowledgement.future;
      },
    );
    expect(blocks.map((block) => block.length), [20]);
    firstAcknowledgement.complete();
    expect(await transfer, payload.length);
    expect(blocks.expand((block) => block), payload);
    expect(blocks.take(blocks.length - 1).every((block) => block.length == 20), isTrue);
    expect(blocks.last.length, payload.length % 20);
  });

  test('OCPP blocks stop when a reply or disconnect ends the transfer', () async {
    final blocks = <List<int>>[];
    var pending = true;
    final sent = await FlosaBleClient.writeOcppBlocks(List<int>.filled(61, 0),
      canSend: () => pending,
      write: (block) async {
        blocks.add(block);
        pending = false;
      },
    );
    expect(sent, 20);
    expect(blocks, hasLength(1));
  });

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
    expect(FlosaProtocol(key: '888888',
            ocppWriteFormat: FlosaOcppWriteFormat.androidAppWithSpace)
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
  test('CMD 34 signs the Flosa base path and encodes a numeric port', () {
    const id = 'blz-test';
    final config = OcppBleConfig(host: 'example.test', port: 443,
      path: OcppBleConfig.chargeVisorBase('/ocpp/$id', id),
      user: id, password: 'fake-secret');
    final json = jsonEncode(FlosaProtocol(key: 'fixture').ocpp(config, date));
    expect(json, '{"cmd":34,"server":"example.test","server_port":443,'
        '"server_path":"ocpp","server_wss":2,"server_user":"blz-test",'
        '"server_pwd":"fake-secret","ocpp_ver":1,"t":"251217162118","sign":"8498948d"}');
    final data = jsonDecode(json) as Map<String, dynamic>;
    expect('/${data['server_path']}/${data['server_user']}', '/ocpp/$id');
    expect(config.matches({...data, 'cmd': 37, 'server_port': '443'}), isTrue);
    final labels = config.differences({...data, 'cmd': 37,
      'server_path': '/ocpp/$id', 'server_user': 'private-id',
      'server_pwd': 'private-value', 'ocpp_ver': 2});
    expect(labels, ['Pfad', 'Geräte-ID', 'Passwort unbestätigt', 'OCPP-Version']);
  });
  test('reject malformed or ambiguous ChargeVisor routes before writing', () {
    for (final path in ['/ocpp/other', '//ocpp/id', '/ocpp/id/id',
        '/ocpp/id/', '/ocpp/../id', '/ocpp/id?x=1']) {
      expect(() => OcppBleConfig.chargeVisorBase(path, 'id'), throwsFormatException);
    }
    expect(() => OcppBleConfig(host: 'example.test', port: 443, path: 'ocpp',
      user: 'id', password: 'a' * 21), throwsArgumentError);
  });
  test('V1.0 writes a text port and omits the OCPP version field', () {
    final config = OcppBleConfig(host: 'example.test', port: 443, path: 'ocpp',
      user: 'blz-test', password: 'fake-secret');
    final legacy = FlosaProtocol(key: 'fixture',
      ocppWriteFormat: FlosaOcppWriteFormat.protocolV1);
    expect(jsonEncode(legacy.ocpp(config, date)),
      '{"cmd":34,"server":"example.test","server_port":"443",'
      '"server_path":"ocpp","server_wss":2,"server_user":"blz-test",'
      '"server_pwd":"fake-secret","t":"251217162118","sign":"2df25748"}');
    final modern = FlosaProtocol(key: 'fixture');
    expect(legacy.read(36, date), modern.read(36, date));
    expect(legacy.read(57, date), modern.read(57, date));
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
