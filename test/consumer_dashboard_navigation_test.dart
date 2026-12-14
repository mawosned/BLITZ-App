import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:blitz_app/config/build_config.dart';
import 'package:blitz_app/main.dart';
import 'package:blitz_app/models/demo_store.dart';
import 'package:blitz_app/screens/ble_provisioning_screen.dart';
import 'package:blitz_app/screens/dashboard_screen.dart';
import 'package:blitz_app/screens/offline_charger_screen.dart';
import 'package:blitz_app/services/ble/flosa_ble_client.dart';
import 'package:blitz_app/services/ble/flosa_protocol.dart';
import 'package:blitz_app/ui/bluetooth_search_pulse.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _serial = 'yt0000000000001';
const _chargerId = 'returned-pilot-charger';

class _NoHardwareBle extends ReactiveBlePlatform {
  @override
  Future<void> initialize() async {}

  @override
  Stream<BleStatus> get bleStatusStream => Stream.value(BleStatus.ready);
}

class _NearbyWallbox extends FlosaBleClient {
  final discovery = Completer<FlosaScanResult>();

  int scans = 0;
  int connections = 0;

  @override
  bool get connected => link.value;

  @override
  Future<void> connect(DiscoveredDevice device,
      {bool allowDiagnosticCandidate = false}) async {
    connections++;
    link.value = true;
  }

  @override
  Future<BleNetworkStatus> network(FlosaProtocol protocol) async =>
      BleNetworkStatus.fromResponse({'net_type': 0});

  @override
  Future<FlosaScanResult> scan() async {
    await disconnect();
    return ++scans == 1 ? _result() : discovery.future;
  }

  void finishScan() => discovery.complete(_result());

  FlosaScanResult _result() => FlosaScanResult(
        candidates: [
          DiscoveredDevice(
            id: 'nearby-fixture',
            name: 'ble_$_serial',
            serviceData: {},
            manufacturerData: Uint8List(0),
            rssi: -50,
            serviceUuids: [],
          )
        ],
        otherDevices: [],
        totalSeen: 1,
        unnamedCount: 0,
      );
}

class _PilotStore extends BlitzDemoStore {
  String? completedId;

  @override
  Future<void> loadFirstRun() async {
    firstRunLoaded = true;
    firstRunComplete = true;
    notifyListeners();
  }

  @override
  Future<bool> finishConsumerSetup(String id) async {
    completedId = id;
    liveMode = true;
    activeChargerId = id;
    liveChargers = [
      BlitzCharger(
        id: id,
        name: 'Pilot-Wallbox',
        model: 'BLITZ 11',
        serial: 'yt0000000000001',
      )
    ];
    notifyListeners();
    return true;
  }
}

