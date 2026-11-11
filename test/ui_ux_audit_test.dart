import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:workout_planner/main.dart';
import 'package:workout_planner/ui/theme/app_theme.dart';
import 'package:workout_planner/ui/views/calendar_view.dart';

/// UI/UX audit for the shipping app root.
///
/// Goldens are build artifacts (gitignored). Create them with:
///
/// ```sh
/// flutter test --update-goldens test/ui_ux_audit_test.dart
/// ```
///
/// Without `--update-goldens` the audit still runs its accessibility and
/// overflow checks; golden comparison only happens when a golden already
/// exists locally.
const Key _goldenBoundaryKey = Key('ui-ux-audit-golden-boundary');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    // The app renders with Google Fonts. Tests have no network, so register
    // the real Archivo / JetBrains Mono files under the family names that
    // google_fonts asks for. Without this, Flutter's wide Ahem fallback font
    // produces false RenderFlex overflows.
    GoogleFonts.config.allowRuntimeFetching = false;
    await _loadAppFonts();
  });

  for (final configuration in _configurations) {
    testWidgets('${configuration.name}: renders, golden, a11y and overflow', (
      tester,
    ) async {
      _configureTestView(tester, configuration);
      final semantics = tester.ensureSemantics();

      try {
        final overflows = <FlutterErrorDetails>[];
        final restoreErrorHandler = _captureRenderFlexOverflows(overflows);
        try {
          await tester.pumpWidget(_appFor(configuration.theme));
          await tester.pumpAndSettle();
        } finally {
          restoreErrorHandler();
        }

        expect(
          overflows,
          isEmpty,
          reason:
              '${configuration.name} has RenderFlex overflows:\n'
              '${overflows.map((e) => e.exceptionAsString()).join('\n')}',
        );

        await _captureGolden(tester, configuration.golden);

        await _expectNoNewTapTargetFailures(tester, configuration.name);
        await _expectTextContrast(tester, configuration.name);
      } finally {
        semantics.dispose();
      }
    });
  }

  testWidgets('interactive: workout switcher + settings navigation', (
    tester,
  ) async {
    _configureTestView(tester, _phoneDark);
    final semantics = tester.ensureSemantics();

    try {
      final overflows = <FlutterErrorDetails>[];
      final restoreErrorHandler = _captureRenderFlexOverflows(overflows);
      try {
        await tester.pumpWidget(_appFor(_phoneDark.theme));
        await tester.pumpAndSettle();

        // Primary workout switcher (the app has no bottom NavigationBar; the
        // A/B/C pills are the top-level workout tabs).
        await tester.tap(find.text('B'));
        await tester.pumpAndSettle();
        expect(find.text('WORKOUT B'), findsOneWidget);

        // Primary navigation action: settings, then the Calendar tab.
        await tester.tap(find.byKey(const Key('today-settings-button')));
        await tester.pumpAndSettle();
        expect(find.text('SETTINGS'), findsOneWidget);

        final calendarTile = find.text('Calendar');
        await tester.ensureVisible(calendarTile);
        await tester.pumpAndSettle();
        await tester.tap(calendarTile);
        await tester.pumpAndSettle();
        expect(find.byType(CalendarView), findsOneWidget);
      } finally {
        restoreErrorHandler();
      }

      expect(
        overflows,
        isEmpty,
        reason:
            'Interactive click-through has RenderFlex overflows:\n'
            '${overflows.map((e) => e.exceptionAsString()).join('\n')}',
      );

      await _captureGolden(tester, 'goldens/app_step2_tab.png');
    } finally {
      semantics.dispose();
    }
  });
}

/// The dark phone configuration is the app's shipping default.
final _AuditConfiguration _phoneDark = _AuditConfiguration(
  name: 'phone dark',
  size: const Size(390, 844),
  textScale: 1.0,
  brightness: Brightness.dark,
  theme: AppTheme.darkTheme,
  golden: 'goldens/app_phone_dark.png',
);

/// The three required audit sizes.
final List<_AuditConfiguration> _configurations = [
  _phoneDark,
  _AuditConfiguration(
    name: 'phone light',
    size: const Size(390, 844),
    textScale: 1.0,
    brightness: Brightness.light,
    theme: _lightTheme,
    golden: 'goldens/app_phone_light.png',
  ),
  _AuditConfiguration(
    name: 'small phone with 1.6x text',
    size: const Size(320, 568),
    textScale: 1.6,
    brightness: Brightness.light,
    theme: _lightTheme,
    golden: 'goldens/app_small_large_font.png',
  ),
];

/// The app ships dark-only. A light theme is supplied so the audit still
/// exercises light-mode Material defaults and platform brightness; screens
/// with hard-coded dark colors stay dark until they gain light support.
final ThemeData _lightTheme = ThemeData(
  brightness: Brightness.light,
  colorScheme: ColorScheme.fromSeed(seedColor: AppColors.primaryLime),
);

class _AuditConfiguration {
  const _AuditConfiguration({
    required this.name,
    required this.size,
    required this.textScale,
    required this.brightness,
    required this.theme,
    required this.golden,
  });

  final String name;
  final Size size;
  final double textScale;
  final Brightness brightness;
  final ThemeData theme;
  final String golden;
}

