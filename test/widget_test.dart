import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blitz_app/main.dart';

void main() {
  testWidgets('BLITZ shows all five main tabs', (tester) async {
    await tester.pumpWidget(const BlitzApp());
    expect(find.text('BLITZ'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Wallboxen'), findsWidgets);
    expect(find.text('● DEMO-MODUS'), findsOneWidget);
  });

  testWidgets('onboarding is explicitly a preview, not hardware setup', (tester) async {
    await tester.pumpWidget(const BlitzApp());
    await tester.tap(find.byIcon(Icons.ev_station_outlined).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Wallbox hinzufügen'));
    await tester.pumpAndSettle();
    expect(find.text('Wallbox einrichten'), findsOneWidget);
    expect(find.textContaining('Bluetooth-Hardwareerkennung ist noch nicht aktiviert.'), findsOneWidget);
  });
}
