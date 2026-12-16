import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../domain/models/models.dart';
import '../theme/app_theme.dart';
import '../view_models/workout_view_model.dart';
import 'day_log_view.dart';

/// Weekday column headers, in Monday-first order. Full names feed the screen
/// reader; the single letters are the visible grid labels.
const Map<String, String> _weekdayHeaders = <String, String>{
  'Monday': 'M',
  'Tuesday': 'T',
  'Wednesday': 'W',
  'Thursday': 'T',
  'Friday': 'F',
  'Saturday': 'S',
  'Sunday': 'S',
};

class CalendarView extends StatelessWidget {
  final WorkoutViewModel viewModel;

  const CalendarView({super.key, required this.viewModel});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        final monthDate = viewModel.calendarMonth;
        final monthTitle = DateFormat('MMMM').format(monthDate);

        // Calculate sessions in this month
        final sessionsInMonth = viewModel.pastSessions
            .where(
              (s) =>
                  s.date.year == monthDate.year &&
                  s.date.month == monthDate.month,
            )
            .toList();
        final sessionCount = sessionsInMonth.length;
        // Approximate 4.3 weeks per month or 4 weeks
        final ratePerWk = (sessionCount / 4.0).toStringAsFixed(1);

        final selectedSessions = viewModel.selectedDaySessions;
        final selectedDate = viewModel.selectedCalendarDate;

