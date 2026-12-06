# BLITZ App

Native Flutter application for BLITZ EV charging stations.

**Status:** existing UI and separate staging controls; real local BLE commissioning pilot is available only in explicitly enabled builds. No production Flosa validation or ChargeVisor Consumer API yet. See [BLE pilot](docs/BLE_PILOT.md).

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