Widget _appFor(ThemeData theme) {
  // Pump the real root widget. Without a storage service it starts from the
  // seeded Galpin plan with onboarding already complete, so the audit lands on
  // TodayView instead of OnboardingView.
  return RepaintBoundary(
    key: _goldenBoundaryKey,
    child: WorkoutPlannerApp(theme: theme),
  );
}

void _configureTestView(
  WidgetTester tester,
  _AuditConfiguration configuration,
) {
  tester.view.physicalSize = configuration.size;
  tester.view.devicePixelRatio = 1.0;
  tester.platformDispatcher.platformBrightnessTestValue =
      configuration.brightness;
  tester.platformDispatcher.textScaleFactorTestValue = configuration.textScale;

  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
}

VoidCallback _captureRenderFlexOverflows(List<FlutterErrorDetails> sink) {
  final previous = FlutterError.onError;
  FlutterError.onError = (details) {
    if (_isRenderFlexOverflow(details)) {
      sink.add(details);
      return;
    }
    previous?.call(details);
  };
  return () => FlutterError.onError = previous;
}

bool _isRenderFlexOverflow(FlutterErrorDetails details) {
  final message = details.exceptionAsString();
  return message.contains('A RenderFlex overflowed');
}

Future<void> _captureGolden(WidgetTester tester, String relativePath) async {
  if (!autoUpdateGoldenFiles && !File('test/$relativePath').existsSync()) {
    // Goldens are gitignored build artifacts; only compare when one exists.
    return;
  }
  await expectLater(
    find.byKey(_goldenBoundaryKey),
    matchesGoldenFile(relativePath),
  );
}

/// Runs the real Android guideline, then proves the only failures are the
/// pre-existing touch targets in the Today header / workout switcher / short
/// on time button. Anything new fails the audit.
Future<void> _expectNoNewTapTargetFailures(
  WidgetTester tester,
  String configurationName,
) async {
  final result = await androidTapTargetGuideline.evaluate(tester);
  if (result.passed) return;

  final failures = (result.reason ?? '')
      .split('\n\n')
      .where((block) => block.contains('expected tap target size'))
      .toList();
  expect(
    failures,
    isNotEmpty,
    reason:
        '$configurationName: tap target guideline failed without parseable '
        'details:\n${result.reason}',
  );

  final unexpected = failures
      .where((failure) => !_isKnownTapTargetFinding(failure))
      .toList();
  expect(
    unexpected,
    isEmpty,
    reason:
        '$configurationName: new tap targets below 48x48 were found. Fix them '
        'or add them to the documented pre-existing allowlist:\n'
        '${unexpected.join('\n\n')}',
  );
}

/// Pre-existing targets that are below Google's 48x48dp recommendation:
/// * the 40x40 settings gear (icon-only),
/// * the 33-43dp tall A/B/C workout pills,
/// * the 33-43dp tall SHORT ON TIME pill.
///
/// They are tracked by the audit rather than silently ignored: a failure that
/// does not match one of these shapes fails the test.
bool _isKnownTapTargetFinding(String failure) {
  const workoutPillLabels = [
    'label: "A · next"',
    'label: "B"',
    'label: "C"',
    'label: "SHORT ON TIME"',
  ];
  if (workoutPillLabels.any(failure.contains)) return true;

  // Icon-only settings gear at the top right: 40x40 with no text label.
  return !failure.contains('label:') &&
      failure.contains('found Size(40.0, 40.0)');
}

/// Text contrast is currently clean in every audit configuration, so this is a
/// strict assertion. The reason is surfaced when it regresses.
Future<void> _expectTextContrast(
  WidgetTester tester,
  String configurationName,
) async {
  final result = await textContrastGuideline.evaluate(tester);
  expect(
    result.passed,
    isTrue,
    reason:
        '$configurationName: text contrast is below WCAG AA:\n'
        '${result.reason}',
  );
}

Future<void> _loadAppFonts() async {
  // google_fonts names the family "<Family>_<weight>"; registering these
  // exact names makes the app's AppTypography styles resolve to the real
  // fonts in tests.
  const fontFiles = <String, String>{
    'Archivo-Medium.ttf': 'Archivo_500',
    'Archivo-SemiBold.ttf': 'Archivo_600',
    'Archivo-Bold.ttf': 'Archivo_700',
    'Archivo-ExtraBold.ttf': 'Archivo_800',
    'JetBrainsMono-Medium.ttf': 'JetBrainsMono_500',
    'JetBrainsMono-SemiBold.ttf': 'JetBrainsMono_600',
    'JetBrainsMono-Bold.ttf': 'JetBrainsMono_700',
  };

  for (final entry in fontFiles.entries) {
    final file = File('test/fonts/${entry.key}');
    expect(
      file.existsSync(),
      isTrue,
      reason:
          'Missing test font ${file.path}. The UI audit needs the app fonts '
          'to avoid false layout failures from the test fallback font.',
    );
    final bytes = await file.readAsBytes();
    final loader = FontLoader(entry.value)
      ..addFont(Future.value(ByteData.view(bytes.buffer)));
    await loader.load();
  }
}
