import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blitz_app/models/demo_store.dart';
import 'package:blitz_app/ui/daily_energy_chart.dart';

BlitzSession session(int day, double kwh, {int hour = 10}) => BlitzSession(
  date: DateTime(2026, 11, day, hour),
  user: 'Test', tag: '', chargerId: 'BLITZ-11-ZUHAUSE',
  kwh: kwh, durationMinutes: 40,
);

void main() {
  test('daily totals group filtered sessions by calendar day', () {
    final totals = dailyEnergyTotals([
      session(1, 1.2), session(1, 2.3, hour: 18),
      session(3, .01),
      session(8, 99),
    ], DateTime(2026, 11, 1), DateTime(2026, 11, 3));
    expect(totals.length, 3);
    expect(totals[0].date, DateTime(2026, 11, 1));
    expect(totals[0].kwh, closeTo(3.5, .0001));
    expect(totals[1].kwh, 0);
    expect(totals[2].kwh, closeTo(.01, .0001));
  });

  testWidgets('tapping and horizontal scrubbing select real day totals',
      (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: Scaffold(
      body: DailyEnergyChart(
        from: DateTime(2026, 11, 1),
        to: DateTime(2026, 11, 3),
        sessions: [session(1, 1.2), session(2, 3.5)],
      ),
    )));
    expect(find.text('3,50 kWh'), findsOneWidget);
    final rect = tester.getRect(find.byKey(const ValueKey('daily-energy-bars')));
    await tester.tapAt(Offset(rect.left + rect.width / 6, rect.center.dy));
    await tester.pumpAndSettle();
    expect(find.text('1,20 kWh'), findsOneWidget);
    expect(find.text('1. November 2026'), findsOneWidget);

    final gesture = await tester.startGesture(
      Offset(rect.left + rect.width / 6, rect.center.dy));
    await gesture.moveBy(Offset(rect.width / 3, 0));
    await tester.pumpAndSettle();
    expect(find.text('3,50 kWh'), findsOneWidget);
    expect(find.text('2. November 2026'), findsOneWidget);
    await gesture.up();
  });

  test('online connection fallback never claims charger is ready', () {
    final store = BlitzDemoStore();
    final demo = store.chargers.first;
    expect(store.chargerStatusLabel(demo), 'BEREIT');
    store.toggleCharging();
    expect(store.chargerStatusLabel(demo), 'LÄDT');
    store.toggleCharging();
    store.liveMode = true;
    final live = BlitzCharger(
      id: 'TEST', name: 'Live', model: 'OCPP', serial: '123', online: true);
    expect(store.chargerStatusLabel(live), 'ONLINE');
    expect(store.chargerState(live), ChargerDisplayState.connected);
    live.ocppStatus = 'Available';
    expect(store.chargerStatusLabel(live), 'BEREIT');
    live.ocppStatus = 'SuspendedEVSE';
    expect(store.chargerStatusLabel(live), 'PAUSIERT');
    live.ocppStatus = 'Faulted';
    expect(store.chargerStatusLabel(live), 'FEHLER');
    live.ocppStatus = 'Unavailable';
    expect(store.chargerStatusLabel(live), 'NICHT VERFÜGBAR');
    expect(live.online, true);
    live.ocppStatus = null;
    expect(store.chargerStatusLabel(live), 'ONLINE');
    live.online = false;
    expect(store.chargerStatusLabel(live), 'OFFLINE');
    store.dispose();
  });
}
