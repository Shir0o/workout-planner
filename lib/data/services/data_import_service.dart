import 'dart:convert';

import '../../domain/models/models.dart';

/// A parsed backup from Export data.
class ImportBundle {
  final Plan activePlan;
  final List<Plan> otherPlans;
  final List<WorkoutSessionLog> sessionLogs;
  final WeightUnit? preferredUnit;

  /// When the block started, so a restore does not reset it to week 1.
  final DateTime? planStartedAt;

  const ImportBundle({
    required this.activePlan,
    required this.otherPlans,
    required this.sessionLogs,
    this.preferredUnit,
    this.planStartedAt,
  });

  int get totalPlans => 1 + otherPlans.length;
}

class DataImportService {
  DataImportService._();

  static ImportBundle parse(String raw) {
    final Object? decoded;
    try {
      decoded = jsonDecode(raw.trim());
    } on FormatException {
      throw const FormatException(
        'This is not a Forma backup. Paste the JSON from Export data.',
      );
    }
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException(
        'This is not a Forma backup. Paste the JSON from Export data.',
      );
    }

    final plans = _parsePlans(decoded['plans']);
    final logs = _parseSessions(decoded['sessionLogs']);
    final settings = decoded['settings'];
    final unit = settings is Map<String, dynamic>
        ? _parseUnit(settings['preferredUnit'])
        : null;

    final startedAt = decoded['planStartedAt'];
    return ImportBundle(
      activePlan: plans.$1,
      otherPlans: plans.$2,
      sessionLogs: logs,
      preferredUnit: unit,
      planStartedAt: startedAt is String ? DateTime.tryParse(startedAt) : null,
    );
  }

  static (Plan, List<Plan>) _parsePlans(Object? raw) {
    if (raw is! List || raw.isEmpty) {
      throw const FormatException('This backup has no plans to import.');
    }
    final parsed = <({Plan plan, String status})>[];
    for (var i = 0; i < raw.length; i++) {
      final item = raw[i];
      if (item is! Map<String, dynamic>) {
        throw FormatException('Plan ${i + 1} is malformed.');
      }
      try {
        parsed.add((
          plan: Plan.fromJson(Map<String, dynamic>.from(item)),
          status: item['status'] as String? ?? '',
        ));
      } catch (_) {
        throw FormatException('Plan ${i + 1} is malformed.');
      }
    }
    final activeIndex = parsed.indexWhere((p) => p.status == 'active');
    final active = activeIndex == -1 ? parsed.first : parsed[activeIndex];
    final others = [
      for (var i = 0; i < parsed.length; i++)
        if (i != (activeIndex == -1 ? 0 : activeIndex)) parsed[i].plan,
    ];
    return (active.plan, others);
  }

  static List<WorkoutSessionLog> _parseSessions(Object? raw) {
    if (raw == null) return const [];
    if (raw is! List) {
      throw const FormatException('Session logs are malformed.');
    }
    final byId = <String, WorkoutSessionLog>{};
    for (var i = 0; i < raw.length; i++) {
      final item = raw[i];
      if (item is! Map<String, dynamic>) {
        throw FormatException('Session log ${i + 1} is malformed.');
      }
      try {
        final log = WorkoutSessionLog.fromJson(Map<String, dynamic>.from(item));
        byId[log.id] = log;
      } catch (_) {
        throw FormatException('Session log ${i + 1} is malformed.');
      }
    }
    final logs = byId.values.toList()
      ..sort((a, b) => a.startTime.compareTo(b.startTime));
    return logs;
  }

  static WeightUnit? _parseUnit(Object? raw) {
    if (raw is! String) return null;
    for (final unit in WeightUnit.values) {
      if (unit.label == raw.toLowerCase()) return unit;
    }
    return null;
  }
}
