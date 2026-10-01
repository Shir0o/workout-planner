# Workout Planner

An offline-first personal strength training workout logger built with Flutter, designed for personal use first with zero-AI-inference-cost architecture (users connect their external AI assistant via Model Context Protocol).

## Tech Stack
- **Client**: Flutter (Dart 3.13+) • MVVM Architecture (`Provider` / `ChangeNotifier`)
- **Typography & Theme**: Archivo Condensed + JetBrains Mono, Dark Athletic palette (#0D0E0B, #C8F25A lime, #F2B84B amber)
- **Protocol**: Model Context Protocol (MCP) server & sync relay
- **CI/CD**: GitHub Actions (Linux 1x runners, Flutter analyze/test, Playwright E2E, Release Please, Dependabot)

## Development

### Prerequisites
- Flutter SDK (stable)
- Dart SDK 3.13+

### Running the App
```bash
# Get dependencies
flutter pub get

# Run on Chrome (Web)
flutter run -d chrome

# Run on macOS/iOS simulator
flutter run -d macos
```

### Testing & Validation
```bash
# Static analysis
flutter analyze

# Verify code formatting
dart format --output=none --set-exit-if-changed .

# Unit and widget tests
flutter test --coverage
```
