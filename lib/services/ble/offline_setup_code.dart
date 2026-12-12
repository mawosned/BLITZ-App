import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Proposed versioned commissioning QR format, not a Flosa production format.
/// Example structure (NOT a real credential):
/// blitz://setup?v=1&sn=yt0117226110001&key=<device-credential>
/// The factory MUST encode the exact key already provisioned into this device.
/// Never print, log, transmit or persist the original QR payload.
class OfflineSetupCode {
  const OfflineSetupCode({required this.serial, required this.bleKey});
  final String serial;
  final String bleKey;

  static OfflineSetupCode? tryParse(String value) {
    if (value.length > 1024) return null;
    final Uri uri;
    try {
      uri = Uri.parse(value);
    } on FormatException {
      return null;
    }
    if (uri.scheme != 'blitz' || uri.host != 'setup' ||
        uri.queryParameters['v'] != '1') return null;
    final rawSerial = uri.queryParameters['sn']?.trim().toLowerCase() ?? '';
    final serial = rawSerial.startsWith('ble_') ? rawSerial.substring(4) : rawSerial;
    // Consistent with Flosa KS / YT advertising identifiers observed on samples.
    if (!RegExp(r'^(ks|yt)[0-9]{13}$').hasMatch(serial)) return null;
    final key = uri.queryParameters['key'] ?? '';
    if (key.isEmpty || key.length > 128 ||
        key.runes.any((r) => r < 33 || r > 126)) return null;
    return OfflineSetupCode(serial: serial, bleKey: key);
  }
}

/// Save the credential in iOS Keychain / Android secure storage so a customer
/// scans the commissioning card only once. Nothing goes to Flosa or Walectra.
class OfflineSetupCredentials {
  OfflineSetupCredentials({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();
  final FlutterSecureStorage _storage;

  static const _serialKey = 'blitz_ble_serial_v1';
  static const _passwordKey = 'blitz_ble_credential_v1';

  Future<OfflineSetupCode?> read() async {
    final serial = await _storage.read(key: _serialKey);
    final key = await _storage.read(key: _passwordKey);
    if (serial == null || key == null) return null;
    return OfflineSetupCode.tryParse(
      Uri(scheme: 'blitz', host: 'setup',
        queryParameters: {'v': '1', 'sn': serial, 'key': key}).toString());
  }

  Future<void> save(OfflineSetupCode code) async {
    await _storage.write(key: _passwordKey, value: code.bleKey);
    await _storage.write(key: _serialKey, value: code.serial);
  }

  Future<void> clear() async {
    await _storage.delete(key: _serialKey);
    await _storage.delete(key: _passwordKey);
  }
}
