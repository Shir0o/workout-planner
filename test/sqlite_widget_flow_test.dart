import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/sqlite_test_storage.dart';

import 'package:workout_planner/data/services/local_storage_service.dart';
import 'package:workout_planner/domain/models/models.dart';
import 'package:workout_planner/ui/view_models/workout_view_model.dart';
import 'package:workout_planner/ui/views/day_log_view.dart';

final _fixedNow = DateTime(2026, 6, 17, 12, 0);

WorkoutSessionLog _todayLog() {
  final start = _fixedNow.subtract(const Duration(minutes: 54));
  return WorkoutSessionLog(
    id: 'log-today',
    workoutKey: 'A',
    workoutTitle: 'Workout A',
    startTime: start,
    endTime: start.add(const Duration(minutes: 54)),
    durationSeconds: 54 * 60,
    totalVolumeKg: 800,
    totalSets: 2,
    completedSets: [
      for (var i = 0; i < 2; i++)
        CompletedSetLog(
          setId: 'a-sq-$i',
          exerciseId: 'a-sq',
          exerciseName: 'Back squat',
          setNumber: i + 1,
          weight: 100,
          reps: 4,
          unit: WeightUnit.kg,
          completedAt: start,
        ),
    ],
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 2)),
      );
      await tester.pump();
    }
  }

  testWidgets('DayLogView edits and deletes a session on SQLite', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final path = tempDatabasePath();
    late LocalStorageService storage;
    late WorkoutViewModel viewModel;
    late PastSession session;

    await tester.runAsync(() async {
      storage = await LocalStorageService.open(
        await SharedPreferences.getInstance(),
        databaseFactory: testDatabaseFactory(),
        path: path,
      );
      await storage.setWorkoutSessionLogs([_todayLog()]);
      viewModel = WorkoutViewModel(
        storageService: storage,
        now: () => _fixedNow,
      );
      await viewModel.waitForHistory();
      session = (await viewModel.loadPastSessions()).single;
    });
    addTearDown(viewModel.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: DayLogView(
          viewModel: viewModel,
          session: session,
          onDelete: () => viewModel.deleteSession(session.id),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('WORKOUT A'), findsOneWidget);

    // Edit the first set in the UI.
    await tester.tap(find.byKey(const Key('day-log-edit-toggle')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('day-log-set-a-sq-0')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).at(0), '105');
    await tester.enterText(find.byType(TextField).at(1), '6');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('105×6'), findsOneWidget);

    await settle(tester);
    await tester.runAsync(() async {
      await storage.flush();
    });
    await settle(tester);
    await tester.runAsync(() async {
      final rows = await storage.sqlite!.database.query(
        'session_sets',
        where: 'set_id = ?',
        whereArgs: ['a-sq-0'],
      );
      expect(rows.single['weight'], 105);
      expect(rows.single['reps'], 6);
    });

    // Delete the session from the edit-mode UI and check SQLite is empty.
    await tester.tap(find.byKey(const Key('day-log-delete-btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('day-log-delete-confirm')));
    await tester.pumpAndSettle();
    expect(viewModel.sessionLogs, isEmpty);

    await settle(tester);
    await tester.runAsync(() async {
      await storage.flush();
    });
    await settle(tester);
    await tester.runAsync(() async {
      expect(await storage.sqlite!.database.query('session_logs'), isEmpty);
      expect(await storage.sqlite!.database.query('session_sets'), isEmpty);
    });
    await settle(tester);
    await tester.runAsync(() => storage.sqlite!.close());
  });
}
