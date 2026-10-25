/// Build-time switch for the paid surfaces: paywall, subscription, trial and
/// coach. Off by default so a plain `flutter run` is the free personal app.
/// Enable a build with `--dart-define=BUSINESS_FEATURES=true`.
///
/// The server gates MCP writes regardless of this flag; it only controls what
/// the app shows.
const bool kBusinessFeatures = bool.fromEnvironment(
  'BUSINESS_FEATURES',
  defaultValue: false,
);

/// Shown in Settings → Privacy once the policy is published. Empty hides the
/// link rather than pointing at a dead URL.
const String kPrivacyPolicyUrl = String.fromEnvironment('PRIVACY_POLICY_URL');
