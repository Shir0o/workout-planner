import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:workout_planner/main.dart';
import 'package:workout_planner/ui/theme/app_theme.dart';
import 'package:workout_planner/ui/views/calendar_view.dart';
import 'package:workout_planner/ui/views/exercise_actions_sheet.dart';
import 'package:workout_planner/ui/views/logger_view.dart';
import 'package:workout_planner/ui/views/settings_view.dart';
import 'package:workout_planner/ui/views/short_on_time_view.dart';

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

        // The docked CTA bar must sit below the scrollable workout view: no
        // exercise row may be overlapped or clipped behind floating chrome at
        // 320px with 1.6x text.
        final scrollFinder = find.byKey(const Key('today-workout-scroll'));
        final ctaBarFinder = find.byKey(const Key('today-bottom-cta-bar'));
        expect(
          scrollFinder,
          findsOneWidget,
          reason: '${configuration.name} is missing today-workout-scroll.',
        );
        expect(
          ctaBarFinder,
          findsOneWidget,
          reason: '${configuration.name} is missing today-bottom-cta-bar.',
        );
        expect(
          tester.getRect(scrollFinder).bottom,
          lessThanOrEqualTo(tester.getRect(ctaBarFinder).top + 0.01),
          reason:
              '${configuration.name}: the workout scroll view overlaps the '
              'docked CTA bar, so content is hidden behind floating chrome.',
        );

        await _captureGolden(tester, configuration.golden);

        // Every interactive target must meet Google's 48x48dp minimum. No
        // allowlist: the workout switcher pills and the SHORT ON TIME button
        // were fixed in lib/ui/views/today_view.dart.
        await expectLater(
          tester,
          meetsGuideline(androidTapTargetGuideline),
          reason: '${configuration.name} has tap targets below 48x48dp.',
        );
        await _expectTextContrast(tester, configuration.name);
      } finally {
        semantics.dispose();
      }
    });
  }

  group('workout switcher layout', () {
    testWidgets(
      'small phone with 1.6x text keeps pills grouped above SHORT ON TIME',
      (tester) async {
        _configureTestView(tester, _smallLargeFont);
        await tester.pumpWidget(_appFor(_smallLargeFont.theme));
        await tester.pumpAndSettle();

        final selectedPill = tester.getRect(find.text('A · next'));
        final pillB = tester.getRect(find.text('B'));
        final pillC = tester.getRect(find.text('C'));
        final shortOnTime = tester.getRect(find.text('SHORT ON TIME'));

        // A · next, B, C stay on one row (same vertical center).
        expect(pillB.center.dy, closeTo(selectedPill.center.dy, 1.0));
        expect(pillC.center.dy, closeTo(selectedPill.center.dy, 1.0));

        // SHORT ON TIME wraps cleanly onto its own row below the pills instead
        // of splitting B and C underneath A · next.
        expect(
          shortOnTime.top,
          greaterThan(pillB.bottom),
          reason:
              'SHORT ON TIME must wrap below the grouped workout pills at '
              '320px with 1.6x text.',
        );
        expect(shortOnTime.top, greaterThan(pillC.bottom));
      },
    );

    testWidgets('phone dark keeps SHORT ON TIME on the pill row', (
      tester,
    ) async {
      _configureTestView(tester, _phoneDark);
      await tester.pumpWidget(_appFor(_phoneDark.theme));
      await tester.pumpAndSettle();

      final selectedPill = tester.getRect(find.text('A · next'));
      final pillB = tester.getRect(find.text('B'));
      final pillC = tester.getRect(find.text('C'));
      final shortOnTime = tester.getRect(find.text('SHORT ON TIME'));

      expect(shortOnTime.center.dy, closeTo(pillB.center.dy, 1.0));
      expect(shortOnTime.center.dy, closeTo(selectedPill.center.dy, 1.0));
      expect(shortOnTime.center.dy, closeTo(pillC.center.dy, 1.0));
      expect(
        shortOnTime.left,
        greaterThan(pillC.right),
        reason: 'SHORT ON TIME stays on the right of the pills at 390px.',
      );
    });
  });

  group('short on time view audit', () {
    testWidgets('phone dark', (tester) async {
      _configureTestView(tester, _phoneDark);
      final semantics = tester.ensureSemantics();
      final overflows = <FlutterErrorDetails>[];
      final restoreErrorHandler = _captureRenderFlexOverflows(overflows);

      try {
        await tester.pumpWidget(_appFor(_phoneDark.theme));
        await tester.pumpAndSettle();
        await tester.tap(find.text('SHORT ON TIME'));
        await tester.pumpAndSettle();

        expect(find.byType(ShortOnTimeView), findsOneWidget);
        expect(
          overflows,
          isEmpty,
          reason:
              'ShortOnTimeView phone dark has RenderFlex overflows:\n'
              '${overflows.map((e) => e.exceptionAsString()).join('\n')}',
        );

        final scroll = find.byKey(const Key('short-on-time-scroll'));
        final bottomBar = find.byKey(const Key('short-on-time-bottom-bar'));
        expect(scroll, findsOneWidget);
        expect(bottomBar, findsOneWidget);
        expect(
          tester.getRect(scroll).bottom,
          lessThanOrEqualTo(tester.getRect(bottomBar).top + 0.01),
          reason:
              'ShortOnTimeView scroll content overlaps the docked bottom bar.',
        );

        await expectLater(
          tester,
          meetsGuideline(androidTapTargetGuideline),
          reason: 'ShortOnTimeView has tap targets below 48x48dp.',
        );
        await _expectTextContrast(tester, 'short_on_time');

        if (autoUpdateGoldenFiles) {
          await _captureGolden(tester, 'goldens/app_step5_short_on_time.png');
        }
      } finally {
        restoreErrorHandler();
        semantics.dispose();
      }
    });

    testWidgets('small phone with 1.6x text', (tester) async {
      _configureTestView(tester, _smallLargeFont);
      final semantics = tester.ensureSemantics();
      final overflows = <FlutterErrorDetails>[];
      final restoreErrorHandler = _captureRenderFlexOverflows(overflows);

      try {
        await tester.pumpWidget(_appFor(_smallLargeFont.theme));
        await tester.pumpAndSettle();
        await tester.tap(find.text('SHORT ON TIME'));
        await tester.pumpAndSettle();

        expect(find.byType(ShortOnTimeView), findsOneWidget);
        expect(
          overflows,
          isEmpty,
          reason:
              'ShortOnTimeView small phone has RenderFlex overflows:\n'
              '${overflows.map((e) => e.exceptionAsString()).join('\n')}',
        );

        final scroll = find.byKey(const Key('short-on-time-scroll'));
        final bottomBar = find.byKey(const Key('short-on-time-bottom-bar'));
        expect(scroll, findsOneWidget);
        expect(bottomBar, findsOneWidget);
        expect(
          tester.getRect(scroll).bottom,
          lessThanOrEqualTo(tester.getRect(bottomBar).top + 0.01),
          reason:
              'ShortOnTimeView small phone scroll content overlaps the '
              'docked bottom bar.',
        );

        await expectLater(
          tester,
          meetsGuideline(androidTapTargetGuideline),
          reason: 'ShortOnTimeView small phone has tap targets below 48x48dp.',
        );
        await _expectTextContrast(tester, 'short_on_time_small');

        if (autoUpdateGoldenFiles) {
          await _captureGolden(
            tester,
            'goldens/app_step5_short_on_time_small.png',
          );
        }
      } finally {
        restoreErrorHandler();
        semantics.dispose();
      }
    });
  });

  group('settings view audit', () {
    testWidgets('phone dark', (tester) async {
      _configureTestView(tester, _phoneDark);
      final semantics = tester.ensureSemantics();
      final overflows = <FlutterErrorDetails>[];
      final restoreErrorHandler = _captureRenderFlexOverflows(overflows);

      try {
        await tester.pumpWidget(_appFor(_phoneDark.theme));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('today-settings-button')));
        await tester.pumpAndSettle();

        expect(find.byType(SettingsView), findsOneWidget);
        expect(
          overflows,
          isEmpty,
          reason:
              'SettingsView phone dark has RenderFlex overflows:\n'
              '${overflows.map((e) => e.exceptionAsString()).join('\n')}',
        );

        if (autoUpdateGoldenFiles) {
          await _captureGolden(tester, 'goldens/app_step6_settings.png');
        }

        await expectLater(
          tester,
          meetsGuideline(androidTapTargetGuideline),
          reason: 'SettingsView has tap targets below 48x48dp.',
        );
        await _expectTextContrast(tester, 'settings');
      } finally {
        restoreErrorHandler();
        semantics.dispose();
      }
    });

    testWidgets('small phone with 1.6x text', (tester) async {
      _configureTestView(tester, _smallLargeFont);
      final semantics = tester.ensureSemantics();
      final overflows = <FlutterErrorDetails>[];
      final restoreErrorHandler = _captureRenderFlexOverflows(overflows);

      try {
        await tester.pumpWidget(_appFor(_smallLargeFont.theme));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('today-settings-button')));
        await tester.pumpAndSettle();

        expect(find.byType(SettingsView), findsOneWidget);

        if (autoUpdateGoldenFiles) {
          await _captureGolden(tester, 'goldens/app_step6_settings_small.png');
        }

        expect(
          overflows,
          isEmpty,
          reason:
              'SettingsView small phone has RenderFlex overflows:\n'
              '${overflows.map((e) => e.exceptionAsString()).join('\n')}',
        );

        // The display heading must scale down onto one line instead of breaking
        // mid-word across two lines at 320px with 1.6x text.
        final settingsHeading = find.text('SETTINGS');
        expect(settingsHeading, findsOneWidget);
        expect(
          tester.getSize(settingsHeading).height,
          lessThan(80),
          reason:
              'SETTINGS must stay on a single line at 320px with 1.6x text.',
        );

        await expectLater(
          tester,
          meetsGuideline(androidTapTargetGuideline),
          reason: 'SettingsView small phone has tap targets below 48x48dp.',
        );
        await _expectTextContrast(tester, 'settings_small');
      } finally {
        restoreErrorHandler();
        semantics.dispose();
      }
    });
  });

  testWidgets('interactive: exercise sheet + workout switcher + settings', (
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

        // Drill-down action: tapping an exercise asks progress-or-swap before
        // opening a sheet, so the sheet is the app's primary in-row action.
        final firstExercise = find.byKey(const Key('today-exercise-0'));
        await tester.ensureVisible(firstExercise);
        await tester.pumpAndSettle();
        await tester.tap(firstExercise);
        await tester.pumpAndSettle();

        expect(
          find.byType(ExerciseActionsSheet),
          findsOneWidget,
          reason: 'Tapping today-exercise-0 should open ExerciseActionsSheet.',
        );
        expect(
          overflows,
          isEmpty,
          reason:
              'ExerciseActionsSheet has RenderFlex overflows:\n'
              '${overflows.map((e) => e.exceptionAsString()).join('\n')}',
        );

        await _captureGolden(tester, 'goldens/app_step3_dialog.png');

        // Dismiss the sheet before continuing the click-through.
        await tester.tap(find.byKey(const Key('exercise-action-cancel')));
        await tester.pumpAndSettle();
        expect(find.byType(ExerciseActionsSheet), findsNothing);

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

        // CalendarView must clear the same tap-target and contrast bar as the
        // rest of the app.
        await expectLater(
          tester,
          meetsGuideline(androidTapTargetGuideline),
          reason: 'CalendarView has tap targets below 48x48dp.',
        );
        await _expectTextContrast(tester, 'calendar');

        // The rest-day summary card must span the full 7-column calendar grid
        // instead of shrink-wrapping to its label.
        final restDayCard = find.byKey(const Key('calendar-rest-day-card'));
        expect(restDayCard, findsOneWidget);
        final calendarGridRow = find
            .ancestor(
              of: find.byKey(const Key('calendar-day-1')),
              matching: find.byType(Row),
            )
            .first;
        expect(
          tester.getSize(restDayCard).width,
          closeTo(tester.getSize(calendarGridRow).width, 1.0),
          reason:
              'calendar-rest-day-card must align with the 7-column calendar '
              'grid, not shrink-wrap.',
        );

        await _captureGolden(tester, 'goldens/app_step2_tab.png');

        // Selecting another rest day updates the summary card and gives the
        // cell a high-contrast selected border without overflowing.
        final today = DateTime.now();
        final restDay = _findAnotherRestDay(tester, today.day);
        final restDayFinder = find.byKey(Key('calendar-day-$restDay'));
        await tester.ensureVisible(restDayFinder);
        await tester.pumpAndSettle();
        await tester.tap(restDayFinder);
        await tester.pumpAndSettle();
        expect(restDayCard, findsOneWidget);
        expect(find.text('Rest day'), findsOneWidget);
        final selectedCell = tester.widget<Container>(
          find.descendant(of: restDayFinder, matching: find.byType(Container)),
        );
        final selectedDecoration = selectedCell.decoration! as BoxDecoration;
        expect(
          (selectedDecoration.border! as Border).top.color,
          AppColors.textPrimary,
          reason: 'A selected rest day must show the high-contrast border.',
        );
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
    } finally {
      semantics.dispose();
    }
  });

  group('logger view audit', () {
    testWidgets('phone dark: focus and list views', (tester) async {
      _configureTestView(tester, _phoneDark);
      final semantics = tester.ensureSemantics();

      try {
        final overflows = <FlutterErrorDetails>[];
        final failures = <String>[];
        final restoreErrorHandler = _captureRenderFlexOverflows(overflows);

        Future<void> runCheck(
          String label,
          Future<void> Function() check,
        ) async {
          try {
            await check();
          } catch (error) {
            failures.add('$label\n$error');
          }
        }

        void recordOverflows(String label, int fromIndex) {
          final current = overflows.sublist(fromIndex);
          if (current.isEmpty) return;
          failures.add(
            '$label:\n'
            '${current.map((e) => e.exceptionAsString()).join('\n')}',
          );
        }

        try {
          await tester.pumpWidget(_appFor(_phoneDark.theme));
          await tester.pumpAndSettle();
          await tester.tap(find.text('START WORKOUT A'));
          await tester.pumpAndSettle();

          expect(find.byType(LoggerView), findsOneWidget);

          // The audit runs without storage, so the logger starts in List.
          // Switch to Focus to audit its scrollable body and bottom controls.
          await tester.tap(find.text('FOCUS'));
          await tester.pumpAndSettle();

          recordOverflows('LoggerView Focus has RenderFlex overflows', 0);

          // Focus scrollable content must clear the overlaid bottom controls.
          final loggerFinder = find.byType(LoggerView);
          final focusScroll = find.descendant(
            of: loggerFinder,
            matching: find.byType(SingleChildScrollView),
          );
          expect(focusScroll, findsOneWidget);
          final scrollContent = find
              .descendant(of: focusScroll, matching: find.byType(Column))
              .first;
          final bottomControls = find
              .ancestor(of: find.text('NEXT'), matching: find.byType(Column))
              .first;
          expect(
            tester.getRect(scrollContent).bottom,
            lessThanOrEqualTo(tester.getRect(bottomControls).top + 0.01),
            reason:
                'LoggerView Focus scrollable content overlaps the bottom '
                'controls.',
          );

          if (autoUpdateGoldenFiles) {
            await _captureGolden(tester, 'goldens/app_step4_logger.png');
          }

          await runCheck(
            'LoggerView Focus tap targets',
            () => expectLater(
              tester,
              meetsGuideline(androidTapTargetGuideline),
              reason: 'LoggerView Focus has tap targets below 48x48dp.',
            ),
          );
          await runCheck(
            'LoggerView Focus text contrast',
            () => _expectTextContrast(tester, 'logger_focus'),
          );

          final listOverflowStart = overflows.length;
          await tester.tap(find.text('LIST'));
          await tester.pumpAndSettle();

          recordOverflows(
            'LoggerView List has RenderFlex overflows',
            listOverflowStart,
          );

          await runCheck(
            'LoggerView List tap targets',
            () => expectLater(
              tester,
              meetsGuideline(androidTapTargetGuideline),
              reason: 'LoggerView List has tap targets below 48x48dp.',
            ),
          );
          await runCheck(
            'LoggerView List text contrast',
            () => _expectTextContrast(tester, 'logger_list'),
          );

          if (autoUpdateGoldenFiles) {
            await _captureGolden(tester, 'goldens/app_step4_logger_list.png');
          }
        } finally {
          restoreErrorHandler();
        }

        if (failures.isNotEmpty) {
          fail(failures.join('\n\n'));
        }
      } finally {
        semantics.dispose();
      }
    });

    testWidgets('small phone with 1.6x text: focus view', (tester) async {
      _configureTestView(tester, _smallLargeFont);
      final semantics = tester.ensureSemantics();

      try {
        final overflows = <FlutterErrorDetails>[];
        final failures = <String>[];
        final restoreErrorHandler = _captureRenderFlexOverflows(overflows);

        Future<void> runCheck(
          String label,
          Future<void> Function() check,
        ) async {
          try {
            await check();
          } catch (error) {
            failures.add('$label\n$error');
          }
        }

        try {
          await tester.pumpWidget(_appFor(_smallLargeFont.theme));
          await tester.pumpAndSettle();
          await tester.tap(find.text('START WORKOUT A'));
          await tester.pumpAndSettle();

          expect(find.byType(LoggerView), findsOneWidget);

          // Match the production default (Focus) at the smallest audited size.
          await tester.tap(find.text('FOCUS'));
          await tester.pumpAndSettle();

          // The hero weight and reps must stay above the fold, clear of the
          // NEXT / REST / DONE bottom controls, even at 320x568 with 1.6x text.
          final focusScrollFinder = find.descendant(
            of: find.byType(LoggerView),
            matching: find.byType(SingleChildScrollView),
          );
          expect(focusScrollFinder, findsOneWidget);
          final focusScrollRect = tester.getRect(focusScrollFinder);
          final bottomControls = find
              .ancestor(of: find.text('NEXT'), matching: find.byType(Column))
              .first;
          final bottomControlsRect = tester.getRect(bottomControls);
          for (final label in ['100', '4']) {
            final heroText = find.descendant(
              of: focusScrollFinder,
              matching: find.text(label),
            );
            expect(heroText, findsOneWidget);
            final rect = tester.getRect(heroText);
            expect(
              rect.bottom,
              lessThanOrEqualTo(bottomControlsRect.top + 0.01),
              reason:
                  'Focus hero "$label" is hidden behind/below the bottom '
                  'controls.',
            );
            expect(
              rect.top,
              greaterThanOrEqualTo(focusScrollRect.top - 0.01),
              reason: 'Focus hero "$label" is scrolled above the viewport.',
            );
          }

          if (autoUpdateGoldenFiles) {
            await _captureGolden(tester, 'goldens/app_step4_logger_small.png');
          }

          if (overflows.isNotEmpty) {
            failures.add(
              'LoggerView small phone has RenderFlex overflows:\n'
              '${overflows.map((e) => e.exceptionAsString()).join('\n')}',
            );
          }

          await runCheck(
            'LoggerView small phone tap targets',
            () => expectLater(
              tester,
              meetsGuideline(androidTapTargetGuideline),
              reason: 'LoggerView small phone has tap targets below 48x48dp.',
            ),
          );

          // List mode at the smallest audited size must also fit without
          // RenderFlex overflows and keep every tap target at least 48x48dp.
          final listOverflowStart = overflows.length;
          await tester.tap(find.text('LIST'));
          await tester.pumpAndSettle();

          final listOverflows = overflows.sublist(listOverflowStart);
          if (listOverflows.isNotEmpty) {
            failures.add(
              'LoggerView small phone List has RenderFlex overflows:\n'
              '${listOverflows.map((e) => e.exceptionAsString()).join('\n')}',
            );
          }

          await runCheck(
            'LoggerView small phone List tap targets',
            () => expectLater(
              tester,
              meetsGuideline(androidTapTargetGuideline),
              reason:
                  'LoggerView small phone List has tap targets below '
                  '48x48dp.',
            ),
          );
        } finally {
          restoreErrorHandler();
        }

        if (failures.isNotEmpty) {
          fail(failures.join('\n\n'));
        }
      } finally {
        semantics.dispose();
      }
    });
  });

  group('text contrast allowlist', () {
    // Real headless Linux report shape: one block per failing node, joined by
    // a single newline.
    const linuxReport =
        'SemanticsNode#59(Rect.fromLTRB(34.0, 28.0, 46.0, 40.0), label: "B", '
        'textDirection: ltr):\n'
        'Expected contrast ratio of at least 4.5 but found 3.12 for a font '
        'size of 12.0.\n'
        'The computed colors was:\n'
        'light - Color(alpha: 1.0000, red: 0.6039, green: 0.6078, blue: '
        '0.5725, colorSpace: ColorSpace.sRGB), dark - Color(alpha: 1.0000, '
        'red: 0.1020, green: 0.1059, blue: 0.0941, colorSpace: '
        'ColorSpace.sRGB)\n'
        'See also: '
        'https://www.w3.org/TR/UNDERSTANDING-WCAG20/visual-audio-contrast-'
        'contrast.html\n'
        'SemanticsNode#60(Rect.fromLTRB(80.0, 28.0, 92.0, 40.0), label: "C", '
        'textDirection: ltr):\n'
        'Expected contrast ratio of at least 4.5 but found 3.12 for a font '
        'size of 12.0.\n'
        'The computed colors was:\n'
        'light - Color(alpha: 1.0000, red: 0.6039, green: 0.6078, blue: '
        '0.5725, colorSpace: ColorSpace.sRGB), dark - Color(alpha: 1.0000, '
        'red: 0.1020, green: 0.1059, blue: 0.0941, colorSpace: '
        'ColorSpace.sRGB)\n'
        'See also: '
        'https://www.w3.org/TR/UNDERSTANDING-WCAG20/visual-audio-contrast-'
        'contrast.html';

    test('splits one block per failing node', () {
      final failures = _textContrastFailureBlocks(linuxReport);
      expect(failures, hasLength(2));
      expect(failures[0], contains('label: "B"'));
      expect(failures[1], contains('label: "C"'));
    });

    test('allows the unselected workout pill artifact', () {
      final unexpected = _textContrastFailureBlocks(linuxReport)
          .where((failure) => !_isKnownTextContrastFinding(failure))
          .toList();
      expect(unexpected, isEmpty);
    });

    test('still reports a new regression alongside the known artifact', () {
      final newRegression = linuxReport
          .split('\n')
          .take(2)
          .join('\n')
          .replaceFirst('label: "B"', 'label: "SHORT ON TIME"')
          .replaceFirst('found 3.12', 'found 2.10');
      final unexpected = _textContrastFailureBlocks(
        '$linuxReport\n$newRegression',
      ).where((failure) => !_isKnownTextContrastFinding(failure)).toList();
      expect(unexpected, hasLength(1));
      expect(unexpected.single, contains('label: "SHORT ON TIME"'));
    });

    test('fails on a similar finding at any other label', () {
      final finding = linuxReport
          .split('\n')
          .take(2)
          .join('\n')
          .replaceFirst('label: "B"', 'label: "A · next"');
      expect(_isKnownTextContrastFinding(finding), isFalse);
    });

    test('fails when the pill contrast drops below the artifact band', () {
      final finding = linuxReport
          .split('\n')
          .take(2)
          .join('\n')
          .replaceFirst('found 3.12', 'found 2.40');
      expect(_isKnownTextContrastFinding(finding), isFalse);
    });

    test('fails when the artifact shape changes', () {
      final resized = linuxReport
          .split('\n')
          .take(2)
          .join('\n')
          .replaceFirst('font size of 12.0', 'font size of 14.0');
      expect(_isKnownTextContrastFinding(resized), isFalse);
    });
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

/// Small phone with 1.6x accessibility text.
final _AuditConfiguration _smallLargeFont = _AuditConfiguration(
  name: 'small phone with 1.6x text',
  size: const Size(320, 568),
  textScale: 1.6,
  brightness: Brightness.light,
  theme: _lightTheme,
  golden: 'goldens/app_small_large_font.png',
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
  _smallLargeFont,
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

/// Runs the real text contrast guideline, then proves the only failures are the
/// pre-existing Linux headless rasterizer artifact on the unselected workout
/// pills. Anything else fails the audit.
Future<void> _expectTextContrast(
  WidgetTester tester,
  String configurationName,
) async {
  final result = await textContrastGuideline.evaluate(tester);
  if (result.passed) return;

  final failures = _textContrastFailureBlocks(result.reason ?? '');
  expect(
    failures,
    isNotEmpty,
    reason:
        '$configurationName: text contrast guideline failed without parseable '
        'details:\n${result.reason}',
  );

  final unexpected = failures
      .where((failure) => !_isKnownTextContrastFinding(failure))
      .toList();
  expect(
    unexpected,
    isEmpty,
    reason:
        '$configurationName: text contrast is below WCAG AA. Fix it or add it '
        'to the documented pre-existing allowlist:\n'
        '${unexpected.join('\n\n')}',
  );
}

/// Every text contrast finding starts with this phrase, which the framework
/// prints once per failing node right after the node's diagnostic string.
const String _contrastFailureSeparator = 'Expected contrast ratio of at least ';

/// Splits a text contrast evaluation reason into one block per failing
/// semantics node, so the allowlist can be applied per finding instead of to
/// the whole report.
List<String> _textContrastFailureBlocks(String reason) {
  final blocks = <String>[];
  final current = <String>[];
  for (final line in reason.split('\n')) {
    // Each finding starts with the node's one-line diagnostic string, e.g.
    // `SemanticsNode#4(Rect.fromLTRB(...), label: "B", textDirection: ltr):`.
    if (line.startsWith('SemanticsNode#') && current.isNotEmpty) {
      blocks.add(current.join('\n'));
      current.clear();
    }
    current.add(line);
  }
  if (current.isNotEmpty) blocks.add(current.join('\n'));

  return blocks
      .where((block) => block.contains(_contrastFailureSeparator))
      .toList();
}

final RegExp _contrastMeasurement = RegExp(
  r'found ([0-9]+(?:\.[0-9]+)?) for a font size of ([0-9]+(?:\.[0-9]+)?)\.',
);

/// The documented pre-existing text contrast finding is a Linux headless
/// rasterizer artifact, not a real contrast defect:
///
/// ```text
/// SemanticsNode#59(Rect.fromLTRB(34.0, 28.0, 46.0, 40.0), label: "B", textDirection: ltr):
/// Expected contrast ratio of at least 4.5 but found 3.12 for a font size of 12.0.
/// ```
///
/// The unselected A/B/C workout pills paint `textMuted` (`0xFF9A9B92`) on
/// `surface2` (`0xFF1A1B18`), which is 6.16:1. At 12pt the guideline's naive
/// light/dark partition samples the antialiased glyph edges instead, so headless
/// Linux reports 3.12:1 for the unselected pills ("B" and "C"). The selected
/// pill ("A · next") is unaffected.
///
/// The match is deliberately narrow: the unselected pill labels only, 12pt text
/// only, and a found ratio that is still in the large-text band (>= 3.0) but
/// below the 4.5 normal-text target. A darker foreground, a different label, a
/// different size, or a ratio below 3.0 is a real regression and fails.
bool _isKnownTextContrastFinding(String failure) {
  // Only the node header can name the pill; the measurement line never does.
  final header = failure.split(_contrastFailureSeparator).first;
  const unselectedPillLabels = ['label: "B"', 'label: "C"'];
  if (!unselectedPillLabels.any(header.contains)) return false;

  final measurement = _contrastMeasurement.firstMatch(failure);
  if (measurement == null) return false;

  final ratio = double.parse(measurement.group(1)!);
  final fontSize = double.parse(measurement.group(2)!);
  return fontSize == 12.0 && ratio >= 3.0 && ratio < 4.5;
}

/// Finds a day in the visible month that is not [todayDay] and renders as an
/// unselected rest day (surface1 tile). Keeps the interactive audit
/// deterministic even when the seeded sessions shift by month.
int _findAnotherRestDay(WidgetTester tester, int todayDay) {
  for (var day = 1; day <= 28; day++) {
    if (day == todayDay) continue;
    final cell = find.byKey(Key('calendar-day-$day'));
    if (cell.evaluate().isEmpty) continue;
    final container = find.descendant(
      of: cell,
      matching: find.byType(Container),
    );
    if (container.evaluate().isEmpty) continue;
    final decoration = tester.widget<Container>(container).decoration;
    if (decoration is BoxDecoration && decoration.color == AppColors.surface1) {
      return day;
    }
  }
  fail('CalendarView did not expose another unselected rest day.');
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

  // AppTypography uses the bundled family names directly.
  const bundledFamilies = <String, List<String>>{
    'Archivo': [
      'Archivo-Medium.ttf',
      'Archivo-SemiBold.ttf',
      'Archivo-Bold.ttf',
      'Archivo-ExtraBold.ttf',
    ],
    'JetBrainsMono': [
      'JetBrainsMono-Medium.ttf',
      'JetBrainsMono-SemiBold.ttf',
      'JetBrainsMono-Bold.ttf',
    ],
  };

  for (final entry in bundledFamilies.entries) {
    final loader = FontLoader(entry.key);
    for (final name in entry.value) {
      final bytes = await File('test/fonts/$name').readAsBytes();
      loader.addFont(Future.value(ByteData.view(bytes.buffer)));
    }
    await loader.load();
  }
}
