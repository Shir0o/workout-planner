import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../domain/models/models.dart';
import '../theme/app_theme.dart';
import '../view_models/workout_view_model.dart';

class DayLogView extends StatefulWidget {
  final PastSession session;
  final WorkoutViewModel viewModel;

  /// Called after the user confirms deletion. The caller removes the log and
  /// this view closes itself.
  final VoidCallback? onDelete;

  const DayLogView({
    super.key,
    required this.session,
    required this.viewModel,
    this.onDelete,
  });

  @override
  State<DayLogView> createState() => _DayLogViewState();
}

class _DayLogViewState extends State<DayLogView> {
  bool _isEditMode = false;
  late PastSession _currentSession;

  @override
  void initState() {
    super.initState();
    _currentSession = widget.session;
  }

  void _showEditSetDialog({
    required int exerciseIndex,
    required int setIndex,
    required LoggedSet set,
  }) {
    final unit = widget.viewModel.preferredUnit;
    final shownWeight = unit == WeightUnit.kg
        ? set.weight
        : WeightUnit.kg.toLb(set.weight);
    final weightController = TextEditingController(
      text: set.weight > 0 ? _formatWeight(shownWeight) : '',
    );
    final repsController = TextEditingController(text: '${set.reps}');

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: AppColors.surface1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Text(
            'Edit Set ${setIndex + 1}',
            style: AppTypography.body(
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: weightController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                style: AppTypography.mono(
                  fontSize: 14,
                  color: AppColors.textPrimary,
                ),
                decoration: InputDecoration(
                  labelText: 'Weight (${widget.viewModel.preferredUnit.label})',
                  labelStyle: AppTypography.mono(
                    fontSize: 12,
                    color: AppColors.textMuted,
                  ),
                  enabledBorder: const UnderlineInputBorder(
                    borderSide: BorderSide(color: AppColors.borderMedium),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: repsController,
                keyboardType: TextInputType.number,
                style: AppTypography.mono(
                  fontSize: 14,
                  color: AppColors.textPrimary,
                ),
                decoration: InputDecoration(
                  labelText: 'Reps',
                  labelStyle: AppTypography.mono(
                    fontSize: 12,
                    color: AppColors.textMuted,
                  ),
                  enabledBorder: const UnderlineInputBorder(
                    borderSide: BorderSide(color: AppColors.borderMedium),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                'Cancel',
                style: AppTypography.mono(
                  fontSize: 12,
                  color: AppColors.textMuted,
                ),
              ),
            ),
            TextButton(
              onPressed: () {
                final enteredWeight =
                    double.tryParse(weightController.text) ?? shownWeight;
                final newWeight = unit == WeightUnit.kg
                    ? enteredWeight
                    : WeightUnit.lb.toKg(enteredWeight);
                final newReps = int.tryParse(repsController.text) ?? set.reps;

                final updatedExercises = List<LoggedExercise>.from(
                  _currentSession.exercises,
                );
                final exercise = updatedExercises[exerciseIndex];
                final updatedSets = List<LoggedSet>.from(exercise.sets);

                updatedSets[setIndex] = set.copyWith(
                  weight: newWeight,
                  reps: newReps,
                  customRepsLabel: null,
                );

                updatedExercises[exerciseIndex] = exercise.copyWith(
                  sets: updatedSets,
                );

                // Recalculate total volume
                double newVolume = 0;
                int totalSets = 0;
                for (final ex in updatedExercises) {
                  for (final s in ex.sets) {
                    newVolume += s.weight * s.reps;
                    totalSets++;
                  }
                }

                setState(() {
                  _currentSession = _currentSession.copyWith(
                    exercises: updatedExercises,
                    totalVolumeKg: newVolume,
                    totalSets: totalSets,
                  );
                });

                widget.viewModel.updatePastSession(_currentSession);
                Navigator.of(context).pop();
              },
              child: Text(
                'Save',
                style: AppTypography.mono(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primaryLime,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface1,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'DELETE SESSION?',
          style: AppTypography.display(fontSize: 20, height: 1.0),
        ),
        content: Text(
          'This removes ${_currentSession.workoutTitle} and its sets from history. It cannot be undone.',
          style: AppTypography.body(
            fontSize: 13.5,
            color: AppColors.textMuted,
            height: 1.4,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(
              'Cancel',
              style: AppTypography.mono(
                fontSize: 12,
                color: AppColors.textMuted,
              ),
            ),
          ),
          TextButton(
            key: const Key('day-log-delete-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(
              'Delete',
              style: AppTypography.mono(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.dangerRed,
              ),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    widget.onDelete?.call();
    Navigator.of(context).pop();
  }

  static String _formatWeight(double value) {
    return value % 1 == 0 ? value.toInt().toString() : value.toStringAsFixed(1);
  }

  String _setLabel(LoggedSet set, WeightUnit unit) {
    if (set.customRepsLabel != null) return set.customRepsLabel!;
    if (set.weight == 0) return '${set.reps}';
    final weight = unit == WeightUnit.kg
        ? set.weight
        : WeightUnit.kg.toLb(set.weight);
    return '${_formatWeight(weight)}×${set.reps}';
  }

  @override
  Widget build(BuildContext context) {
    final session = _currentSession;
    final unit = widget.viewModel.preferredUnit;
    final displayVolume = unit == WeightUnit.kg
        ? session.totalVolumeKg
        : WeightUnit.kg.toLb(session.totalVolumeKg);
    final dateStr = DateFormat('EEE d MMM').format(session.date);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header: ← Calendar (left) and Edit / Done (right)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  InkWell(
                    key: const Key('day-log-back-calendar'),
                    onTap: () => Navigator.of(context).pop(),
                    borderRadius: BorderRadius.circular(4),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Text(
                        '← Calendar',
                        style: AppTypography.mono(
                          fontSize: 12,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      if (_isEditMode && widget.onDelete != null)
                        InkWell(
                          key: const Key('day-log-delete-btn'),
                          onTap: _confirmDelete,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: 4,
                              horizontal: 8,
                            ),
                            child: Text(
                              'Delete',
                              style: AppTypography.mono(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppColors.dangerRed,
                              ),
                            ),
                          ),
                        ),
                      InkWell(
                        key: const Key('day-log-edit-toggle'),
                        onTap: () {
                          setState(() {
                            _isEditMode = !_isEditMode;
                          });
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 4,
                            horizontal: 8,
                          ),
                          child: Text(
                            _isEditMode ? 'Done' : 'Edit',
                            style: AppTypography.mono(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _isEditMode
                                  ? AppColors.primaryLime
                                  : AppColors.textMuted,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Date · timeRange
              Text(
                '$dateStr · ${session.timeRange}'.toUpperCase(),
                style: AppTypography.mono(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.6,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: 8),

              // Large Title: Workout A
              Text(
                session.workoutTitle.toUpperCase(),
                style: AppTypography.display(fontSize: 52, height: 0.95),
              ),
              const SizedBox(height: 8),

              // Meta: 16 sets · 8,120 kg · 1 PR
              Row(
                children: [
                  Text(
                    '${session.totalSets} sets',
                    style: AppTypography.mono(
                      fontSize: 12,
                      color: const Color(0xFFC9CAC1),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Text(
                    '${NumberFormat('#,###').format(displayVolume)} ${unit.label}',
                    style: AppTypography.mono(
                      fontSize: 12,
                      color: const Color(0xFFC9CAC1),
                    ),
                  ),
                  if (session.prCount > 0) ...[
                    const SizedBox(width: 14),
                    Text(
                      '${session.prCount} PR',
                      style: AppTypography.mono(
                        fontSize: 12,
                        color: AppColors.primaryLime,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 18),

              // Exercises List
              Column(
                children: List.generate(session.exercises.length, (exIndex) {
                  final ex = session.exercises[exIndex];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8.0),
                    child: Container(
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
                          // Exercise title + PR badge
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  ex.name,
                                  style: AppTypography.body(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              if (ex.prBadge != null)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.primaryLime,
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: Text(
                                    ex.prBadge!,
                                    style: AppTypography.mono(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textDark,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),

                          // Sets chips
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: List.generate(ex.sets.length, (setIndex) {
                              final s = ex.sets[setIndex];
                              return InkWell(
                                key: Key('day-log-set-${ex.id}-$setIndex'),
                                onTap: _isEditMode
                                    ? () => _showEditSetDialog(
                                        exerciseIndex: exIndex,
                                        setIndex: setIndex,
                                        set: s,
                                      )
                                    : null,
                                borderRadius: BorderRadius.circular(8),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.surface3,
                                    borderRadius: BorderRadius.circular(8),
                                    border: _isEditMode
                                        ? Border.all(
                                            color: AppColors.borderMedium,
                                            width: 1,
                                          )
                                        : null,
                                  ),
                                  child: Text(
                                    _setLabel(s, unit),
                                    style: AppTypography.mono(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                      color: const Color(0xFFC9CAC1),
                                    ),
                                  ),
                                ),
                              );
                            }),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
