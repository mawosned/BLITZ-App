# BLITZ Flutter — Base44 / PowerPoint parity map

Source: owner's 5-slide `blitz-APP.pptx` with 15 screenshots.
Additional requirements preserved from the Base44 discussions on 2–7 November 2026.
The screenshot files are reference images, **not a functioning app**.

| Reference | Flutter implementation | Demo behaviour / gap |
| --- | --- | --- |
| Slide 1 — Start | Mint-highlight gradient charger card, selected charger, kW display, animated charging curve, meter values, OCPP/network/load states, current slider, next schedule, main navigation | Charging and readings simulated; controls must not reach hardware |
| Slide 1 — Verlauf | 7/30 days/year, custom date interval, charger/user/RFID filtering, energy/cost/duration stats, day chart and session list, CSV columns including username and RFID | CSV and XLSX downloads both use the exact date/user/RFID/charger filters; demo data only |
| Slide 1 — Zeitplan | Next session, informational card, empty state, dialog for day/time, enable/disable/delete | Schedules in memory only; backend scheduling not yet implemented |
| Slide 2 — Wallboxen | Multiple charger cards, activate/rename/remove, ownership transfer explanatory dialog, RFID cards + assignment | Safe ownership transfer remains backend work |
| Slide 2/3 — Wallbox einrichten | Eleven stage wizard: BLE or QR start, device discovery, connection, WiFi/Ethernet, DHCP/static, OCPP review, backend claim, confirmation | No real BLE or QR discovery until Flosa protocol/SDK arrives; stages clearly labelled simulated |
| Slide 4 — Einstellungen | Language selector, tariff with costs, dark/light themes, demo reset, owner/access, installer settings, imprint; Walectra mentioned in imprint/contact only | English strings and persistent preferences still to be developed |
| Slide 5 — Installer | Network, OCPP, Modbus TCP/RTU, digital input, PLC / ISO 15118 and diagnostics tabs | No hardware writes and no unverified feature claims |
| Additional | Real white/black translucent BLITZ brand SVG and animated curve | Graphic traced from provided logo, to be compared visually |
| Access | Installer open by default, optional user PIN | PIN demo is in-memory only. Real account recovery needs server-side process; no global `0000` backdoor |

## Critical production dependencies

1. Flosa BLE UUIDs and message schema; security pairing and account claim.
2. Backend per-device provisioning with manufacturer identity and secure claim proof.
3. Proper end-user auth and charger roles; admin tenant API key must **never** be bundled in the mobile app.
4. OCPP remote control must confirm physical result, not only `Accepted`.
5. Live charging curve must use real meter values, timestamps and a stable data-refresh mechanism.
6. E2E tests on actual iOS and Android devices and BLE hardware.
7. CSV/XLSX native file download/share, persistent history, schedule execution and localization.
8. Load testing 500–5,000 active WebSockets, with durable routing and database migrations.

**All user-facing data in this branch is simulated. Do not describe the UI as connected to a real device.**

## Visual and functional parity refresh

- Added layered turquoise radial glow and linear-gradient cards matching the owner's Base44 PowerPoint.
- The 32 demo sessions total 561.0 kWh, and statistics, graph, filters and CSV/XLSX derive from the same records.
- Start/stop simulates elapsed charging time, energy and an animated kW curve, and saves completed demo sessions.
- RFID list is scoped to the selected charger. CSV includes device, RFID UID, card label, user name, type and enabled.
- 11-step QR/BLE onboarding supports WLAN/Ethernet, DHCP/static and explicit demo network failure.
- Only the BLITZ logo is used as display branding; Walectra is in the imprint.

**Not production-ready:** BLE GATT documentation from Flosa, real QR/native hardware permissions, secure per-device ownership claims, authenticated end-user backend API, real load scheduling, robust installer recovery, complete English localization, pixel-by-pixel screenshot verification and scalability/load testing.
