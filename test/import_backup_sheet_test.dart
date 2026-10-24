import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_planner/data/services/data_export_service.dart';
import 'package:workout_planner/data/services/data_import_service.dart';
import 'package:workout_planner/domain/data/seed_data.dart';
import 'package:workout_planner/domain/models/models.dart';
import 'package:workout_planner/ui/views/import_backup_sheet.dart';

void main() {
  String backup() {
    return DataExportService.generateJson(
      activePlan: SeedData.createGalpinFullBodyPlan(),
      otherPlans: const [],
      sessionLogs: const [],
      preferredUnit: WeightUnit.kg,
      loggerView: 'focus',
      progressionReminderWeeks: 2,
      coachingTipsEnabled: true,
    );
  }

  Future<void> openSheet(
    WidgetTester tester,
    Future<void> Function(ImportBundle) onImport,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  ImportBackupSheet.show(context, onImport: onImport),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('shows a recovery message for invalid JSON', (tester) async {
    await openSheet(tester, (_) async {});

    await tester.enterText(
      find.byKey(const Key('import-backup-field')),
      'not a backup',
    );
    await tester.tap(find.byKey(const Key('import-backup-submit-btn')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('import-backup-error')), findsOneWidget);
    expect(find.textContaining('not a Forma backup'), findsOneWidget);
    expect(find.byType(ImportBackupSheet), findsOneWidget);
  });

  testWidgets('imports a valid backup and closes', (tester) async {
    ImportBundle? imported;
    await openSheet(tester, (bundle) async => imported = bundle);

    await tester.enterText(
      find.byKey(const Key('import-backup-field')),
      backup(),
    );
    await tester.tap(find.byKey(const Key('import-backup-submit-btn')));
    await tester.pumpAndSettle();

    expect(imported, isNotNull);
    expect(imported!.activePlan.name, 'Full Body 3×');
    expect(find.byType(ImportBackupSheet), findsNothing);
  });
}