void main() {
  testWidgets('Adding a real wallbox from the charger list opens its dashboard',
      (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    final previousBlePlatform = ReactiveBlePlatform.instance;
    ReactiveBlePlatform.instance = _NoHardwareBle();
    addTearDown(() => ReactiveBlePlatform.instance = previousBlePlatform);
    final store = _PilotStore();
    final darkMode = ValueNotifier(true);
    final navigator = GlobalKey<NavigatorState>();
    addTearDown(store.dispose);
    addTearDown(darkMode.dispose);

    await tester.pumpWidget(MaterialApp(
      navigatorKey: navigator,
      home: BlitzShell(store: store, darkMode: darkMode),
    ));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Wallboxen').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Wallbox hinzufügen'));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.byType(BleProvisioningScreen), findsOneWidget);
    expect(find.byType(CheckboxListTile), findsNothing);
    expect(find.text('Bluetooth-Diagnose'), findsOneWidget);

    navigator.currentState!.pop('pilot-charger-id');
    await tester.pumpAndSettle();

    expect(store.completedId, 'pilot-charger-id');
    final dashboard = find.byType(DashboardScreen);
    expect(dashboard, findsOneWidget);
    expect(find.descendant(of: dashboard, matching: find.text('Pilot-Wallbox')),
        findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  }, skip: !BlitzBuildConfig.blePilot || BlitzBuildConfig.demoOnly);

  for (final scenario in [
    'valid session',
    'revoked session',
    'approved reconnect',
    'approved reference without old tokens',
  ]) {
    final revoked = scenario != 'valid session';
    final approved = scenario == 'approved reconnect';
    final missingSession = scenario == 'approved reference without old tokens';
    testWidgets('Opening a known wallbox with $scenario', (tester) async {
      SharedPreferences.setMockInitialValues({
        BlitzDemoStore.firstRunKey: true,
        BlitzDemoStore.offlineModeKey: true,
      });
      FlutterSecureStorage.setMockInitialValues({
        'blitz_ble_serial_v1': _serial,
        'blitz_ble_credential_v1': 'fixture-ble-key',
        if (!missingSession)
          'consumer_session_v1': jsonEncode({
            'accessToken': 'owner-access',
            'refreshToken': 'owner-refresh',
          }),
      });
      final previousBlePlatform = ReactiveBlePlatform.instance;
      ReactiveBlePlatform.instance = _NoHardwareBle();
      addTearDown(() => ReactiveBlePlatform.instance = previousBlePlatform);
      tester.view.physicalSize = const Size(430, 920);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final ble = _NearbyWallbox();
      final calls = <String>[];
      var reconnected = false;
      String? copiedReference;
      if (missingSession) {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.setData') {
              copiedReference = (call.arguments as Map)['text'] as String;
            }
            return null;
          },
        );
        addTearDown(() => tester.binding.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null));
      }
      await http.runWithClient(() async {
        final store = BlitzDemoStore();
        final darkMode = ValueNotifier(true);
        addTearDown(store.dispose);
        addTearDown(darkMode.dispose);
        await tester.pumpWidget(MaterialApp(
          home: BlitzShell(
              store: store, darkMode: darkMode, offlineBleClient: ble),
        ));
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();
        expect(find.byType(OfflineChargerScreen), findsOneWidget);
        expect(find.text('Gerätezugriff bestätigt'), findsOneWidget);
        expect(calls, isEmpty);

        if (revoked) {
          await tester.tap(find.text('Wallbox öffnen'));
          await tester.pumpAndSettle();
        }
        if (missingSession) {
          expect(find.byType(OfflineChargerScreen), findsOneWidget);
          await tester.tap(find.text('Freigabe-Referenz kopieren'));
          await tester.pumpAndSettle();
          expect(copiedReference, hasLength(64));
          expect(ble.connected, isTrue);
          await tester.tap(find.text('Wallbox öffnen'));
          await tester.pumpAndSettle();
        }
        if (revoked && !approved && !missingSession) {
          expect(find.byType(OfflineChargerScreen), findsOneWidget);
          expect(find.byType(BleProvisioningScreen), findsNothing);
          expect(find.text('Zugang wiederherstellen'), findsNothing);
          expect(
              find.text(
                  'Für dieses Gerät fehlt die Online-Freigabe der Wallbox.'),
              findsOneWidget);
          expect(find.text('Gerätezugriff bestätigt'), findsOneWidget);
          expect(find.text('Freigabe-Referenz kopieren'), findsOneWidget);
          expect(ble.connections, 1);
          expect(ble.connected, isTrue);
          expect(store.offlineMode, isTrue);
          expect(calls, [
            '/api/blitz/v1/chargers',
            '/api/blitz/v1/auth/refresh',
            '/api/blitz/v1/auth/app-reconnect',
          ]);
          await tester.pumpWidget(const SizedBox.shrink());
          return;
        }

        if (!revoked) {
          await tester.tap(find.text('Wallbox in der Nähe suchen'));
          await tester.pump();
          expect(find.byType(BluetoothSearchPulse), findsOneWidget);
          ble.finishScan();
          await tester.pumpAndSettle();
          expect(find.text('Online öffnen'), findsOneWidget);
          expect(calls, isEmpty);
          expect(find.byTooltip('Nur per Bluetooth verbinden'), findsOneWidget);
          await tester.tap(find.text(_serial));
          await tester.pumpAndSettle();
        }

        expect(find.byType(OfflineChargerScreen), findsNothing);
        expect(find.byType(BleProvisioningScreen), findsNothing);
        expect(
            find.descendant(
              of: find.byType(DashboardScreen),
              matching: find.text('Eigene Wallbox'),
            ),
            findsOneWidget);
        expect(store.activeChargerId, _chargerId);
        expect(ble.connections, 1);
        expect(store.offlineMode, isFalse);
        expect(calls, contains('/api/blitz/v1/chargers'));
        await store.setOfflineMode(true);
        await tester.pumpWidget(const SizedBox.shrink());
      },
          () => MockClient((req) async {
                final path = req.url.path;
                calls.add(path);
                if (revoked && path == '/api/blitz/v1/auth/refresh') {
                  expect(req.method, 'POST');
                  expect(
                      jsonDecode(req.body), {'refreshToken': 'owner-refresh'});
                  return http.Response('{}', 401);
                }
                if (path == '/api/blitz/v1/auth/app-reconnect') {
                  expect(req.method, 'POST');
                  expect(req.headers['Authorization'], isNull);
                  final request = jsonDecode(req.body) as Map<String, dynamic>;
                  expect(request['serialNumber'], _serial);
                  expect(request['refreshToken'],
                      missingSession ? isNull : 'owner-refresh');
                  final secret = request['requestSecret'] as String;
                  expect(secret, hasLength(43));
                  final matchingReference = missingSession &&
                      copiedReference != null &&
                      copiedReference ==
                          sha256
                              .convert(utf8.encode(
                                  'blitz-app-reconnect-v1/$_serial/$secret'))
                              .toString();
                  if (!approved && !matchingReference)
                    return http.Response('{}', 403);
                  reconnected = true;
                  return http.Response(
                      jsonEncode({
                        'installationId': 'reconnected-installation',
                        'accessToken': 'reconnected-access',
                        'refreshToken': 'reconnected-refresh',
                        'chargerId': _chargerId,
                      }),
                      200);
                }
                expect(
                    req.headers['Authorization'],
                    reconnected
                        ? 'Bearer reconnected-access'
                        : 'Bearer owner-access');
                expect(req.method, 'GET');
                if (revoked &&
                    !reconnected &&
                    path == '/api/blitz/v1/chargers') {
                  return http.Response('{}', 401);
                }
                final body = switch (path) {
                  '/api/blitz/v1/chargers' => {
                      'items': [
                        {
                          'id': _chargerId,
                          'serialNumber': _serial,
                          'name': 'Eigene Wallbox',
                          'maxPowerW': 11000,
                          'installationLimitA': 16,
                          'online': true,
                        }
                      ]
                    },
                  '/api/blitz/v1/sessions' => {'items': []},
                  '/api/blitz/v1/chargers/$_chargerId/live' => {'online': true},
                  _ => fail('Unexpected API call: $path'),
                };
                return http.Response(jsonEncode(body), 200);
              }));
    },
        variant: const TargetPlatformVariant({TargetPlatform.iOS}),
        skip: !BlitzBuildConfig.blePilot || BlitzBuildConfig.demoOnly);
  }
}
