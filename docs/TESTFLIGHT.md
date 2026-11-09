# BLITZ iOS TestFlight Demo

## What colleagues are testing

The TestFlight release is compiled with `--dart-define=BLITZ_DEMO_ONLY=true`.
It starts in **demo mode** and explicitly refuses:
- Connection to the Walectra OCPP staging server.
- RemoteStart/RemoteStop of real chargers.

All demo wallboxes, RFID cards, charging sessions and the charging curve are
simulated. CSV, XLSX and PDF exports are UI demo data, not metrology evidence.

The web preview and normal development builds are not affected by this flag.

## 1. Verify the native iOS build

On the GitHub repository, open Actions > **iOS TestFlight Demo - unsigned build**.
Run the workflow (or open the latest run from the PR). It provisions a macOS
runner with Flutter and Xcode, generates the native iOS Runner, analyzes and tests
the app, then compiles an unsigned release build.

**An unsigned build is NOT installable through TestFlight.**

Bundle ID reserved for this app: `de.walectra.blitz`.
App display name: **BLITZ**. Version: `0.1.0` (build number increments per run).

Do not register a different bundle ID without adjusting the generator,
signing profile, GitHub workflow and App Store Connect configuration together.

## 2. Create the Apple app once

Use the existing paid Walectra Apple Developer account. In
https://appstoreconnect.apple.com/ :

1. Check the developer agreements are accepted and the team membership is active.
2. In Certificates, Identifiers & Profiles create an explicit App ID for
   `de.walectra.blitz` (iOS).
3. Under Apps, add a new iOS app with name **BLITZ** and that bundle ID.
   Pick an appropriate unique SKU, such as `WALECTRA-BLITZ-IOS`.
4. Confirm the Apple Team ID, which must match the distribution certificate
   and provisioning profile.
5. Create an **Apple Distribution** signing certificate and an **App Store**
   provisioning profile for `de.walectra.blitz`.
6. In App Store Connect > Users and Access > Integrations > App Store Connect API,
   create a team API key with permissions sufficient to upload builds.

Do not paste the private key or signing certificate into chat or commit them
to GitHub. The certificates, provisioning profile and API key must be managed
as confidential credentials. If creating a certificate from a Windows machine
without a local keychain, use Apple-supported steps to generate a CSR/private key
securely, or do the signing setup on a Mac.

## 3. Enable secure GitHub publishing

GitHub repository > Settings > Environments: create `testflight` and protect
it with a required reviewer so uploads occur only after an explicit decision.

Add the following **environment secrets**, never repository code:

| Name | Value |
| --- | --- |
| `APPLE_TEAM_ID` | Apple Developer Team ID |
| `IOS_CERTIFICATE_P12_BASE64` | Base64-encoded exported Apple Distribution .p12 |
| `IOS_CERTIFICATE_PASSWORD` | Password protecting the .p12 |
| `IOS_PROFILE_BASE64` | Base64-encoded App Store .mobileprovision |
| `IOS_KEYCHAIN_PASSWORD` | New random ephemeral keychain password |
| `ASC_KEY_ID` | App Store Connect API key ID |
| `ASC_ISSUER_ID` | App Store Connect issuer ID |
| `ASC_PRIVATE_KEY_BASE64` | Base64-encoded .p8 API private key |

The private key is downloaded only once from Apple. Store it securely.

Use GitHub Actions > **Publish BLITZ demo to TestFlight (manual)** > Run workflow
from `main`. This should generate, sign, export and upload a demo-only IPA.
Review the build status in App Store Connect > BLITZ > TestFlight.

The signed uploader is intentionally **not triggered automatically** on commits.

## 4. Add the colleagues

If colleagues already have suitable App Store Connect roles, create an
**Internal Testing** group named `Walectra BLITZ Team`. Up to 100 internal
testers can participate.

If colleagues should not have App Store Connect access, create an
**External Testing** group named `BLITZ Demo Team`. The first build may
require TestFlight Beta App Review. Invite testers by email or a private link,
then install via the TestFlight iPhone app.

Suggested testing instructions:
- Navigate all tabs, compare the visual design.
- Simulate charging start/stop and amperage changes.
- Check RFID list, sessions, time range and CSV/XLSX/PDF exports.
- Report bugs with screenshots and device/iOS version.
- No real hardware is connected in this beta.

## Before public App Store submission

The demo is NOT a customer-ready product. App privacy details, legal imprint,
reliable iOS-native file export, customer identity, security, support and
functional charger provisioning remain incomplete. Apple can reject incomplete
apps or demos that misrepresent features.

Official references:
- https://docs.flutter.dev/deployment/ios
- https://developer.apple.com/help/app-store-connect/test-a-beta-version/testflight-overview/
- https://developer.apple.com/help/app-store-connect/test-a-beta-version/add-internal-testers/
