import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:blitz_app/models/demo_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('first launch requires setup and reconnects demo on restart', () async {
    final store = BlitzDemoStore();
    await store.loadFirstRun();
    expect(store.firstRunLoaded, true);
    expect(store.firstRunComplete, false);

    await store.finishFirstRun();
    expect(store.firstRunComplete, true);
    expect(store.activeChargerId, 'BLITZ-11-ZUHAUSE');

    final restarted = BlitzDemoStore();
    await restarted.loadFirstRun();
    expect(restarted.firstRunComplete, true);
    await restarted.replayFirstRun();
    expect(restarted.firstRunComplete, false);

    final again = BlitzDemoStore();
    await again.loadFirstRun();
    expect(again.firstRunComplete, false);
    store.dispose();
    restarted.dispose();
    again.dispose();
  });

  test('demo amperes are whole steps on the 6–16 A interval', () {
    final store = BlitzDemoStore();
    store.setCurrent(10);
    expect(store.currentAmps, 10);
    expect(store.currentAmps - 6, 4); // 40% of a 6..16 A range
    store.setCurrent(11.4);
    expect(store.currentAmps, 11);
    store.setCurrent(11.6);
    expect(store.currentAmps, 12);
    store.dispose();
  });
}
