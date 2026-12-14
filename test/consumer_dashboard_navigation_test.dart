import 'package:blitz_app/config/build_config.dart';
import 'package:blitz_app/main.dart';
import 'package:blitz_app/models/demo_store.dart';
import 'package:blitz_app/screens/ble_provisioning_screen.dart';
import 'package:blitz_app/screens/dashboard_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

class _NoHardwareBle extends ReactiveBlePlatform {
  @override
  Future<void> initialize() async {}

  @override
  Stream<BleStatus> get bleStatusStream => Stream.value(BleStatus.ready);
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
}
