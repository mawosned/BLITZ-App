# BLITZ Live-Readonly TestFlight Operator Pilot

## Purpose
Existing colleagues remain on the **demo** binary, while the owner/operator can
install a separate build of the same app with access to *read-only* Walectra
staging data. No hardware commands in either variant.

## Build mode
The manual GitHub Actions workflow `.github/workflows/testflight-upload.yml`
now accepts `app_mode`:
- `demo` (default): `BLITZ_DEMO_ONLY=true`, no staging login or connection.
- `live-readonly`: `BLITZ_DEMO_ONLY=false`, adds Settings > Walectra-Testserver
  password login. Start/stop/current-limit commands stay disabled via
  `BLITZ_LIVE_CONTROLS_ENABLED=false`. The API transport enforces this, not just
  the UI.

Both builds use the existing App Store Connect BLITZ app and bundle ID.
Building and uploading the IPA **does not automatically assign it to an
external group**. Carefully check TestFlight group settings before distribution.

## Distribution separation
1. In App Store Connect > BLITZ > TestFlight, keep the current `Blitz-Rules-Ext`
   group on its already approved DEMO build. Do not assign the owner live-readonly
   build to that group.
2. In the internal `Blitz-Rules` group, disable **automatic distribution**
   if other internal testers are in it. Ideally create a separate internal
   group `BLITZ Live Pilot`, with **only the owner**.
3. Choose manual Build addition to that pilot group only after Apple's
   standard build processing. Internal TestFlight builds do not require
   the additional external beta-app review.
4. Other users remain on the demo binary; their lack of operator credentials
   also prevents staging access if they later install a live-capable binary.

## Backend must be ready
The Walectra staging OCPP server (Render service `walectra-ocpp-staging`)
needs a single **read-only staging operator**, and an explicit charger ID
allowlist such as `WAL-TEST-001`:
- `WALECTRA_APP_OPERATOR_PASSWORD_HASH` (PBKDF2 digest, NOT plaintext)
- `WALECTRA_APP_SESSION_SECRET` (32+ random characters)
- `WALECTRA_APP_ALLOWED_CP_IDS=WAL-TEST-001` (do not use `*`)
- `WALECTRA_APP_TENANT=walectra-test` (match actual tenant)

Do not share the operator password in screenshots, GitHub, or chats.
Check the password and allowlist are actually configured in Render before
trying to log in. The app requests `POST /app/v1/login` and then tenant-
and-allowlist-filtered `GET /app/v1/chargers`, `/sessions` and
`/chargers/{cp_id}/live`.

If `/app/v1/login` responds HTTP 503, the backend setup is not complete.
**Do not deploy/restart the OCPP backend during a live charging session; a
deployment disconnects OCPP WebSockets.**

## Test sequence
1. Confirm the physical wallbox is already connected to the staging server
   under the expected charge point ID. The iPhone does NOT pair over Bluetooth;
   it reads the server's allowlisted device.
2. On owner's iPhone launch live-readonly build; Settings > Walectra-Testserver >
   log in with operator password.
3. Confirm charger ID and online state are genuine; check that sessions
   correspond to the right RFID and charge point, and that open sessions are
   never reported as completed for billing.
4. Check Live history and exports. Use the standard `Testserver trennen`
   button to return to simulated demo sessions.
5. Start/stop/current-control must remain disabled. No customer accounts exist
   yet. Later add per-user identities, charger ownership ACLs, revocation and
   audit logging before enabling multiple colleagues' real chargers.

## Not production ready
The backend currently uses ONE staging operator password for allowlisted
chargers, not per-user accounts or permissions. This is sufficient for a
single authorized operator's private read test, not for external user rollout.
