import 'package:flutter_test/flutter_test.dart';
import 'package:blitz_app/services/ble/offline_setup_code.dart';

void main() {
  test('versioned setup QR matches the charger serial', () {
    final code = OfflineSetupCode.tryParse(
      'blitz://setup?v=1&sn=YT0117226110001&key=aB8%21%26%2Btest');
    expect(code, isNotNull);
    expect(code!.serial, 'yt0117226110001');
    expect(code.bleKey, 'aB8!&+test');
  });

  test('a QR without credential is never authenticated', () {
    expect(OfflineSetupCode.tryParse(
      'blitz://setup?v=1&sn=yt0117226110001'), isNull);
    expect(OfflineSetupCode.tryParse(
      'blitz://setup?v=1&sn=yt0117226110001&key='), isNull);
    expect(OfflineSetupCode.tryParse(
      'blitz://setup?v=2&sn=yt0117226110001&key=secret'), isNull);
    expect(OfflineSetupCode.tryParse(
      'https://other.invalid/?sn=yt0117226110001&key=secret'), isNull);
    expect(OfflineSetupCode.tryParse(
      'blitz://setup?v=1&sn=not-a-charger&key=secret'), isNull);
  });

  test('QR cannot carry control characters or huge secrets', () {
    expect(OfflineSetupCode.tryParse(
      'blitz://setup?v=1&sn=ks0117226110001&key=a%0Ab'), isNull);
    expect(OfflineSetupCode.tryParse(
      'blitz://setup?v=1&sn=ks0117226110001&key=${List.filled(129, 'x').join()}'), isNull);
  });
}
