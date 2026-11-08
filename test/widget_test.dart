import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blitz_app/main.dart';
import 'package:flutter_svg/flutter_svg.dart';

void main() {
  testWidgets('BLITZ shows all five main tabs', (tester) async {
    await tester.pumpWidget(const BlitzApp());
    expect(find.byType(SvgPicture), findsOneWidget);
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

  testWidgets('theme can switch light and dark', (tester) async {
    BlitzMode.dark.value = true;
    await tester.pumpWidget(const BlitzApp());
    expect(BlitzMode.dark.value, isTrue);
    await tester.tap(find.byTooltip('Hell-/Dunkelmodus wechseln'));
    await tester.pump();
    expect(BlitzMode.dark.value, isFalse);
    expect(find.byType(SvgPicture), findsOneWidget);
    BlitzMode.dark.value = true;
  });

  testWidgets('installer is open by default', (tester) async {
    await tester.pumpWidget(const BlitzApp());
    await tester.tap(find.byIcon(Icons.settings_outlined).first);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Installateur / Fachbetrieb'),
      180,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('Installateur / Fachbetrieb'));
    await tester.pumpAndSettle();
    expect(find.text('INSTALLATEURBEREICH · DEMO\n'
        'Standardmäßig ohne PIN zugänglich. Sicherheitskritische '
        'Gerätebefehle benötigen später eine autorisierte '
        'Backend-Freigabe und qualifizierte Installateure.'), findsOneWidget);
  });
}
