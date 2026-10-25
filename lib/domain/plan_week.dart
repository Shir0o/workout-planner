/// 1-based training week for a plan, capped at its total length.
int planWeekFor({
  required DateTime startedAt,
  required DateTime now,
  required int totalWeeks,
}) {
  final days = now.difference(startedAt).inDays;
  final week = days < 0 ? 1 : days ~/ 7 + 1;
  final lastWeek = totalWeeks < 1 ? 1 : totalWeeks;
  return week.clamp(1, lastWeek);
}
