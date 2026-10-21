/// Worker base URL, e.g. `--dart-define=API_BASE_URL=http://localhost:8787`.
/// Empty means no backend: Connect AI shows "Server not configured" and sync
/// is a no-op. See docs/spec/MVP.md §5.1.
const String kApiBaseUrl = String.fromEnvironment('API_BASE_URL');
