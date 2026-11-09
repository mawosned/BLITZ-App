import 'package:flutter_test/flutter_test.dart';
import 'package:blitz_app/models/demo_store.dart';

void main() {
  test('16A maps to 11.04 kW and current limit changes power', () {
    final store = BlitzDemoStore();
    expect(store.targetPowerKw, closeTo(11.0, .05));
    store.toggleCharging();
    expect(store.displayedPowerKw, closeTo(11.0, .05));
    store.setCurrent(10);
    expect(store.currentAmps, 10);
    expect(store.displayedPowerKw, closeTo(6.9, .001));
    expect(store.chargingCurve.last.kw, closeTo(6.9, .001));
    expect(store.chargingCurve[store.chargingCurve.length - 2].kw,
      closeTo(11.0, .05));
    store.toggleCharging();
    expect(store.displayedPowerKw, 0);
    store.dispose();
  });

  test('power is zero while stopped and charger limit applies', () {
    final store = BlitzDemoStore();
    expect(store.displayedPowerKw, 0);
    store.setCurrent(6);
    expect(store.targetPowerKw, closeTo(4.14, .001));
    store.setCurrent(16);
    expect(store.targetPowerKw, closeTo(11.0, .05));
    store.dispose();
  });
}
