import 'package:flutter/foundation.dart' show kIsWeb;

/// Compile-time switches. Demo builds cannot open the staging network connection
/// or send any OCPP commands, regardless of UI navigation.
class BlitzBuildConfig {
  // Explicit private commissioning pilot; ordinary demo/live builds stay unchanged.
  static const blePilot = bool.fromEnvironment('BLITZ_BLE_PILOT', defaultValue: false);
  static const demoOnly = bool.fromEnvironment(
    'BLITZ_DEMO_ONLY', defaultValue: false);

  // Web preview is for authenticated staging hardware tests; enable its\n  // controls by default. Mobile release builds remain opt-in via dart-define.\n  // Server-side operator auth, tenant allowlist and command limits still apply.
  static const liveControlsEnabled = bool.fromEnvironment(
    'BLITZ_LIVE_CONTROLS_ENABLED', defaultValue: kIsWeb);
}
