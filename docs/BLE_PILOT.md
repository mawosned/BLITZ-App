# BLiTZ consumer pilot

Choose **Wallbox suchen**, select the wallbox and enter its device key. The
setup QR can prefill the key and match the serial when an approved QR is
available. Use the existing LAN connection or enter the Wi-Fi settings.

**Wallbox verbinden** validates the ChargeVisor WSS target and writes the OCPP
settings with the format confirmed on the updated pilot wallbox. BLiTZ opens
**Start** after ChargeVisor verifies the OCPP boot and completes activation.
The recovery code is stored securely on the phone and available in Settings.

**Bluetooth-Diagnose** shows the sanitized BLE and OCPP log. The most recent
log is also available in Settings. If the device needs inventory approval, the
log can include a phone-scoped setup fingerprint. Support can use it in the
protected ChargeVisor inventory. The log does not include credentials, full
BLE payloads or RFID UIDs.

To add a card, open **Wallboxen → RFID-Karten → Karte anlernen**. Hold the card
against the wallbox within 60 seconds and save it once the app detects it.
The card is added to the selected wallbox's ChargeVisor permissions.

The pilot is validated on the updated sample. Factory firmware, device keys
and the production QR still require confirmation on actual delivered hardware.

Run the consumer tests with `flutter test --dart-define=BLITZ_BLE_PILOT=true --dart-define=BLITZ_LIVE_CONTROLS_ENABLED=true test/commissioning_test.dart test/consumer_controls_test.dart test/consumer_dashboard_navigation_test.dart test/consumer_rfid_panel_test.dart`.

## Historical local pilot notes

# BLITZ BLE commissioning pilot (2026-12-06)

Private repository only. Do not publish the confidential vendor document, keys, or traffic.
Existing UI, demo and separate test backend remain unchanged. The BLE pilot does not use or change Render, ChargeVisor, Neon, or customer data. It does not mark a real charger as registered, create a demo charger as a side effect, or switch to live control after BLE acknowledgement. A later API will verify the actual OCPP BootNotification and ownership.

## Build
- Android: run flutter create . --project-name blitz_app --platforms=android,ios, then python3 scripts/prepare_android_ble.py, flutter pub get, flutter run --dart-define=BLITZ_DEMO_ONLY=true --dart-define=BLITZ_BLE_PILOT=true.
- iOS on Mac: bash scripts/prepare_ios_project.sh, flutter pub get, flutter run --dart-define=BLITZ_DEMO_ONLY=true --dart-define=BLITZ_BLE_PILOT=true.
- TestFlight manual workflow now offers ble-pilot; do not distribute to public/external tester groups. Main-only gate remains in place. No upload is triggered by this branch.
- CI: flutter analyze --no-fatal-infos and flutter test. Pilot requires physical hardware acceptance.

## Supported scope
Real discovery of vendor name format; GATT discovery by FFE0/FFE1 prefixes; subscribe to notifications; Wi-Fi write/read, OCPP write/read, WSS config readback. Ethernet and 4G status can be read; DHCP/static IP, Wi-Fi scanning by the charger, Ethernet preference, Modbus, digital input, PLC and QR payload formats are not documented. No invented commands. Existing simulated setup stays separate.

## Safety / vendor clarifications
- Per-device BLE key must be provided by Flosa. Example key in unit test only. No secret persisted/logged. Read responses may carry passwords: only sanitized network fields and non-secret OCPP fields enter UI.
- MD5 truncation is NOT encryption. Need vendor evidence of authenticated BLE pairing/link security and secure device-specific keys before production. Until then use an isolated test network, sample device and disposable credentials. No actual production rollout.
- Read request examples omit timestamp despite including it in signature; selectable pilot option. Timestamp uses local phone clock; expected timezone/tolerance needs confirmation.
- OCPP signature example matches a space before t; selectable explicit compatibility option. The example JSON appears to contain a trailing space in user; implementation does not add one. Confirm firmware.
- Use discovered full characteristic UUID. Write-with-response and notification/indication required. No guessed fragmentation; if packet exceeds negotiated MTU, stop and request vendor framing. If a timeout occurs, reconnect and read back before retrying.
- WSS only in real pilot. Confirm server_path construction, whether charger appends identity, actual Basic Auth behavior and certificate validation with Flosa. Obtain dedicated manually provisioned ChargeVisor test credentials before write. Do not reuse any installed customer station.

## Test checklist (not yet executed on hardware)
1. Scan and connect a single idle sample; verify permissions/UUID on Android and iPhone.
2. Enter vendor-provided key; read network and OCPP status with explicit protocol options.
3. Set isolated Wi-Fi; verify SSID and status readback. Test Ethernet without guessing IP-setting commands.
4. Save dedicated WSS test station settings; verify readback, disconnect/reconnect, and check BootNotification on ChargeVisor separately.
5. Check wrong key, malformed response, disconnect, denied permission, MTU limit and incorrect Wi-Fi.
6. Only after pass: implement BLITZ API for secure ownership and mobile session, then actual cloud state/control. Retire old backend only after successful migration and backup.


## iOS discovery diagnostics (11 December 2026)
The prior 6-second scan hid every advertisement whose local name did not exactly
match the vendor pattern. The new pilot scans 12 seconds and reports raw
advertisement counts and unnamed devices. An explicit diagnostic option shows
other nearby peripherals to identify a missing/altered name.
The plugin was updated to 5.6.0 for its iOS advertisement local-name preference.
Unrecognized devices cannot be used without explicit owner confirmation and
verification of the documented FFE0/FFE1 GATT service and characteristic.
Scanning alone never writes to the charger. No identifiers leave the app.
On iPhone, use the actual Echte Wallbox einrichten (BLE-Pilot) screen,
not the simulated setup. Check iOS Bluetooth permission and compare with
LightBlue's Peripherals Nearby scan, as pictured in the Flosa spec.

## Real device name variation (11 December 2026)
LightBlue reported a user-owned Flosa sample advertising as
`ble_yt0117226110001`. The vendor V1.0 PDF specifies only `ble_ks`.
Include both exact 15-character serial formats in candidate discovery,
but DO NOT assume the YT variant implements the same GATT protocol until
FFE0 / FFE1 discovery and an authenticated read-only command succeed.
Do not treat the advertised BLE name as a secure claim or proof of ownership.

## Öffnen einer zugeordneten Wallbox

Ein Tipp auf eine gefundene Wallbox prüft zuerst die bestehende ChargeVisor-Freigabe. Die App erneuert eine abgelaufene Sitzung automatisch. Nach einem Widerruf kann der WALECTRA-Support für dieselbe Installation eine zeitlich begrenzte App-Freigabe erteilen. BLiTZ verwendet dann das noch gespeicherte Sitzungstoken, speichert die neue Sitzung und öffnet **Start** für die zugeordnete Wallbox.

Die Freigabe setzt eine aktivierte BLiTZ-Wallbox voraus. Fehlt der alte App-Zugang, erzeugt BLiTZ beim Öffnen eine **Freigabe-Referenz** für den Support. Sende die kopierte Referenz über den bestätigten Support-Kanal. Nach der Freigabe öffnet ein weiterer Tipp auf **Wallbox öffnen** die zugeordnete Box auf demselben iPhone. Der eigentliche Nachweis stammt aus dem sicheren App-Speicher.

Den Backend-Ablauf und die Betriebsprüfung beschreibt das [Support-Runbook für App-Freigaben](https://github.com/mawosned/ChargeVisor-Business-Dev/blob/main/docs/BLITZ-APP-RECONNECT.md).
