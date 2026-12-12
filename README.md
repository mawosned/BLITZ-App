# BLITZ App

Native Flutter application for BLITZ EV charging stations.

**Status**

The internal consumer-pilot supports account-free commissioning with the ChargeVisor BLE inventory contract. Deployment and physical Flosa qualification are pending. See [BLE pilot](docs/BLE_PILOT.md).

Design reference: `blitz-APP.pptx` (provided by owner).

## Run

```bash
flutter create . --project-name blitz_app --platforms=android,ios
flutter pub get
flutter analyze
flutter test
flutter run
```

For native iOS builds use macOS and Xcode. Do not embed tenant administrator API secrets in mobile code.
