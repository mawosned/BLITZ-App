/// Compile-time switches. Demo builds cannot open the staging network connection
/// or send any OCPP commands, regardless of UI navigation.
class BlitzBuildConfig {
  static const demoOnly = bool.fromEnvironment(
    'BLITZ_DEMO_ONLY', defaultValue: false);

  // A live-readonly TestFlight binary can display real telemetry after login.
  // Remote physical commands are deliberately excluded from these builds.
  static const liveControlsEnabled = bool.fromEnvironment(
    'BLITZ_LIVE_CONTROLS_ENABLED', defaultValue: false);
}
