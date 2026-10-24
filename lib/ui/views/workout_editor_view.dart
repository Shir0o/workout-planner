import 'package:flutter/material.dart';

import '../../domain/models/models.dart';
import '../theme/app_theme.dart';
import '../view_models/workout_view_model.dart';
import 'add_exercise_bottom_sheet.dart';

class WorkoutEditorView extends StatefulWidget {
  final WorkoutViewModel viewModel;
  final String workoutId;

  const WorkoutEditorView({
    super.key,
    required this.viewModel,
    required this.workoutId,
  });

  @override
  State<WorkoutEditorView> createState() => _WorkoutEditorViewState();
}

class _WorkoutEditorViewState extends State<WorkoutEditorView> {
  bool _dismissedTip = false;

  void _showRenameDialog(Workout workout) {
    final controller = TextEditingController(text: workout.title);
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: AppColors.surface1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Text(
            'RENAME WORKOUT',
            style: AppTypography.display(fontSize: 20, height: 1.0),
          ),
          content: TextField(
            key: const Key('rename-workout-input'),
            controller: controller,
            autofocus: true,
            style: AppTypography.body(
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
            decoration: const InputDecoration(
              hintText: 'Workout Title',
              isDense: true,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(
                'Cancel',
                style: AppTypography.mono(
                  fontSize: 13,
                  color: AppColors.textMuted,
                ),
              ),
            ),
            TextButton(
              key: const Key('rename-workout-save-btn'),
              onPressed: () {
                final text = controller.text.trim();
                if (text.isNotEmpty) {
                  widget.viewModel.renameWorkout(workout.id, text);
                }
                Navigator.pop(context);
              },
              child: Text(
                'Save',
                style: AppTypography.mono(
                  fontSize: 13,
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

  void _deleteExerciseWithUndo(
    Workout workout,
    Exercise exercise,
    int originalIndex,
  ) {
    widget.viewModel.deleteExercise(workout.id, exercise.id);

    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.surface2,
        content: Text(
          'Deleted ${exercise.name}',
          style: AppTypography.mono(fontSize: 12, color: AppColors.textPrimary),
        ),
        action: SnackBarAction(
          key: const Key('undo-delete-exercise-btn'),
          label: 'UNDO',
          textColor: AppColors.primaryLime,
          onPressed: () {
            widget.viewModel.insertExercise(
              workout.id,
              originalIndex,
              exercise,
            );
          },
        ),
        duration: const Duration(seconds: 4),
      ),
    );
  }

  Future<void> _confirmDeleteWorkout(Workout workout) async {
    final plan = widget.viewModel.currentPlan;
    if (plan == null || plan.workouts.length <= 1) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: AppColors.surface1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Text(
            'DELETE WORKOUT',
            style: AppTypography.display(fontSize: 20, height: 1.0),
          ),
          content: Text(
            '${workout.title} is removed from ${plan.name}. Logged sessions stay in Calendar.',
            style: AppTypography.body(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              height: 1.4,
              color: AppColors.textMuted,
            ),
          ),
          actions: [
            TextButton(
              key: const Key('delete-workout-cancel-btn'),
              onPressed: () => Navigator.pop(context),
              child: Text(
                'Cancel',
                style: AppTypography.mono(
                  fontSize: 13,
                  color: AppColors.textMuted,
                ),
              ),
            ),
            TextButton(
              key: const Key('delete-workout-confirm-btn'),
              onPressed: () => Navigator.pop(context, true),
              child: Text(
                'Delete',
                style: AppTypography.mono(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.dangerRed,
                ),
              ),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) return;
    if (widget.viewModel.deleteWorkout(workout.id)) {
      Navigator.of(context).pop();
    }
  }

  bool _hasStrAfterIsolation(List<Exercise> exercises) {
    bool seenIsolation = false;
    for (final ex in exercises) {
      if (ex.role == ExerciseRole.hyp || ex.role == ExerciseRole.rot) {
        seenIsolation = true;
      } else if (ex.role == ExerciseRole.str && seenIsolation) {
        return true;
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        final plan = widget.viewModel.currentPlan;
        final workout = plan?.workouts.firstWhere(
          (w) => w.id == widget.workoutId,
          orElse: () => plan.workouts.first,
        );

        if (plan == null || workout == null) {
          return const Scaffold(
            backgroundColor: AppColors.background,
            body: Center(child: Text('Workout not found')),
          );
        }

        final showTip =
            widget.viewModel.coachingTipsEnabled &&
            !widget.viewModel.isTipDismissed('str_after_isolation') &&
            !_dismissedTip &&
            _hasStrAfterIsolation(workout.exercises);

        return Scaffold(
          backgroundColor: AppColors.background,
          body: SafeArea(
            child: Stack(
              children: [
                Positioned.fill(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 110),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Top bar: ← Plan Name, Done
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            InkWell(
                              key: const Key('workout-editor-back-btn'),
                              onTap: () => Navigator.of(context).pop(),
                              borderRadius: BorderRadius.circular(4),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 4,
                                ),
                                child: Text(
                                  '← ${plan.name}',
                                  style: AppTypography.mono(
                                    fontSize: 12,
                                    color: AppColors.textMuted,
                                  ),
                                ),
                              ),
                            ),
                            InkWell(
                              key: const Key('workout-editor-done-btn'),
                              onTap: () => Navigator.of(context).pop(),
                              borderRadius: BorderRadius.circular(4),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 4,
                                ),
                                child: Text(
                                  'Done',
                                  style: AppTypography.mono(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.primaryLime,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        // Title with rename action
                        GestureDetector(
                          key: const Key('workout-editor-rename-row'),
                          onTap: () => _showRenameDialog(workout),
                          child: Container(
                            padding: const EdgeInsets.only(bottom: 6),
                            decoration: const BoxDecoration(
                              border: Border(
                                bottom: BorderSide(
                                  color: AppColors.borderMedium,
                                  width: 1.5,
                                ),
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    workout.title.toUpperCase(),
                                    style: AppTypography.display(
                                      fontSize: 48,
                                      height: 0.95,
                                    ),
                                  ),
                                ),
                                Text(
                                  'rename',
                                  style: AppTypography.mono(
                                    fontSize: 11,
                                    color: AppColors.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Reorderable Exercise List
                        ReorderableListView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: workout.exercises.length,
                          buildDefaultDragHandles: false,
                          // ignore: deprecated_member_use
                          onReorder: (oldIndex, newIndex) {
                            widget.viewModel.reorderExercises(
                              workout.id,
                              oldIndex,
                              newIndex,
                            );
                          },
                          itemBuilder: (context, index) {
                            final exercise = workout.exercises[index];
                            return Dismissible(
                              key: ValueKey(exercise.id),
                              direction: DismissDirection.endToStart,
                              background: Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF3A1A14),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                alignment: Alignment.centerRight,
                                padding: const EdgeInsets.only(right: 20),
                                child: Text(
                                  'Delete',
                                  style: AppTypography.mono(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: const Color(0xFFFF9A80),
                                  ),
                                ),
                              ),
                              onDismissed: (direction) {
                                _deleteExerciseWithUndo(
                                  workout,
                                  exercise,
                                  index,
                                );
                              },
                              child: Container(
                                key: Key('exercise-row-${exercise.id}'),
                                margin: const EdgeInsets.only(bottom: 8),
                                height: 60,
                                decoration: BoxDecoration(
                                  color: AppColors.surface1,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                ),
                                child: Row(
                                  children: [
                                    // Reorder handle
                                    ReorderableDragStartListener(
                                      index: index,
                                      child: Container(
                                        padding: const EdgeInsets.only(
                                          right: 12,
                                        ),
                                        child: Text(
                                          '≡',
                                          style: AppTypography.mono(
                                            fontSize: 18,
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.textMuted,
                                          ),
                                        ),
                                      ),
                                    ),

                                    // Role Tag
                                    _buildRoleTag(exercise.role),
                                    const SizedBox(width: 10),

                                    // Exercise Name & Tap to Edit
                                    Expanded(
                                      child: GestureDetector(
                                        onTap: () {
                                          AddExerciseBottomSheet.show(
                                            context,
                                            viewModel: widget.viewModel,
                                            workoutId: workout.id,
                                            workoutTitle: workout.title,
                                            exercise: exercise,
                                          );
                                        },
                                        child: Text(
                                          exercise.name,
                                          style: AppTypography.body(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w600,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ),

                                    // Sets x Reps summary
                                    Text(
                                      exercise.sets.isNotEmpty
                                          ? '${exercise.sets.length}×${exercise.sets.first.targetReps}'
                                          : '—',
                                      style: AppTypography.mono(
                                        fontSize: 12,
                                        color: AppColors.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),

                        // Tip / Guardrail if strength lift placed after isolation
                        if (showTip)
                          Container(
                            key: const Key('guardrail-str-after-iso-tip'),
                            margin: const EdgeInsets.only(top: 12),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: const Color(0xFF221D10),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: const Color(0xFF4A3D1C),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      'TIP',
                                      style: AppTypography.mono(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.coachingAmber,
                                        letterSpacing: 0.6,
                                      ),
                                    ),
                                    GestureDetector(
                                      key: const Key('dismiss-str-tip-btn'),
                                      onTap: () {
                                        setState(() {
                                          _dismissedTip = true;
                                        });
                                        widget.viewModel.dismissTip(
                                          'str_after_isolation',
                                        );
                                      },
                                      child: Text(
                                        '✕',
                                        style: AppTypography.mono(
                                          fontSize: 12,
                                          color: AppColors.coachingAmber,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Heavy lifts work best first. Moving the pulldown above the press is fine if size is the goal.',
                                  style: AppTypography.body(
                                    fontSize: 13,
                                    height: 1.4,
                                    color: const Color(0xFFE9DFC6),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        const SizedBox(height: 24),
                        InkWell(
                          key: const Key('workout-editor-delete-workout-btn'),
                          onTap: plan.workouts.length > 1
                              ? () => _confirmDeleteWorkout(workout)
                              : null,
                          borderRadius: BorderRadius.circular(14),
                          child: Container(
                            height: 48,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: AppColors.borderMedium,
                                width: 1.5,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              'DELETE WORKOUT',
                              style: AppTypography.mono(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: plan.workouts.length > 1
                                    ? AppColors.dangerRed
                                    : AppColors.textSubtle,
                              ),
                            ),
                          ),
                        ),
                        if (plan.workouts.length <= 1) ...[
                          const SizedBox(height: 8),
                          Center(
                            child: Text(
                              'A plan needs at least one workout.',
                              style: AppTypography.mono(
                                fontSize: 11,
                                color: AppColors.textSubtle,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),

                // Bottom + Add exercise button
                Positioned(
                  left: 20,
                  right: 20,
                  bottom: 30,
                  child: InkWell(
                    key: const Key('workout-editor-add-exercise-btn'),
                    onTap: () {
                      AddExerciseBottomSheet.show(
                        context,
                        viewModel: widget.viewModel,
                        workoutId: workout.id,
                        workoutTitle: workout.title,
                      );
                    },
                    borderRadius: BorderRadius.circular(29),
                    child: Container(
                      height: 58,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(29),
                        border: Border.all(
                          color: AppColors.borderMedium,
                          width: 1.5,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '+ ADD EXERCISE',
                        style: AppTypography.display(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildRoleTag(ExerciseRole role) {
    Color bg;
    Color fg;

    switch (role) {
      case ExerciseRole.str:
        bg = AppColors.textPrimary;
        fg = AppColors.background;
        break;
      case ExerciseRole.hyp:
        bg = const Color(0xFF2E2F2A);
        fg = AppColors.textPrimary;
        break;
      case ExerciseRole.rot:
        bg = AppColors.primaryLime;
        fg = AppColors.background;
        break;
      case ExerciseRole.wu:
        bg = Colors.transparent;
        fg = AppColors.textPrimary;
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(4),
        border: role == ExerciseRole.wu ? Border.all(color: fg) : null,
      ),
      child: Text(
        role.label,
        style: AppTypography.mono(
          fontSize: 9.5,
          fontWeight: FontWeight.w600,
          color: fg,
        ),
      ),
    );
  }
}
