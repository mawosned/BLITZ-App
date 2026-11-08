/// Contracts only. Flosa BLE GATT UUIDs, framing and authentication pending.
/// Never generate or guess BLE commands without the official device documentation.
class NearbyCharger {
  const NearbyCharger({required this.serialNumber, required this.displayName});
  final String serialNumber;
  final String displayName;
}

class ProvisioningCredentials {
  const ProvisioningCredentials({
    required this.chargePointId,
    required this.ocppUrl,
    required this.devicePassword,
  });
  final String chargePointId;
  final Uri ocppUrl;
  final String devicePassword;
}

abstract interface class ChargerProvisioner {
  Future<List<NearbyCharger>> discover();
  Future<void> connect(String serialNumber);
  Future<void> setWifi(String ssid, String password);
  Future<void> setEthernet();
  Future<void> setOcpp(ProvisioningCredentials credentials);
  Future<void> disconnect();
}

abstract interface class EnrollmentApi {
  /// Claim requires authenticated owner and physical proof of possession.
  Future<ProvisioningCredentials> claim(String serialNumber, String claimProof);
  Future<bool> confirmConnected(String chargePointId);
}

/// No fake hardware side effects.
class FlosaBleNotImplemented implements ChargerProvisioner {
  Never unsupported() => throw UnsupportedError('Flosa BLE specification not received');

  @override
  Future<List<NearbyCharger>> discover() async => unsupported();
  @override
  Future<void> connect(String serialNumber) async => unsupported();
  @override
  Future<void> setWifi(String ssid, String password) async => unsupported();
  @override
  Future<void> setEthernet() async => unsupported();
  @override
  Future<void> setOcpp(ProvisioningCredentials credentials) async => unsupported();
  @override
  Future<void> disconnect() async => unsupported();
}
