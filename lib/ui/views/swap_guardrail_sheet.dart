import 'package:flutter/material.dart';

import '../../domain/models/models.dart';
import '../theme/app_theme.dart';
import '../view_models/workout_view_model.dart';

class SwapGuardrailSheet extends StatefulWidget {
  final WorkoutViewModel viewModel;
  final Exercise exercise;
  final String workoutTitle;
  final int exerciseIndex;

  const SwapGuardrailSheet({
    super.key,
    required this.viewModel,
    required this.exercise,
    this.workoutTitle = 'Workout A',
    this.exerciseIndex = 2,
  });

  @override
  State<SwapGuardrailSheet> createState() => _SwapGuardrailSheetState();
}

class _SwapGuardrailSheetState extends State<SwapGuardrailSheet> {
  String? _selectedVariation;
  late final TextEditingController _nameController;

  List<String> get _variations {
    if (widget.exercise.variations.isNotEmpty) {
      return widget.exercise.variations;
    }
    return const [
      'Close grip',
      'Paused reps',
      '15° incline',
      'Dumbbells',
      'Swiss bar',
    ];
  }

  @override
  void initState() {
    super.initState();
    _selectedVariation = _variations.isNotEmpty
        ? _variations.first
        : 'Close grip';
    final base = widget.exercise.name;
    _nameController = TextEditingController(
      text: _variations.isEmpty ? base : '${_variations.first} $base',
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final setsCount = widget.exercise.sets.isNotEmpty
        ? widget.exercise.sets.length
        : 4;
    final repsCount = widget.exercise.sets.isNotEmpty
        ? widget.exercise.sets.first.targetReps
        : 4;
    final restMinutes = widget.exercise.restTargetSeconds ~/ 60;
    final restSeconds = widget.exercise.restTargetSeconds % 60;
    final restStr = '$restMinutes:${restSeconds.toString().padLeft(2, '0')}';
    final weeks = widget.exercise.weeksInPlan;

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface1,
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        MediaQuery.of(context).viewInsets.bottom + 30,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Drag handle
          Center(
            child: Container(
              width: 40,
              height: 5,
              decoration: BoxDecoration(
                color: AppColors.borderMedium,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Header: Workout A · Exercise 2
          Text(
            '${widget.workoutTitle.toUpperCase()} · EXERCISE ${widget.exerciseIndex}',
            style: AppTypography.mono(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.6,
              color: AppColors.textMuted,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            widget.exercise.name,
            style: AppTypography.display(fontSize: 32, height: 1.0),
          ),
          const SizedBox(height: 14),

          // 3 Stats Boxes: Sets x Reps, Rest, In Plan
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.surface2,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'SETS × REPS',
                        style: AppTypography.mono(
                          fontSize: 10,
                          color: AppColors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$setsCount × $repsCount',
                        style: AppTypography.body(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.surface2,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'REST',
                        style: AppTypography.mono(
                          fontSize: 10,
                          color: AppColors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        restStr,
                        style: AppTypography.body(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.surface2,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'IN PLAN',
                        style: AppTypography.mono(
                          fontSize: 10,
                          color: AppColors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Wk $weeks',
                        style: AppTypography.body(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Amber Coaching Tip Card
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.coachingCardBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.coachingCardBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AppColors.coachingAmber,
                          width: 1.5,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        'i',
                        style: AppTypography.body(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: AppColors.coachingAmber,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'COACHING TIP',
                      style: AppTypography.mono(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.6,
                        color: AppColors.coachingAmber,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  "You're $weeks weeks into this lift. It takes about 3 weeks to learn it properly.",
                  style: AppTypography.body(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    height: 1.3,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Swapping it now resets the starting numbers you measure progress against. Keep it 6–12 weeks, or try a small variation.',
                  style: AppTypography.body(
                    fontSize: 13,
                    color: const Color(0xFFBFB9A8),
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Small variations chips
          Text(
            'SMALL VARIATIONS · SAME MOVEMENT',
            style: AppTypography.mono(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.6,
              color: AppColors.textMuted,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _variations.map((v) {
              final isSelected = _selectedVariation == v;
              return InkWell(
                key: Key('variation-chip-$v'),
                onTap: () => setState(() {
                  _selectedVariation = v;
                  _nameController.text = '$v ${widget.exercise.name}';
                }),
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected ? Colors.transparent : AppColors.surface3,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isSelected
                          ? AppColors.primaryLime
                          : Colors.transparent,
                      width: 1.5,
                    ),
                  ),
                  child: Text(
                    v,
                    style: AppTypography.body(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: isSelected
                          ? AppColors.primaryLime
                          : AppColors.textPrimary,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 8),
          Text(
            "It's the same movement with a slightly different stress point, easier on your joints.",
            style: AppTypography.body(
              fontSize: 12,
              color: AppColors.textMuted,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 20),

          // Actions: Replace anyway and Use [variation]
          Row(
            children: [
              InkWell(
                key: const Key('replace-anyway-btn'),
                onTap: () {
                  widget.viewModel.swapExercise(
                    oldExerciseId: widget.exercise.id,
                    newExerciseName: 'Dumbbell bench press',
                  );
                  Navigator.of(context).pop();
                },
                borderRadius: BorderRadius.circular(29),
                child: Container(
                  height: 58,
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  decoration: BoxDecoration(
                    color: AppColors.surface3,
                    borderRadius: BorderRadius.circular(29),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    'Replace anyway',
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
                  key: const Key('use-variation-btn'),
                  onTap: () {
                    final chosen = _selectedVariation ?? _variations.first;
                    widget.viewModel.swapExercise(
                      oldExerciseId: widget.exercise.id,
                      newExerciseName: chosen,
                    );
                    Navigator.of(context).pop();
                  },
                  borderRadius: BorderRadius.circular(29),
                  child: Container(
                    height: 58,
                    decoration: BoxDecoration(
                      color: AppColors.primaryLime,
                      borderRadius: BorderRadius.circular(29),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      'USE ${_selectedVariation != null ? _selectedVariation!.toUpperCase() : 'VARIATION'}',
                      style: AppTypography.display(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textDark,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
