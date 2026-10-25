import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workout_planner/data/services/local_storage_service.dart';
import 'package:workout_planner/domain/models/models.dart';
import 'package:workout_planner/ui/view_models/workout_view_model.dart';

WorkoutSessionLog session(String id, DateTime end, {double volume = 800}) {
  return WorkoutSessionLog(
    id: id,
    workoutKey: 'A',
    workoutTitle: 'Workout A',
    startTime: end.subtract(const Duration(hours: 1)),
    endTime: end,
    durationSeconds: 3600,
    totalVolumeKg: volume,
    totalSets: 4,
    completedSets: const [],
  );
}

void main() {
  test('a pulled history fills an empty device, oldest first', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = LocalStorageService(await SharedPreferences.getInstance());
    final vm = WorkoutViewModel(storageService: storage);

    vm.mergeServerSessions([
      session('s2', DateTime(2026, 10, 22, 18)),
      session('s1', DateTime(2026, 10, 20, 18)),
    ]);

    expect(vm.sessionLogs.map((s) => s.id), ['s1', 's2']);
    expect(storage.getWorkoutSessionLogs().map((s) => s.id), ['s1', 's2']);
  });

  test('a local edit wins over the server copy of the same session', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = LocalStorageService(await SharedPreferences.getInstance());
    final vm = WorkoutViewModel(storageService: storage);

    vm.mergeServerSessions([session('s1', DateTime(2026, 10, 20, 18))]);
    vm.updatePastSession(
      PastSession(
        id: 's1',
        date: DateTime(2026, 10, 20),
        workoutKey: 'A',
        workoutTitle: 'Workout A',
        durationMinutes: 60,
        timeRange: '17:00–18:00',
        totalSets: 4,
        totalVolumeKg: 999,
        exercises: const [],
      ),
    );

    vm.mergeServerSessions([
      session('s1', DateTime(2026, 10, 20, 18), volume: 111),
    ]);

    // The server copy was skipped; the edited local log is still the one shown.
    expect(vm.sessionLogs.single.totalVolumeKg, isNot(111));
  });

  test(
    'a deleted session does not come back until the server confirms',
    () async {
      SharedPreferences.setMockInitialValues({});
      final storage = LocalStorageService(
        await SharedPreferences.getInstance(),
      );
      final vm = WorkoutViewModel(storageService: storage);

      vm.mergeServerSessions([session('s1', DateTime(2026, 10, 20, 18))]);
      vm.deleteSession('s1');
      expect(vm.sessionLogs, isEmpty);

      vm.mergeServerSessions([session('s1', DateTime(2026, 10, 20, 18))]);
      expect(vm.sessionLogs, isEmpty);
      expect(storage.getSessionTombstones(), contains('s1'));
    },
  );
}
