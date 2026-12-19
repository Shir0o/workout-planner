import 'dart:convert';

import 'package:intl/intl.dart';

import '../../domain/models/models.dart';
import '../../domain/weight.dart';

class DataExportService {
  DataExportService._();

  /// Generates pretty-printed JSON containing plans, workout logs, PRs/progress, settings,
  /// and the stored personal/account metadata the app keeps on the device.
  static String generateJson({
    required Plan? activePlan,
    required List<Plan> otherPlans,
    required List<WorkoutSessionLog> sessionLogs,
    required WeightUnit preferredUnit,
    required String loggerView,
    required int progressionReminderWeeks,
    required bool coachingTipsEnabled,
    String? userEmail,
    DateTime? planStartedAt,
    bool hasAccount = false,
    String? userId,
    List<ConnectedAi> connectedAis = const [],
    Entitlement? entitlement,
    SubscriptionInfo? subscriptionInfo,
    List<HeldAiEdit> heldAiEdits = const [],
    List<PlanChange> planChanges = const [],
    String? pendingPlanChangeId,
    ActiveSession? activeSession,
    NotificationPreferences? notificationPreferences,
    List<String> dismissedTips = const [],
    List<Map<String, dynamic>> syncOutbox = const [],
    List<String> sessionTombstones = const [],
    List<CoachClient> coachClients = const [],
    ClientCoachRelationship? clientCoachRelationship,
  }) {
    final allPlans = <Map<String, dynamic>>[];
    if (activePlan != null) {
      allPlans.add({'status': 'active', ...activePlan.toJson()});
    }
    for (final plan in otherPlans) {
      allPlans.add({'status': 'saved', ...plan.toJson()});
    }

    final logs = sessionLogs.map((l) => l.toJson()).toList();
    final entitlementState = entitlement ?? Entitlement.free;
    final subscription = subscriptionInfo ?? const SubscriptionInfo();
    final notifications =
        notificationPreferences ?? const NotificationPreferences();
    final relationship =
        clientCoachRelationship ?? const ClientCoachRelationship();

    final exportData = {
      'app': 'Workout Planner',
      'version': '1.0.0',
      'exportedAt': DateTime.now().toIso8601String(),
      'planStartedAt': planStartedAt?.toIso8601String(),
      'account': {
        'userEmail': userEmail ?? '',
        'hasAccount': hasAccount,
        'userId': userId,
      },
      'settings': {
        'preferredUnit': preferredUnit.label,
        'loggerView': loggerView,
        'progressionReminderWeeks': progressionReminderWeeks,
        'coachingTipsEnabled': coachingTipsEnabled,
      },
      'entitlement': entitlementState.toJson(),
      'subscription': subscription.toJson(),
      'connectedAis': [for (final ai in connectedAis) ai.toJson()],
      'heldAiEdits': [for (final edit in heldAiEdits) edit.toJson()],
      'planChanges': [for (final change in planChanges) change.toJson()],
      'pendingPlanChangeId': pendingPlanChangeId,
      'activeSession': activeSession?.toJson(),
      'notificationPreferences': notifications.toJson(),
      'dismissedTips': dismissedTips,
      'syncOutbox': syncOutbox,
      'sessionTombstones': sessionTombstones,
      'coachClients': [for (final client in coachClients) client.toJson()],
      'clientCoachRelationship': relationship.toJson(),
      'plans': allPlans,
      'sessionLogs': logs,
    };

    const encoder = JsonEncoder.withIndent('  ');
    return encoder.convert(exportData);
  }

  /// Generates CSV format with one row per set
  /// Headers: date,workout,exercise,set,weight_kg,reps,e1rm
  static String generateCsv({
    required List<WorkoutSessionLog> sessionLogs,
    WeightUnit unit = WeightUnit.kg,
  }) {
    final buffer = StringBuffer();
    // Header row
    buffer.writeln('date,workout,exercise,set,weight_${unit.label},reps,e1rm');

    final dateFormat = DateFormat('yyyy-MM-dd');

    // One row per completed set in the real session logs
    for (final log in sessionLogs) {
      final dateStr = dateFormat.format(log.startTime);
      final workoutTitle = _escapeCsv(log.workoutTitle);

      for (final s in log.completedSets) {
        final exName = _escapeCsv(s.exerciseName);
        final setNum = s.setNumber;
        final weight = weightForDisplay(s.weight, unit);
        final reps = s.reps;
        final e1rm = DomainCalculations.calculateE1RM(
          weight: weight,
          reps: reps,
        ).toStringAsFixed(1);

        buffer.writeln(
          '$dateStr,$workoutTitle,$exName,$setNum,${formatWeight(weight)},$reps,$e1rm',
        );
      }
    }

    return buffer.toString();
  }

  static String _escapeCsv(String val) {
    if (val.contains(',') || val.contains('"') || val.contains('\n')) {
      return '"${val.replaceAll('"', '""')}"';
    }
    return val;
  }
}
