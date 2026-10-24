import 'package:flutter/material.dart';

import '../../domain/models/models.dart';
import '../../domain/weight.dart';
import '../theme/app_theme.dart';
import '../view_models/workout_view_model.dart';
import 'logger_view.dart';

class ShortOnTimeView extends StatelessWidget {
  final WorkoutViewModel viewModel;

  const ShortOnTimeView({super.key, required this.viewModel});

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

        final strengthExercises = workout.exercises
            .where((e) => e.role == ExerciseRole.str)
            .toList();
        final sizeExercises = workout.exercises
            .where((e) => e.role == ExerciseRole.hyp)
            .toList();
        final skippedExercises = workout.exercises
            .where((e) => e.role == ExerciseRole.rot)
            .toList();

        return Scaffold(
          backgroundColor: AppColors.background,
          body: SafeArea(
            child: Stack(
              children: [
                Positioned.fill(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 120),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Header: Workout A · Short version and ~30 MIN badge
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '${workout.title.toUpperCase()} · SHORT VERSION',
                              style: AppTypography.mono(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.6,
                                color: AppColors.textMuted,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.coachingCardBg,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: AppColors.coachingCardBorder,
                                ),
                              ),
                              child: Text(
                                '~30 MIN',
                                style: AppTypography.mono(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.coachingAmber,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),

                        // Title
                        Text(
                          'SHORT ON\nTIME',
                          style: AppTypography.display(
                            fontSize: 44,
                            height: 0.95,
                          ),
                        ),
                        const SizedBox(height: 12),

                        Text(
                          'Keep the heavy weight but do half the sets. Accessories go lighter and faster.',
                          style: AppTypography.body(
                            fontSize: 14,
                            color: const Color(0xFFA8A99F),
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 20),

                        // Strength · same weight, half the sets
                        Text(
                          'STRENGTH · SAME WEIGHT, HALF THE SETS',
                          style: AppTypography.mono(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.6,
                            color: AppColors.textMuted,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Column(
                          children: strengthExercises.map((ex) {
                            final origSets = ex.sets.length;
                            final shortSets = (origSets / 2).ceil().clamp(
                              1,
                              origSets,
                            );
                            final reps = ex.sets.isNotEmpty
                                ? ex.sets.first.targetReps
                                : 4;
                            final weight = ex.sets.isNotEmpty
                                ? weightForDisplay(
                                    ex.sets.first.targetWeight,
                                    viewModel.preferredUnit,
                                  )
                                : weightForDisplay(
                                    100,
                                    viewModel.preferredUnit,
                                  );

                            return Container(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              decoration: const BoxDecoration(
                                border: Border(
                                  bottom: BorderSide(
                                    color: AppColors.borderLight,
                                    width: 1,
                                  ),
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    ex.name,
                                    style: AppTypography.body(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  RichText(
                                    text: TextSpan(
                                      style: AppTypography.mono(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w500,
                                        color: AppColors.textPrimary,
                                      ),
                                      children: [
                                        TextSpan(
                                          text: '$origSets×$reps ',
                                          style: const TextStyle(
                                            color: AppColors.textSubtle,
                                            decoration:
                                                TextDecoration.lineThrough,
                                          ),
                                        ),
                                        TextSpan(
                                          text:
                                              '$shortSets×$reps · ${formatWeight(weight)} ${viewModel.preferredUnit.label}',
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 18),

                        // Size · lighter, 60s rest
                        Text(
                          'SIZE · LIGHTER, 60S REST',
                          style: AppTypography.mono(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.6,
                            color: AppColors.textMuted,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Column(
                          children: [
                            ...sizeExercises.map((ex) {
                              final setsCount = ex.sets.length;
                              final reps = ex.sets.isNotEmpty
                                  ? ex.sets.first.targetReps
                                  : 12;
                              return Container(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                                decoration: const BoxDecoration(
                                  border: Border(
                                    bottom: BorderSide(
                                      color: AppColors.borderLight,
                                      width: 1,
                                    ),
                                  ),
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      ex.name,
                                      style: AppTypography.body(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    RichText(
                                      text: TextSpan(
                                        style: AppTypography.mono(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w500,
                                          color: AppColors.textPrimary,
                                        ),
                                        children: [
                                          TextSpan(text: '$setsCount×$reps · '),
                                          const TextSpan(
                                            text: '2:00 ',
                                            style: TextStyle(
                                              color: AppColors.textSubtle,
                                              decoration:
                                                  TextDecoration.lineThrough,
                                            ),
                                          ),
                                          const TextSpan(text: '1:00'),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }),
                            ...skippedExercises.map((ex) {
                              return Container(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                                decoration: const BoxDecoration(
                                  border: Border(
                                    bottom: BorderSide(
                                      color: AppColors.borderLight,
                                      width: 1,
                                    ),
                                  ),
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      ex.name,
                                      style: AppTypography.body(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.textSubtle,
                                      ),
                                    ),
                                    Text(
                                      'skipped today',
                                      style: AppTypography.mono(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w500,
                                        color: AppColors.textSubtle,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),

                // Bottom Buttons: Full version & Start short
                Positioned(
                  left: 20,
                  right: 20,
                  bottom: 30,
                  child: Row(
                    children: [
                      InkWell(
                        key: const Key('full-version-btn'),
                        onTap: () {
                          viewModel.exitShortOnTimeMode();
                          Navigator.of(context).pop();
                        },
                        borderRadius: BorderRadius.circular(30),
                        child: Container(
                          height: 60,
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          decoration: BoxDecoration(
                            color: AppColors.surface3,
                            borderRadius: BorderRadius.circular(30),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            'Full version',
                            style: AppTypography.body(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFFC9CAC1),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: InkWell(
                          key: const Key('start-short-btn'),
                          onTap: () {
                            // Opened from the logger: go back to it rather
                            // than stacking a second logger.
                            final fromLogger = viewModel.isWorkoutActive;
                            viewModel.startShortOnTimeWorkout();
                            if (fromLogger) {
                              Navigator.pop(context);
                              return;
                            }
                            Navigator.pushReplacement(
                              context,
                              MaterialPageRoute(
                                builder: (context) =>
                                    LoggerView(viewModel: viewModel),
                              ),
                            );
                          },
                          borderRadius: BorderRadius.circular(30),
                          child: Container(
                            height: 60,
                            decoration: BoxDecoration(
                              color: AppColors.primaryLime,
                              borderRadius: BorderRadius.circular(30),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              'START SHORT',
                              style: AppTypography.display(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textDark,
                              ),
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
      },
    );
  }
}
