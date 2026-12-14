import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:blitz_app/main.dart';
import 'package:blitz_app/ui/brand.dart';
import 'package:blitz_app/ui/bluetooth_search_pulse.dart';
import 'package:blitz_app/screens/history_screen.dart';
import 'package:blitz_app/screens/chargers_screen.dart';
import 'package:blitz_app/screens/onboarding_screen.dart';
import 'package:blitz_app/models/demo_store.dart';
import 'package:blitz_app/services/session_exports.dart';
import 'package:blitz_app/services/rfid_exports.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({BlitzDemoStore.firstRunKey: true}));

  Future<void> openPairedDemo(WidgetTester tester) async {
    await tester.pumpWidget(const BlitzApp());
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
  }
  test('session history numbers, RFID owners and exports agree', () {
    final store = BlitzDemoStore();
    expect(store.sessions.length, 32);
    final energy = store.sessions.fold<double>(0, (sum, row) => sum + row.kwh);
    expect(energy, closeTo(561, 0.001));
    expect(energy * store.tariff, closeTo(179.52, 0.001));
    for (final session in store.sessions) {
      if (session.user == 'Anna Berger') {
        expect(session.tag, '04C9D12E3');
      } else if (session.user == 'Ben Maier') {
        expect(session.tag, '04A1B2C3D4');
      }
    }
    final rows = SessionExportService.rows(store.sessions, store);
    expect(rows.length, 32);
    expect(SessionExportService.columns,
      containsAll(['Nutzer', 'RFID', 'Dauer (Minuten)', 'Energie (kWh)']));
    expect(rows.first[3], 'Anna Berger');
    expect(rows.first[4], '04C9D12E3');
    store.dispose();
  });

  test('RFID export preserves user names and scopes by charger', () {
    final store = BlitzDemoStore();
    final cards = store.rfids.where(
      (item) => item.chargePointId == store.activeChargerId).toList();
    final csv = RfidExportService.csvText(cards, store);
    expect(csv, contains('Nutzername'));
    expect(csv, contains('RFID-UID'));
    expect(csv, contains('Anna Berger'));
    expect(csv, contains('04C9D12E3'));
    store.selectCharger('BLITZ-22-GARAGE');
    expect(store.rfids.where(
      (item) => item.chargePointId == store.activeChargerId), isEmpty);
    store.dispose();
  });

  testWidgets('first launch finds a dummy charger through animated BLE setup',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(470, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const BlitzApp());
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(find.text('Willkommen bei BLITZ'), findsOneWidget);
    expect(find.text('Über Bluetooth suchen'), findsOneWidget);
    expect(find.text('QR-Code scannen'), findsOneWidget);
    await tester.tap(find.text('Über Bluetooth suchen'));
    await tester.pump();
    expect(find.text('Wallbox wird gesucht'), findsOneWidget);
    expect(find.byType(BluetoothSearchPulse), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await tester.pump();
    expect(find.text('BLITZ gefunden!'), findsOneWidget);
    await tester.tap(find.text('BLITZ verbinden'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1000));
    await tester.pump();
    expect(find.text('BLITZ Zuhause'), findsWidgets);
    expect(find.text('Start'), findsWidgets);
  });

  testWidgets('dashboard has coherent session values and no empty schedule card',
      (tester) async {
    await openPairedDemo(tester);
    expect(find.textContaining('00:19:00'), findsOneWidget);
    expect(find.textContaining('2,30'), findsWidgets);
    expect(find.text('Kein Zeitplan vorhanden'), findsNothing);
    expect(find.textContaining('keine OCPP-Bestätigung'), findsOneWidget);
    expect(find.text('DEMO · Keine echten Messwerte'), findsOneWidget);
  });

  testWidgets('add-charger QR route renders native camera rather than skipping',
      (tester) async {
    await openPairedDemo(tester);
    await tester.tap(find.text('Wallboxen').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Wallbox hinzufügen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('QR-Code scannen'));
    await tester.pump();
    expect(find.byType(MobileScanner), findsOneWidget);
    expect(find.text('Ohne QR-Code fortfahren (Demo)'), findsOneWidget);
  });

  testWidgets('light-mode choice in Settings is saved and reflected in the UI',
      (tester) async {
    tester.view.physicalSize = const Size(470, 1700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await openPairedDemo(tester);
    await tester.tap(find.text('Einstellungen').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Hell'));
    await tester.tap(find.text('Hell'));
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('blitz_dark_mode_v1'), false);
    expect(find.byIcon(Icons.dark_mode_outlined), findsOneWidget);
  });

  testWidgets('BLITZ has the five Base44 navigation areas', (tester) async {
    await openPairedDemo(tester);
    expect(find.byType(BlitzLogo), findsOneWidget);
    expect(find.text('Start'), findsWidgets);
    expect(find.text('Verlauf'), findsWidgets);
    expect(find.text('Zeitplan'), findsWidgets);
    expect(find.text('Wallboxen'), findsWidgets);
    expect(find.text('Einstellungen'), findsWidgets);
    expect(find.text('● DEMO-MODUS'), findsOneWidget);
    expect(find.text('BLITZ Zuhause'), findsWidgets);
  });

  testWidgets('theme changes between dark and light', (tester) async {
    await openPairedDemo(tester);
    expect(find.byIcon(Icons.light_mode_outlined), findsOneWidget);
    await tester.tap(find.byIcon(Icons.light_mode_outlined));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.dark_mode_outlined), findsOneWidget);
    expect(find.byType(BlitzLogo), findsOneWidget);
  });

  testWidgets('history has time periods, filter and CSV', (tester) async {
    tester.view.physicalSize = const Size(470, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await openPairedDemo(tester);
    await tester.tap(find.text('Verlauf').last);
    await tester.pumpAndSettle();
    expect(find.byType(HistoryScreen), findsOneWidget);
    expect(find.text('7 Tage'), findsOneWidget);
    expect(find.text('30 Tage'), findsWidgets);
    expect(find.text('Jahr'), findsOneWidget);
    expect(find.text('CSV'), findsOneWidget);
  });

  testWidgets('navigation footer fills phone width without floating corners',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await openPairedDemo(tester);
    final footer = tester.getRect(find.byKey(const ValueKey('blitz-footer')));
    expect(footer.left, 0);
    expect(footer.right, 390);
    final container = tester.widget<Container>(
      find.byKey(const ValueKey('blitz-footer')));
    final decoration = container.decoration! as BoxDecoration;
    expect(decoration.borderRadius, isNull);
  });

  testWidgets('ownership transfer is not a prominent or executable button',
      (tester) async {
    tester.view.physicalSize = const Size(470, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await openPairedDemo(tester);
    await tester.tap(find.text('Wallboxen').last);
    await tester.pumpAndSettle();
    expect(find.text('Eigentum übertragen'), findsNothing);
    await tester.tap(find.byTooltip('Geräteeinstellungen').first);
    await tester.pumpAndSettle();
    expect(find.text('Wallbox übertragen'), findsOneWidget);
    final action = tester.widget<ListTile>(
      find.widgetWithText(ListTile, 'Wallbox übertragen'));
    expect(action.enabled, isFalse);
  });

  testWidgets('onboarding has 11 steps and nearby device option', (tester) async {
    await openPairedDemo(tester);
    await tester.tap(find.text('Wallboxen').last);
    await tester.pumpAndSettle();
    expect(find.byType(ChargersScreen), findsOneWidget);
    await tester.tap(find.text('Wallbox hinzufügen'));
    await tester.pumpAndSettle();
    expect(find.byType(OnboardingScreen), findsOneWidget);
    expect(find.text('SCHRITT 1 VON 11'), findsOneWidget);
    expect(find.text('Wallbox in der Nähe finden'), findsOneWidget);
  });

  testWidgets('installer is open by default', (tester) async {
    tester.view.physicalSize = const Size(470, 2300);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await openPairedDemo(tester);
    await tester.tap(find.text('Einstellungen').last);
    await tester.pumpAndSettle();
    expect(find.text('Installer-Einstellungen'), findsOneWidget);
    await tester.tap(find.text('Installer-Einstellungen'));
    await tester.pumpAndSettle();
    expect(find.text('Installer / Fachbetrieb'), findsOneWidget);
    expect(find.text('Netzwerk'), findsWidgets);
    expect(find.text('Diagnose'), findsWidgets);
  });
}
