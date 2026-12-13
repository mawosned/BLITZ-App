# ChargeVisor consumer pilot

Use the TestFlight consumer-pilot build with the compatible BLE inventory backend. Keep the sample idle. Select the BLE device and use its device key. If the router lists an active connection, read network status and skip Wi-Fi writes. An SSID or an undocumented CMD 0 response alone cannot confirm association.

For a sample with a shared or weak key, open **Diagnose für Mustergeräte → Einrichtungskennung anzeigen**. The operator binds this installation fingerprint to the device in the protected ChargeVisor inventory. This value is a hash, never the commissioning secret. A new phone needs a new approval before first activation. Use the recovery process for an already activated device.

**Automatisch verbinden** calls provisioning/start with a device proof. The phone needs no portal account. The app validates the WSS endpoint against `/ocpp/{username}`. Following the YclCharge URL preview, it sends only `ocpp` as server_path and the identity as server_user. This path convention requires confirmation on the actual firmware. The app checks existing settings, writes at most once per attempt and checks the authenticated boot independently of BLE readback.

**Protokoll-Kompatibilität (Test) → OCPP-Schreibformat** offers the YclCharge format and the vendor protocol V1.0 variant. V1.0 sends the port as text, omits the OCPP version field, and includes a space before the timestamp in the signature input. The device identity remains exact. The chosen format applies to CMD 34 only. Verify support on the target firmware and confirm ChargeVisor receives a boot before enabling control.

The **OCPP in 20-Byte-Blöcken senden** switch applies the Android app's
small-packet transport to CMD 34. It is off by default. Keep the selected
write format for a controlled comparison. The app waits for each GATT write
acknowledgement, stops on a reply before the last block and disconnects
after an incomplete transfer. After a full write, the app checks the reply,
reads the settings back and checks ChargeVisor boot as usual.

Open **Bluetooth- und OCPP-Diagnose** to distinguish credential retrieval, GATT write confirmation, CMD 35, CMD 37 field comparison and ChargeVisor boot. An unexpected reply such as CMD 0 triggers a readback while connected. A disconnect after the write still allows server verification. Password masking can prevent a complete local comparison. Only fixed field labels and status metadata appear in the report. After interruption use **Verbindungsstatus prüfen** before repeating writes. Save the recovery code privately. Firmware-specific command qualification is still mandatory.

Run the additional consumer tests with `flutter test --dart-define=BLITZ_BLE_PILOT=true --dart-define=BLITZ_LIVE_CONTROLS_ENABLED=true test/commissioning_test.dart test/consumer_controls_test.dart test/flosa_protocol_test.dart`.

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
