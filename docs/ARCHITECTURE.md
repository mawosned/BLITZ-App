# BLITZ architecture

The Flutter app is a native iOS/Android client.

- UI: five tabs, RFID, schedules and charger wizard.
- Provisioning (future): phone Bluetooth GATT ↔ BLITZ charger.
- HTTPS mobile API (future): authenticated end-user or installer.
- Existing Walectra backend: FastAPI + PostgreSQL + OCPP 1.6J WSS.
- BLE onboarding must request per-device credentials from a secure claim API and write them only to the intended charger.
- After provisioning, charger ↔ backend stays online over OCPP independent of the phone.

**Do not embed the current backend tenant-admin X-API-Key into a distributed phone app.**

Before using real hardware:
1. Flosa BLE protocol UUIDs, message format, pairing/auth and app binding.
2. Native iOS/Android BLE permissions, hardware tests and QR proof-of-possession.
3. Secure end-user auth, ownership, installer roles and device claiming API.
4. Link app sessions/history/RFID/CSV to tenant-scoped data through authorized user APIs.
5. Test actual charge control and electrical safety; do not mistake OCPP Accepted for physical charging.
6. Load test backend for 500–5,000 WebSocket connections and implement reliable distributed routing.
