import 'dart:convert';

import 'package:blitz_app/services/consumer_api.dart';
import 'package:blitz_app/ui/consumer_rfid_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets('RFID learning waits for a scan then saves the captured card',
      (tester) async {
    FlutterSecureStorage.setMockInitialValues({
      'consumer_session_v1': '{"accessToken":"fixture","refreshToken":"r"}',
    });
    var statusPolls = 0;
    var saved = false;
    final api = ConsumerApi(client: MockClient((request) async {
      expect(request.headers['Authorization'], 'Bearer fixture');
      final path = request.url.path;
      if (path.endsWith('/learn')) {
        expect(request.method, 'POST');
        return http.Response('{"id":"learn-1"}', 200);
      }
      if (path.endsWith('/learn/learn-1')) {
        expect(request.method, 'GET');
        statusPolls++;
        return http.Response(
            jsonEncode({
              'status': statusPolls == 1 ? 'waiting' : 'captured',
            }),
            200);
      }
      expect(path, endsWith('/chargers/sample/rfid'));
      if (request.method == 'POST') {
        expect(jsonDecode(request.body),
            {'learnId': 'learn-1', 'label': 'Garage'});
        saved = true;
        return http.Response('{"id":"card-1"}', 200);
      }
      expect(request.method, 'GET');
      return http.Response(
          jsonEncode({
            'items': [
              if (saved) {'id': 'card-1', 'label': 'Garage', 'enabled': true},
            ]
          }),
          200);
    }));
    addTearDown(api.dispose);

    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
      body: ConsumerRfidPanel(chargerId: 'sample', api: api),
    )));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Karte anlernen'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Halte die Karte'), findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Karte erkannt.'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'Garage');
    await tester.pump();
    await tester.tap(find.text('Karte speichern'));
    await tester.pumpAndSettle();
    expect(saved, true);
    expect(find.widgetWithText(SwitchListTile, 'Garage'), findsOneWidget);
  });
}
