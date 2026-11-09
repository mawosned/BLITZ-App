/// Compile-time switches. Demo builds cannot open the staging network connection
/// or send any OCPP commands, regardless of UI navigation.
class BlitzBuildConfig {
  static const demoOnly = bool.fromEnvironment(
    'BLITZ_DEMO_ONLY', defaultValue: false);
}
