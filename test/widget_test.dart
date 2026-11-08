import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blitz_app/main.dart';
import 'package:blitz_app/ui/brand.dart';
import 'package:blitz_app/screens/history_screen.dart';
import 'package:blitz_app/screens/chargers_screen.dart';
import 'package:blitz_app/screens/onboarding_screen.dart';

void main() {
  testWidgets('BLITZ has the five Base44 navigation areas', (tester) async {
    await tester.pumpWidget(const BlitzApp());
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
    await tester.pumpWidget(const BlitzApp());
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
    await tester.pumpWidget(const BlitzApp());
    await tester.tap(find.text('Verlauf').last);
    await tester.pumpAndSettle();
    expect(find.byType(HistoryScreen), findsOneWidget);
    expect(find.text('7 Tage'), findsOneWidget);
    expect(find.text('30 Tage'), findsWidgets);
    expect(find.text('Jahr'), findsOneWidget);
    expect(find.text('CSV'), findsOneWidget);
  });

  testWidgets('onboarding has 11 steps and nearby device option', (tester) async {
    await tester.pumpWidget(const BlitzApp());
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
    await tester.pumpWidget(const BlitzApp());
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