        return Scaffold(
          backgroundColor: AppColors.background,
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ← Settings Header
                  Semantics(
                    button: true,
                    label: 'Back to Settings',
                    onTap: () => Navigator.of(context).pop(),
                    excludeSemantics: true,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      child: InkWell(
                        key: const Key('calendar-back-settings'),
                        onTap: () => Navigator.of(context).pop(),
                        borderRadius: BorderRadius.circular(4),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          widthFactor: 1.0,
                          child: Text(
                            '← Settings',
                            style: AppTypography.mono(
                              fontSize: 12,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Month + Navigation Arrows
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            monthTitle.toUpperCase(),
                            maxLines: 1,
                            softWrap: false,
                            style: AppTypography.display(
                              fontSize: 52,
                              height: 0.95,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Row(
                        children: [
                          Semantics(
                            button: true,
                            label: 'Previous month',
                            onTap: () => viewModel.previousCalendarMonth(),
                            excludeSemantics: true,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(
                                minWidth: 48,
                                minHeight: 48,
                              ),
                              child: InkWell(
                                key: const Key('calendar-prev-month'),
                                onTap: () => viewModel.previousCalendarMonth(),
                                borderRadius: BorderRadius.circular(12),
                                child: Center(
                                  child: ExcludeSemantics(
                                    child: Text(
                                      '‹',
                                      style: AppTypography.mono(
                                        fontSize: 22,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.textMuted,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Semantics(
                            button: true,
                            label: 'Next month',
                            onTap: () => viewModel.nextCalendarMonth(),
                            excludeSemantics: true,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(
                                minWidth: 48,
                                minHeight: 48,
                              ),
                              child: InkWell(
                                key: const Key('calendar-next-month'),
                                onTap: () => viewModel.nextCalendarMonth(),
                                borderRadius: BorderRadius.circular(12),
                                child: Center(
                                  child: ExcludeSemantics(
                                    child: Text(
                                      '›',
                                      style: AppTypography.mono(
                                        fontSize: 22,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.textMuted,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  // Session counters: 12 sessions · 3.0 / wk
                  Row(
                    children: [
                      Text(
                        '$sessionCount sessions',
                        style: AppTypography.mono(
                          fontSize: 12,
                          color: const Color(0xFFC9CAC1),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Text(
                        '$ratePerWk / wk',
                        style: AppTypography.mono(
                          fontSize: 12,
                          color: AppColors.primaryLime,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Weekday headers: M T W T F S S
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: _weekdayHeaders.entries
                        .map(
                          (day) => Expanded(
                            child: Center(
                              child: Semantics(
                                label: day.key,
                                excludeSemantics: true,
                                child: Text(
                                  day.value,
                                  style: AppTypography.mono(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textMuted,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                  const SizedBox(height: 8),

                  // 7-column calendar grid
                  _buildCalendarGrid(context, monthDate, viewModel),

                  const SizedBox(height: 18),

                  // Day Preview Cards (one per session that day)
                  if (selectedSessions.isNotEmpty) ...[
                    for (var i = 0; i < selectedSessions.length; i++) ...[
                      InkWell(
                        key: Key(
                          selectedSessions.length == 1
                              ? 'calendar-day-preview-card'
                              : 'calendar-day-preview-card-$i',
                        ),
                        onTap: () {
                          final session = selectedSessions[i];
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => DayLogView(
                                session: session,
                                viewModel: viewModel,
                                onDelete: () =>
                                    viewModel.deleteSession(session.id),
                              ),
                            ),
                          );
                        },
                        borderRadius: BorderRadius.circular(16),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surface1,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      DateFormat('EEE d MMM')
                                          .format(selectedSessions[i].date)
                                          .toUpperCase(),
                                      style: AppTypography.mono(
                                        fontSize: 12,
                                        letterSpacing: 0.6,
                                        color: const Color(0xFFC9CAC1),
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      '${selectedSessions[i].workoutTitle} · ${selectedSessions[i].durationMinutes} min',
                                      style: AppTypography.body(
                                        fontSize: 17,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      '${selectedSessions[i].totalSets} sets · ${NumberFormat('#,###').format(selectedSessions[i].totalVolumeKg)} kg',
                                      style: AppTypography.mono(
                                        fontSize: 12,
                                        color: const Color(0xFFC9CAC1),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const ExcludeSemantics(
                                child: Text(
                                  '›',
                                  style: TextStyle(
                                    color: AppColors.textMuted,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (i < selectedSessions.length - 1)
                        const SizedBox(height: 8),
                    ],
                  ] else if (selectedDate != null) ...[
                    Container(
                      key: const Key('calendar-rest-day-card'),
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surface1,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            DateFormat('EEE d MMM').format(selectedDate),
                            style: AppTypography.mono(
                              fontSize: 12,
                              letterSpacing: 0.6,
                              color: const Color(0xFFC9CAC1),
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Rest day',
                            style: AppTypography.body(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFFC9CAC1),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildCalendarGrid(
    BuildContext context,
    DateTime monthDate,
    WorkoutViewModel viewModel,
  ) {
    final firstDayOfMonth = DateTime(monthDate.year, monthDate.month, 1);
    final daysInMonth = DateTime(monthDate.year, monthDate.month + 1, 0).day;

    // Monday is 1, Sunday is 7 in DateTime.weekday
    // For M T W T F S S, offset is weekday - 1
    final leadingEmptyDays = firstDayOfMonth.weekday - 1;

    final totalGridCells = leadingEmptyDays + daysInMonth;
    final rowCount = (totalGridCells / 7).ceil();

    return Column(
      children: List.generate(rowCount, (rowIndex) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 6.0),
          child: Row(
            children: List.generate(7, (colIndex) {
              final cellIndex = rowIndex * 7 + colIndex;
              final dayNumber = cellIndex - leadingEmptyDays + 1;

              if (dayNumber < 1 || dayNumber > daysInMonth) {
                return const Expanded(child: SizedBox(height: 48));
              }

              final cellDate = DateTime(
                monthDate.year,
                monthDate.month,
                dayNumber,
              );
              final session = viewModel.getSessionForDate(cellDate);
              final now = viewModel.today;
              final isToday =
                  dayNumber == now.day &&
                  monthDate.month == now.month &&
                  monthDate.year == now.year;
              final isSelected =
                  viewModel.selectedCalendarDate != null &&
                  viewModel.selectedCalendarDate!.year == cellDate.year &&
                  viewModel.selectedCalendarDate!.month == cellDate.month &&
                  viewModel.selectedCalendarDate!.day == cellDate.day;

              final semanticsLabel = [
                DateFormat('d MMMM').format(cellDate),
                if (session != null)
                  'Workout ${session.workoutKey}'
                else
                  'Rest day',
                if (isToday) 'Today',
              ].join(', ');

              return Expanded(
                child: Semantics(
                  button: true,
                  selected: isSelected,
                  label: semanticsLabel,
                  onTap: () => viewModel.selectCalendarDate(cellDate),
                  excludeSemantics: true,
                  child: InkWell(
                    key: Key('calendar-day-$dayNumber'),
                    onTap: () => viewModel.selectCalendarDate(cellDate),
                    borderRadius: BorderRadius.circular(12),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 3.0,
                          vertical: 2.0,
                        ),
                        child: AspectRatio(
                          aspectRatio: 1,
                          child: _buildDayCell(
                            dayNumber: dayNumber,
                            session: session,
                            isToday: isToday,
                            isSelected: isSelected,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        );
      }),
    );
  }

  Widget _buildDayCell({
    required int dayNumber,
    required PastSession? session,
    required bool isToday,
    required bool isSelected,
  }) {
    Color bgColor = AppColors.surface1;
    Color textColor = AppColors.textMuted;
    Border? border;
    List<BoxShadow>? shadows;

    if (session != null) {
      if (isSelected) {
        bgColor = AppColors.textPrimary; // #F2F2EC as seen on 24 Sep in Turn 6b
        textColor = AppColors.textDark;
        shadows = const [
          BoxShadow(color: AppColors.background, spreadRadius: 2),
          BoxShadow(color: AppColors.textPrimary, spreadRadius: 4),
        ];
      } else {
        bgColor = AppColors.primaryLime;
        textColor = AppColors.textDark;
      }
    } else if (isSelected) {
      // Rest-day selection needs an unmistakable, high-contrast state.
      bgColor = AppColors.surface2;
      textColor = AppColors.textPrimary;
      border = Border.all(color: AppColors.textPrimary, width: 1.5);
    } else if (isToday) {
      bgColor = Colors.transparent;
      textColor = AppColors.textPrimary;
      border = Border.all(color: AppColors.textMuted, width: 1.5);
    }

    return Container(
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
        border: border,
        boxShadow: shadows,
      ),
      child: session != null
          ? Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '$dayNumber',
                  style: AppTypography.mono(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: textColor,
                  ),
                ),
                Text(
                  session.workoutKey,
                  style: AppTypography.display(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: textColor,
                    height: 1.0,
                  ),
                ),
              ],
            )
          : Center(
              child: Text(
                '$dayNumber',
                style: AppTypography.mono(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: textColor,
                ),
              ),
            ),
    );
  }
}
