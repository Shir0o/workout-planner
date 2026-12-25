import 'package:flutter/material.dart';

import '../../domain/models/models.dart';
import '../theme/app_theme.dart';
import '../view_models/workout_view_model.dart';
import 'edit_set_bottom_sheet.dart';
import 'exercise_actions_sheet.dart';
import 'progress_sheet.dart';
import 'short_on_time_view.dart';
import 'swap_guardrail_sheet.dart';

enum _LeaveChoice { finish, discard, keep }

class LoggerView extends StatelessWidget {
  final WorkoutViewModel viewModel;

  const LoggerView({super.key, required this.viewModel});

  /// Back out of an active workout: nothing logged → discard; otherwise ask.
  Future<void> _onBack(BuildContext context) async {
    final workout = viewModel.selectedWorkout;
    if (workout == null || workout.completedSets == 0) {
      viewModel.discardWorkout();
      Navigator.of(context).pop();
      return;
    }
    final choice = await showDialog<_LeaveChoice>(
      context: context,
      builder: (context) => const _LeaveWorkoutDialog(),
    );
    if (!context.mounted) return;
    switch (choice) {
      case _LeaveChoice.finish:
        viewModel.finishWorkout();
        Navigator.of(context).pop();
      case _LeaveChoice.discard:
        viewModel.discardWorkout();
        Navigator.of(context).pop();
      case _LeaveChoice.keep:
      case null:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        final workout = viewModel.selectedWorkout;
        if (workout == null) {
          return const Scaffold(
            backgroundColor: AppColors.background,
            body: Center(child: Text('No workout selected')),
          );
        }

        final completedSets = workout.completedSets;
        final totalSets = workout.totalSets;
        final progressRatio = totalSets == 0 ? 0.0 : completedSets / totalSets;
        final progressText = '$completedSets OF $totalSets SETS';

        final scaffold = Scaffold(
          backgroundColor: AppColors.background,
          body: SafeArea(
            child: Column(
              children: [
                // Top Bar
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          IconButton(
                            key: const Key('logger-back-btn'),
                            icon: const Icon(
                              Icons.arrow_back,
                              size: 20,
                              color: AppColors.textPrimary,
                            ),
                            onPressed: () => Navigator.of(context).maybePop(),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              '${workout.title.toUpperCase()} · ${viewModel.formatDuration(viewModel.sessionDurationSeconds)}',
                              style: AppTypography.mono(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.6,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (!viewModel.isShortOnTimeMode) ...[
                                ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    minWidth: 48,
                                    minHeight: 48,
                                  ),
                                  child: Material(
                                    color: Colors.transparent,
                                    child: InkWell(
                                      key: const Key(
                                        'logger-short-on-time-btn',
                                      ),
                                      onTap: () {
                                        Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (context) =>
                                                ShortOnTimeView(
                                                  viewModel: viewModel,
                                                ),
                                          ),
                                        );
                                      },
                                      borderRadius: BorderRadius.circular(10),
                                      child: Center(
                                        widthFactor: 1,
                                        heightFactor: 1,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 9,
                                            vertical: 7,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppColors.coachingCardBg,
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                            border: Border.all(
                                              color:
                                                  AppColors.coachingCardBorder,
                                            ),
                                          ),
                                          child: Text(
                                            'SHORT',
                                            style: AppTypography.mono(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                              color: AppColors.coachingAmber,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                              ],
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minWidth: 48,
                                  minHeight: 48,
                                ),
                                child: Material(
                                  color: Colors.transparent,
                                  child: InkWell(
                                    onTap: () => viewModel.toggleWeightUnit(),
                                    borderRadius: BorderRadius.circular(10),
                                    child: Center(
                                      widthFactor: 1,
                                      heightFactor: 1,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 11,
                                          vertical: 7,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppColors.surface2,
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                        child: Text(
                                          viewModel.preferredUnit.label
                                              .toUpperCase(),
                                          style: AppTypography.mono(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.textPrimary,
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
                      const SizedBox(height: 12),

                      // 3-way toggle: LIST | CHIPS | FOCUS
                      Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: AppColors.surface1,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          children: [
                            _buildModeTab(
                              label: 'LIST',
                              mode: LoggerViewMode.list,
                            ),
                            _buildModeTab(
                              label: 'CHIPS',
                              mode: LoggerViewMode.chips,
                            ),
                            _buildModeTab(
                              label: 'FOCUS',
                              mode: LoggerViewMode.focus,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Progress bar
                      Row(
                        children: [
                          Flexible(
                            flex: 3,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                progressText,
                                style: AppTypography.display(
                                  fontSize: 24,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 2,
                            child: Container(
                              height: 4,
                              decoration: BoxDecoration(
                                color: AppColors.surface3,
                                borderRadius: BorderRadius.circular(2),
                              ),
                              child: FractionallySizedBox(
                                alignment: Alignment.centerLeft,
                                widthFactor: progressRatio.clamp(0.0, 1.0),
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: AppColors.primaryLime,
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      // Turn 10b: Early Strength Set Coaching Tip (Amber tip, dismissible, never blocking)
                      if (viewModel.showEarlyRestTip &&
                          viewModel.earlyRestTipMessage != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          key: const Key('early-rest-tip-card'),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.coachingCardBg,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: AppColors.coachingCardBorder,
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('⚡ ', style: TextStyle(fontSize: 14)),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'COACHING TIP',
                                      style: AppTypography.mono(
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.coachingAmber,
                                        letterSpacing: 0.6,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      viewModel.earlyRestTipMessage!,
                                      style: AppTypography.body(
                                        fontSize: 12.5,
                                        color: const Color(0xFFE9DFC6),
                                        height: 1.35,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minWidth: 48,
                                  minHeight: 48,
                                ),
                                child: Center(
                                  child: InkWell(
                                    key: const Key(
                                      'dismiss-early-rest-tip-btn',
                                    ),
                                    onTap: () =>
                                        viewModel.dismissEarlyRestTip(),
                                    child: const Padding(
                                      padding: EdgeInsets.all(2.0),
                                      child: Icon(
                                        Icons.close,
                                        size: 16,
                                        color: AppColors.coachingAmber,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 10),

                // Switchable view body
                Expanded(child: _buildSelectedModeContent(context, workout)),

                // Bottom Rest & Finish bar (for LIST and CHIPS)
                if (viewModel.loggerViewMode != LoggerViewMode.focus)
                  Container(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 30),
                    decoration: const BoxDecoration(
                      color: AppColors.background,
                      border: Border(
                        top: BorderSide(color: AppColors.borderLight, width: 1),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: () => viewModel.toggleRestTimer(),
                            borderRadius: BorderRadius.circular(29),
                            child: Container(
                              height: 58,
                              decoration: BoxDecoration(
                                color: viewModel.isRestRunning
                                    ? AppColors.primaryLime
                                    : AppColors.surface2,
                                borderRadius: BorderRadius.circular(29),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                viewModel.restTimerDisplay,
                                style: AppTypography.mono(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: viewModel.isRestRunning
                                      ? AppColors.textDark
                                      : AppColors.textPrimary,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        InkWell(
                          onTap: () {
                            viewModel.finishWorkout();
                            Navigator.of(context).pop();
                          },
                          borderRadius: BorderRadius.circular(29),
                          child: Container(
                            height: 58,
                            padding: const EdgeInsets.symmetric(horizontal: 24),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(29),
                              border: Border.all(
                                color: AppColors.borderMedium,
                                width: 1.5,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              'FINISH',
                              style: AppTypography.display(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        );
        return PopScope(
          canPop: !viewModel.isWorkoutActive,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _onBack(context);
          },
          child: scaffold,
        );
      },
    );
  }

  Widget _buildModeTab({required String label, required LoggerViewMode mode}) {
    final isSelected = viewModel.loggerViewMode == mode;
    return Expanded(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => viewModel.setLoggerViewMode(mode),
            borderRadius: BorderRadius.circular(11),
            child: Center(
              child: Container(
                height: 36,
                decoration: BoxDecoration(
                  color: isSelected ? AppColors.surface3 : Colors.transparent,
                  borderRadius: BorderRadius.circular(11),
                ),
                alignment: Alignment.center,
                child: Text(
                  label,
                  style: AppTypography.mono(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: isSelected
                        ? AppColors.textPrimary
                        : AppColors.textMuted,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSelectedModeContent(BuildContext context, Workout workout) {
    switch (viewModel.loggerViewMode) {
      case LoggerViewMode.list:
        return _buildListView(context, workout);
      case LoggerViewMode.chips:
        return _buildChipsView(context, workout);
      case LoggerViewMode.focus:
        return _buildFocusView(context, workout);
    }
  }

  // --- 1. LIST VIEW ---
  Widget _buildListView(BuildContext context, Workout workout) {
    final aiChange = viewModel.latestAiChange;
    final changedIds = viewModel.latestAiChangeExerciseIds;
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
      itemCount: workout.exercises.length,
      itemBuilder: (context, exIndex) {
        final ex = workout.exercises[exIndex];
        return Padding(
          padding: const EdgeInsets.only(top: 20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: InkWell(
                      key: Key('logger-list-exercise-$exIndex'),
                      onTap: () => _onExerciseTapped(context, ex, exIndex + 1),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              Text(
                                ex.name,
                                style: AppTypography.body(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (ex.canProgress)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.primaryLime,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    'TIME TO PROGRESS',
                                    style: AppTypography.mono(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textDark,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      ex.meta,
                      textAlign: TextAlign.right,
                      style: AppTypography.mono(
                        fontSize: 12,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ),
                ],
              ),
              _LastSessionHint(
                viewModel: viewModel,
                exercise: ex,
                index: exIndex,
              ),
              if (aiChange != null && changedIds.contains(ex.id)) ...[
                const SizedBox(height: 6),
                Row(
                  key: Key('logger-ai-change-$exIndex'),
                  children: [
                    Text(
                      'CHANGED BY ${aiChange.clientName.isEmpty ? 'AI' : aiChange.clientName.toUpperCase()}',
                      style: AppTypography.mono(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primaryLime,
                        letterSpacing: 0.4,
                      ),
                    ),
                    if (aiChange.before != null) ...[
                      const SizedBox(width: 10),
                      InkWell(
                        onTap: () => viewModel.undoChange(aiChange.id),
                        child: Text(
                          'Undo',
                          style: AppTypography.mono(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primaryLime,
                          ).copyWith(decoration: TextDecoration.underline),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
              const SizedBox(height: 10),
              Column(
                children: ex.sets.map((set) {
                  final isDone = set.isCompleted;
                  final displayWeight = viewModel.preferredUnit == WeightUnit.kg
                      ? set.loggedWeight
                      : WeightUnit.kg.toLb(set.loggedWeight);
                  final weightStr = displayWeight % 1 == 0
                      ? displayWeight.toInt().toString()
                      : displayWeight.toStringAsFixed(1);
                  final unitLabel = viewModel.preferredUnit.label;
                  final textDesc = '$weightStr $unitLabel × ${set.loggedReps}';

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 6.0),
                    child: InkWell(
                      onTap: () => viewModel.toggleSetCompleted(
                        exerciseId: ex.id,
                        setId: set.id,
                      ),
                      onLongPress: () =>
                          _openEditSetSheet(context, exercise: ex, set: set),
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 54),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: isDone
                              ? AppColors.surface1
                              : AppColors.surface2,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          children: [
                            Text(
                              '${set.setNumber}',
                              style: AppTypography.mono(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: AppColors.textMuted,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Text(
                                textDesc,
                                style: AppTypography.body(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: isDone
                                      ? AppColors.textMuted
                                      : AppColors.textPrimary,
                                ),
                              ),
                            ),
                            Container(
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isDone
                                    ? AppColors.primaryLime
                                    : Colors.transparent,
                                border: Border.all(
                                  color: isDone
                                      ? AppColors.primaryLime
                                      : AppColors.borderMedium,
                                  width: 2,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: isDone
                                  ? const Icon(
                                      Icons.check,
                                      size: 18,
                                      color: AppColors.textDark,
                                    )
                                  : null,
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        );
      },
    );
  }

  // --- 2. CHIPS VIEW ---
  Widget _buildChipsView(BuildContext context, Workout workout) {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
      itemCount: workout.exercises.length,
      separatorBuilder: (context, index) =>
          const Divider(color: AppColors.borderLight, height: 1),
      itemBuilder: (context, exIndex) {
        final ex = workout.exercises[exIndex];
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 14.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (ex.changedByAi) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Container(
                        width: 7,
                        height: 7,
                        decoration: const BoxDecoration(
                          color: AppColors.primaryLime,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: InkWell(
                      key: Key('logger-chips-exercise-$exIndex'),
                      onTap: () => _onExerciseTapped(context, ex, exIndex + 1),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              Text(
                                ex.name,
                                style: AppTypography.body(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (ex.canProgress)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.primaryLime,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    'TIME TO PROGRESS',
                                    style: AppTypography.mono(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textDark,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      ex.meta,
                      textAlign: TextAlign.right,
                      style: AppTypography.mono(
                        fontSize: 12,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: ex.sets.map((set) {
                  final isDone = set.isCompleted;
                  return InkWell(
                    onTap: () => viewModel.toggleSetCompleted(
                      exerciseId: ex.id,
                      setId: set.id,
                    ),
                    onLongPress: () =>
                        _openEditSetSheet(context, exercise: ex, set: set),
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      width: 62,
                      height: 48,
                      decoration: BoxDecoration(
                        color: isDone
                            ? AppColors.primaryLime
                            : AppColors.surface1,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isDone
                              ? AppColors.primaryLime
                              : AppColors.borderMedium,
                          width: 1.5,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '${set.loggedReps}',
                        style: AppTypography.display(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: isDone
                              ? AppColors.textDark
                              : AppColors.textPrimary,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        );
      },
    );
  }

  // --- 3. FOCUS VIEW ---
  Widget _buildFocusView(BuildContext context, Workout workout) {
    if (workout.exercises.isEmpty) {
      return const Center(child: Text('No exercises'));
    }

    final exIdx = viewModel.focusExerciseIndex.clamp(
      0,
      workout.exercises.length - 1,
    );
    final currentEx = workout.exercises[exIdx];
    if (currentEx.sets.isEmpty) {
      return const Center(child: Text('No sets in this exercise'));
    }
    final setIdx = viewModel.focusSetIndex.clamp(0, currentEx.sets.length - 1);
    final currentSet = currentEx.sets[setIdx];
    final allSetsDone = workout.exercises.every(
      (e) => e.sets.every((s) => s.isCompleted),
    );

    // Next exercise or set label
    String nextLabel = 'Done with workout';
    if (setIdx + 1 < currentEx.sets.length) {
      nextLabel = '${currentEx.name} · Set ${setIdx + 2}';
    } else if (exIdx + 1 < workout.exercises.length) {
      nextLabel = workout.exercises[exIdx + 1].name;
    }

    final displayWeight = viewModel.preferredUnit == WeightUnit.kg
        ? currentSet.loggedWeight
        : WeightUnit.kg.toLb(currentSet.loggedWeight);
    final weightStr = displayWeight % 1 == 0
        ? displayWeight.toInt().toString()
        : displayWeight.toStringAsFixed(1);

    return Column(
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxHeight < 360;
              final compactNameScaler = MediaQuery.textScalerOf(context)
                  .clamp(maxScaleFactor: 1.15);
              final eyebrow = Text(
                'EXERCISE ${exIdx + 1} OF ${workout.exercises.length} · SET ${setIdx + 1} OF ${currentEx.sets.length}',
                style: AppTypography.mono(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.6,
                ),
              );
              final exerciseName = Text(
                currentEx.name.toUpperCase(),
                maxLines: compact ? 1 : null,
                softWrap: compact ? false : null,
                textScaler: compact ? compactNameScaler : null,
                style: AppTypography.display(
                  fontSize: compact ? 32 : 40,
                  height: 0.95,
                ),
              );
              final heroNumberScaler = compact ? TextScaler.noScaling : null;

              return SingleChildScrollView(
                padding: compact
                    ? const EdgeInsets.fromLTRB(20, 6, 20, 8)
                    : const EdgeInsets.fromLTRB(20, 12, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: compact
                          ? FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: eyebrow,
                            )
                          : eyebrow,
                    ),
                    SizedBox(height: compact ? 4 : 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: InkWell(
                        key: const Key('logger-focus-exercise-name'),
                        onTap: () =>
                            _onExerciseTapped(context, currentEx, exIdx + 1),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 48),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: compact
                                ? FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: exerciseName,
                                  )
                                : exerciseName,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: compact ? 8 : 14),

                    // Set Pips
                    Row(
                      children: currentEx.sets.map((s) {
                        return Expanded(
                          child: Container(
                            height: 6,
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            decoration: BoxDecoration(
                              color: s.isCompleted
                                  ? AppColors.primaryLime
                                  : (s.id == currentSet.id
                                        ? AppColors.textPrimary
                                        : AppColors.surface3),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    SizedBox(height: compact ? 10 : 28),

                    // Giant Weight & Reps Clickable / Long-pressable
                    GestureDetector(
                      onTap: () => _openEditSetSheet(
                        context,
                        exercise: currentEx,
                        set: currentSet,
                      ),
                      onLongPress: () => _openEditSetSheet(
                        context,
                        exercise: currentEx,
                        set: currentSet,
                      ),
                      child: Container(
                        color: Colors.transparent,
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Column(
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.baseline,
                                textBaseline: TextBaseline.alphabetic,
                                children: [
                                  Text(
                                    weightStr,
                                    textScaler: heroNumberScaler,
                                    style: AppTypography.display(
                                      fontSize: compact ? 68 : 118,
                                      fontWeight: FontWeight.w800,
                                      height: 0.85,
                                      letterSpacing: compact ? -1 : -2,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    viewModel.preferredUnit.label,
                                    textScaler: heroNumberScaler,
                                    style: AppTypography.mono(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            SizedBox(height: compact ? 4 : 8),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.baseline,
                                textBaseline: TextBaseline.alphabetic,
                                children: [
                                  Text(
                                    '×',
                                    textScaler: heroNumberScaler,
                                    style: AppTypography.mono(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w500,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    '${currentSet.loggedReps}',
                                    textScaler: heroNumberScaler,
                                    style: AppTypography.display(
                                      fontSize: compact ? 40 : 64,
                                      fontWeight: FontWeight.w800,
                                      height: 1,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    'reps',
                                    textScaler: heroNumberScaler,
                                    style: AppTypography.mono(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),

        // Focus Bottom Controls
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 13,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surface1,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    Text(
                      'NEXT',
                      style: AppTypography.mono(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.6,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        nextLabel,
                        style: AppTypography.body(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFFC9CAC1),
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: InkWell(
                      onTap: () => viewModel.toggleRestTimer(),
                      borderRadius: BorderRadius.circular(32),
                      child: Container(
                        height: 64,
                        decoration: BoxDecoration(
                          color: viewModel.isRestRunning
                              ? AppColors.primaryLime
                              : AppColors.surface2,
                          borderRadius: BorderRadius.circular(32),
                        ),
                        alignment: Alignment.center,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            viewModel.isRestRunning
                                ? viewModel.formatDuration(
                                    viewModel.restElapsedSeconds,
                                  )
                                : viewModel.isRestComplete
                                ? 'REST DONE'
                                : 'REST',
                            style: AppTypography.mono(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: viewModel.isRestRunning
                                  ? AppColors.textDark
                                  : AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 3,
                    child: InkWell(
                      onTap: () => viewModel.completeCurrentFocusSet(),
                      borderRadius: BorderRadius.circular(32),
                      child: Container(
                        height: 64,
                        decoration: BoxDecoration(
                          color: AppColors.primaryLime,
                          borderRadius: BorderRadius.circular(32),
                        ),
                        alignment: Alignment.center,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            allSetsDone
                                ? 'FINISH'
                                : (currentSet.isCompleted
                                      ? 'NEXT SET'
                                      : 'DONE'),
                            style: AppTypography.display(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textDark,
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
        ),
      ],
    );
  }

  Future<void> _onExerciseTapped(
    BuildContext context,
    Exercise exercise,
    int exerciseIndex,
  ) async {
    if (viewModel.hasActiveSession) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Finish or discard your workout before changing plans.',
          ),
        ),
      );
      return;
    }
    final action = await ExerciseActionsSheet.show(context, exercise: exercise);
    if (action == null || !context.mounted) return;
    switch (action) {
      case ExerciseAction.progress:
        await showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          builder: (context) =>
              ProgressSheet(viewModel: viewModel, exercise: exercise),
        );
      case ExerciseAction.swap:
        await showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          builder: (context) => SwapGuardrailSheet(
            viewModel: viewModel,
            exercise: exercise,
            workoutTitle: viewModel.selectedWorkout?.title ?? 'Workout',
            exerciseIndex: exerciseIndex,
          ),
        );
    }
  }

  void _openEditSetSheet(
    BuildContext context, {
    required Exercise exercise,
    required WorkoutSet set,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => EditSetBottomSheet(
        viewModel: viewModel,
        exercise: exercise,
        workoutSet: set,
      ),
    );
  }
}

class _LeaveWorkoutDialog extends StatelessWidget {
  const _LeaveWorkoutDialog();

  @override
  Widget build(BuildContext context) {
    Widget action(String label, _LeaveChoice choice, Color color) {
      return TextButton(
        key: Key('leave-workout-${choice.name}'),
        onPressed: () => Navigator.of(context).pop(choice),
        child: Text(
          label,
          style: AppTypography.mono(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      );
    }

    return AlertDialog(
      backgroundColor: AppColors.surface1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(
        'LEAVE WORKOUT?',
        style: AppTypography.display(fontSize: 20, height: 1.0),
      ),
      content: Text(
        'Finish to log the sets you did, or discard this session.',
        style: AppTypography.body(fontSize: 14, color: AppColors.textMuted),
      ),
      actions: [
        action('Keep training', _LeaveChoice.keep, AppColors.textMuted),
        action('Discard', _LeaveChoice.discard, AppColors.dangerRed),
        action('Finish workout', _LeaveChoice.finish, AppColors.primaryLime),
      ],
    );
  }
}

/// The previous-session hint for one exercise, loaded from the indexed
/// per-exercise history query.
class _LastSessionHint extends StatefulWidget {
  final WorkoutViewModel viewModel;
  final Exercise exercise;
  final int index;

  const _LastSessionHint({
    required this.viewModel,
    required this.exercise,
    required this.index,
  });

  @override
  State<_LastSessionHint> createState() => _LastSessionHintState();
}

class _LastSessionHintState extends State<_LastSessionHint> {
  late Future<String?> _hint;

  @override
  void initState() {
    super.initState();
    _hint = widget.viewModel.lastSessionHintFor(widget.exercise);
  }

  @override
  void didUpdateWidget(covariant _LastSessionHint oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.exercise.id != widget.exercise.id ||
        oldWidget.viewModel != widget.viewModel) {
      _hint = widget.viewModel.lastSessionHintFor(widget.exercise);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: _hint,
      builder: (context, snapshot) {
        final hint = snapshot.data;
        if (hint == null) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Text(
              hint,
              key: Key('logger-last-hint-${widget.index}'),
              style: AppTypography.mono(
                fontSize: 11,
                color: AppColors.textMuted,
              ),
            ),
          ],
        );
      },
    );
  }
}
