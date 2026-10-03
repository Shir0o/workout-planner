import 'package:flutter/material.dart';

import '../../domain/models/models.dart';
import '../theme/app_theme.dart';
import '../view_models/workout_view_model.dart';

class AddExerciseBottomSheet extends StatefulWidget {
  final WorkoutViewModel viewModel;
  final String workoutId;
  final String workoutTitle;

  const AddExerciseBottomSheet({
    super.key,
    required this.viewModel,
    required this.workoutId,
    required this.workoutTitle,
  });

  static Future<void> show(
    BuildContext context, {
    required WorkoutViewModel viewModel,
    required String workoutId,
    required String workoutTitle,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => AddExerciseBottomSheet(
        viewModel: viewModel,
        workoutId: workoutId,
        workoutTitle: workoutTitle,
      ),
    );
  }

  @override
  State<AddExerciseBottomSheet> createState() => _AddExerciseBottomSheetState();
}

class _AddExerciseBottomSheetState extends State<AddExerciseBottomSheet> {
  late TextEditingController _nameController;
  ExerciseRole _selectedRole = ExerciseRole.hyp;
  int _sets = 3;
  int _reps = 15;
  int _restSeconds = 90; // Default for HYP is 1:30 (90s)

  List<String> _suggestions = [];

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: 'Face pull');
    _updateDefaultRestForRole(_selectedRole);
    _loadSuggestions();
  }

  void _loadSuggestions() {
    final history = widget.viewModel.getExerciseHistoryNames();
    // Default helpful suggestions matching design spec 9h if history is empty
    if (history.isEmpty) {
      _suggestions = ['Face pull (cable)', 'Face pull (band)'];
    } else {
      _suggestions = history.take(4).toList();
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _onRoleChanged(ExerciseRole role) {
    setState(() {
      _selectedRole = role;
      _updateDefaultRestForRole(role);
    });
  }

  void _updateDefaultRestForRole(ExerciseRole role) {
    switch (role) {
      case ExerciseRole.str:
        _restSeconds = 180; // 3:00
        break;
      case ExerciseRole.hyp:
        _restSeconds = 90; // 1:30
        break;
      case ExerciseRole.rot:
        _restSeconds = 60; // 1:00
        break;
      case ExerciseRole.wu:
        _restSeconds = 0; // none
        break;
    }
  }

  void _adjustSets(int delta) {
    setState(() {
      _sets = (_sets + delta).clamp(1, 20);
    });
  }

  void _adjustReps(int delta) {
    setState(() {
      _reps = (_reps + delta).clamp(1, 100);
    });
  }

  void _adjustRest(int deltaSeconds) {
    setState(() {
      _restSeconds = (_restSeconds + deltaSeconds).clamp(0, 600);
    });
  }

  String _formatRest(int seconds) {
    if (seconds == 0) return 'none';
    final m = seconds ~/ 60;
    final s = seconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  void _submit() {
    final name = _nameController.text.trim();
    if (name.isEmpty) return;

    widget.viewModel.addExerciseToWorkout(
      workoutId: widget.workoutId,
      name: name,
      role: _selectedRole,
      setsCount: _sets,
      repsCount: _reps,
      restSeconds: _restSeconds,
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface1,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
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
          const SizedBox(height: 10),

          // Label
          Text(
            'NEW EXERCISE',
            style: AppTypography.mono(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 8),

          // Name Input Box
          Container(
            height: 56,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.primaryLime, width: 1.5),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('add-exercise-name-input'),
                    controller: _nameController,
                    autofocus: false,
                    style: AppTypography.body(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      hintText: 'Exercise name',
                      hintStyle: TextStyle(color: AppColors.textSubtle),
                      isDense: true,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),

          // History Suggestions
          if (_suggestions.isNotEmpty)
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _suggestions.map((s) {
                return GestureDetector(
                  key: Key('suggestion-$s'),
                  onTap: () {
                    setState(() {
                      _nameController.text = s;
                    });
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surface3,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      s,
                      style: AppTypography.mono(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: const Color(0xFFC9CAC1),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          const SizedBox(height: 12),

          // Role Selector (STR, HYP, ROT, WU)
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: ExerciseRole.values.map((role) {
                final isSelected = _selectedRole == role;
                return Expanded(
                  child: GestureDetector(
                    key: Key('role-selector-${role.label}'),
                    onTap: () => _onRoleChanged(role),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? AppColors.textPrimary
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        role.label,
                        style: AppTypography.mono(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: isSelected
                              ? AppColors.background
                              : AppColors.textMuted,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 12),

          // Steppers: Sets, Reps, Rest
          Row(
            children: [
              // Sets
              Expanded(
                child: _buildStepperBox(
                  label: 'SETS',
                  value: '$_sets',
                  onMinus: () => _adjustSets(-1),
                  onPlus: () => _adjustSets(1),
                  minusKey: const Key('stepper-sets-minus'),
                  plusKey: const Key('stepper-sets-plus'),
                ),
              ),
              const SizedBox(width: 8),
              // Reps
              Expanded(
                child: _buildStepperBox(
                  label: 'REPS',
                  value: '$_reps',
                  onMinus: () => _adjustReps(-1),
                  onPlus: () => _adjustReps(1),
                  minusKey: const Key('stepper-reps-minus'),
                  plusKey: const Key('stepper-reps-plus'),
                ),
              ),
              const SizedBox(width: 8),
              // Rest
              Expanded(
                child: _buildStepperBox(
                  label: 'REST',
                  value: _formatRest(_restSeconds),
                  onMinus: () => _adjustRest(-15),
                  onPlus: () => _adjustRest(15),
                  minusKey: const Key('stepper-rest-minus'),
                  plusKey: const Key('stepper-rest-plus'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Weight Info
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Weight',
                  style: AppTypography.body(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  'blank · set on first set',
                  style: AppTypography.mono(
                    fontSize: 12,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Submit CTA
          InkWell(
            key: const Key('add-exercise-submit-btn'),
            onTap: _submit,
            borderRadius: BorderRadius.circular(32),
            child: Container(
              height: 64,
              width: double.infinity,
              decoration: BoxDecoration(
                color: AppColors.primaryLime,
                borderRadius: BorderRadius.circular(32),
              ),
              alignment: Alignment.center,
              child: Text(
                'ADD TO ${widget.workoutTitle.toUpperCase()}',
                style: AppTypography.display(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textDark,
                  letterSpacing: 0.5,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStepperBox({
    required String label,
    required String value,
    required VoidCallback onMinus,
    required VoidCallback onPlus,
    required Key minusKey,
    required Key plusKey,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: AppTypography.mono(
              fontSize: 10,
              fontWeight: FontWeight.w500,
              color: AppColors.textMuted,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: AppTypography.display(
                fontSize: 28,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              GestureDetector(
                key: minusKey,
                onTap: onMinus,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  child: Text(
                    '−',
                    style: AppTypography.mono(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
              ),
              GestureDetector(
                key: plusKey,
                onTap: onPlus,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  child: Text(
                    '+',
                    style: AppTypography.mono(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textMuted,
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
