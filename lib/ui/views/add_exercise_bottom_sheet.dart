import 'package:flutter/material.dart';

import '../../domain/models/models.dart';
import '../theme/app_theme.dart';
import '../view_models/workout_view_model.dart';

class AddExerciseBottomSheet extends StatefulWidget {
  final WorkoutViewModel viewModel;
  final String? workoutId;
  final String workoutTitle;
  final Exercise? exercise;

  const AddExerciseBottomSheet({
    super.key,
    required this.viewModel,
    required this.workoutTitle,
    this.workoutId,
    this.exercise,
  });

  bool get isEditing => exercise != null;

  static Future<void> show(
    BuildContext context, {
    required WorkoutViewModel viewModel,
    required String workoutTitle,
    String? workoutId,
    Exercise? exercise,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => AddExerciseBottomSheet(
        viewModel: viewModel,
        workoutId: workoutId,
        workoutTitle: workoutTitle,
        exercise: exercise,
      ),
    );
  }

  @override
  State<AddExerciseBottomSheet> createState() => _AddExerciseBottomSheetState();
}

class _AddExerciseBottomSheetState extends State<AddExerciseBottomSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _weightController;
  late ExerciseRole _selectedRole;
  late int _sets;
  late int _reps;
  late int _restSeconds;

  List<String> _suggestions = [];

  bool get _isEditing => widget.exercise != null;

  WeightUnit get _unit => widget.viewModel.preferredUnit;

  double get _weightStep => _unit == WeightUnit.kg ? 2.5 : 5.0;

  double get _weightValue =>
      double.tryParse(_weightController.text.trim().replaceAll(',', '.')) ?? 0;

  @override
  void initState() {
    super.initState();
    final exercise = widget.exercise;
    _nameController = TextEditingController(
      text: exercise?.name ?? 'Face pull',
    );
    _selectedRole = exercise?.role ?? ExerciseRole.hyp;
    _sets = exercise == null || exercise.sets.isEmpty
        ? 3
        : exercise.sets.length.clamp(1, 20).toInt();
    _reps = exercise == null || exercise.sets.isEmpty
        ? 15
        : exercise.sets.first.targetReps;
    _restSeconds = exercise?.restTargetSeconds ?? 90;

    final weightKg = exercise == null || exercise.sets.isEmpty
        ? 0.0
        : exercise.sets.first.unit.toKg(exercise.sets.first.targetWeight);
    _weightController = TextEditingController(
      text: _formatWeight(
        _unit == WeightUnit.kg ? weightKg : WeightUnit.kg.toLb(weightKg),
      ),
    );

    if (!_isEditing) _updateDefaultRestForRole(_selectedRole);
    _nameController.addListener(_onNameChanged);
    _loadSuggestions();
  }

  void _onNameChanged() {
    setState(() {});
  }

  bool get _canSubmit => _nameController.text.trim().isNotEmpty;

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
    _weightController.dispose();
    super.dispose();
  }

  void _onRoleChanged(ExerciseRole role) {
    if (_selectedRole == role) return;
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
      _sets = (_sets + delta).clamp(1, 20).toInt();
    });
  }

  void _adjustReps(int delta) {
    setState(() {
      _reps = (_reps + delta).clamp(1, 100).toInt();
    });
  }

  void _adjustRest(int deltaSeconds) {
    setState(() {
      _restSeconds = (_restSeconds + deltaSeconds).clamp(0, 600).toInt();
    });
  }

  void _adjustWeight(double delta) {
    final next = (_weightValue + delta).clamp(0.0, 999.0).toDouble();
    setState(() {
      _weightController.text = _formatWeight(next);
      _weightController.selection = TextSelection.collapsed(
        offset: _weightController.text.length,
      );
    });
  }

  String _formatWeight(double value) {
    if (value % 1 == 0) return value.toInt().toString();
    return value.toStringAsFixed(1);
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
    final workoutId = widget.workoutId ?? widget.viewModel.selectedWorkout?.id;
    if (workoutId == null) return;

    final weightKg = _unit
        .toKg(_weightValue.clamp(0.0, 999.0).toDouble())
        .clamp(0.0, 999.0)
        .toDouble();
    final exercise = widget.exercise;
    if (exercise == null) {
      widget.viewModel.addExerciseToWorkout(
        workoutId: workoutId,
        name: name,
        role: _selectedRole,
        setsCount: _sets,
        repsCount: _reps,
        restSeconds: _restSeconds,
        weightKg: weightKg,
      );
    } else {
      widget.viewModel.updateExercise(
        workoutId: workoutId,
        exerciseId: exercise.id,
        draft: ExerciseDraft(
          name: name,
          role: _selectedRole,
          sets: _sets,
          reps: _reps,
          weightKg: weightKg,
          restSeconds: _restSeconds,
        ),
      );
    }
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
      child: SingleChildScrollView(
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
              _isEditing ? 'EDIT EXERCISE' : 'NEW EXERCISE',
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
            if (!_isEditing && _suggestions.isNotEmpty)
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
                      constraints: const BoxConstraints(minHeight: 44),
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 11),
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
                        height: 44,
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

            // Weight: type it or step by a plate
            Container(
              height: 60,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  _buildWeightStepButton(
                    key: const Key('stepper-weight-minus'),
                    label: '−',
                    onTap: _weightValue > 0
                        ? () => _adjustWeight(-_weightStep)
                        : null,
                  ),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'WEIGHT',
                          style: AppTypography.mono(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w500,
                            color: AppColors.textMuted,
                            letterSpacing: 0.6,
                          ),
                        ),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                key: const Key('exercise-weight-input'),
                                controller: _weightController,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                textAlign: TextAlign.center,
                                style: AppTypography.display(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                ),
                                decoration: const InputDecoration(
                                  border: InputBorder.none,
                                  isDense: true,
                                  contentPadding: EdgeInsets.zero,
                                  hintText: '0',
                                  hintStyle: TextStyle(
                                    color: AppColors.textSubtle,
                                  ),
                                ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.only(right: 10),
                              child: Text(
                                _unit.label,
                                style: AppTypography.mono(
                                  fontSize: 11,
                                  color: AppColors.textMuted,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  _buildWeightStepButton(
                    key: const Key('stepper-weight-plus'),
                    label: '+',
                    onTap: () => _adjustWeight(_weightStep),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Submit CTA
            InkWell(
              key: const Key('add-exercise-submit-btn'),
              onTap: _canSubmit ? _submit : null,
              borderRadius: BorderRadius.circular(32),
              child: Container(
                height: 64,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: _canSubmit
                      ? AppColors.primaryLime
                      : AppColors.surface3,
                  borderRadius: BorderRadius.circular(32),
                ),
                alignment: Alignment.center,
                child: Text(
                  _isEditing
                      ? 'SAVE CHANGES'
                      : 'ADD TO ${widget.workoutTitle.toUpperCase()}',
                  style: AppTypography.display(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: _canSubmit
                        ? AppColors.textDark
                        : AppColors.textSubtle,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ),
          ],
        ),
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
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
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
              _buildStepTap(key: minusKey, label: '−', onTap: onMinus),
              _buildStepTap(key: plusKey, label: '+', onTap: onPlus),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStepTap({
    required Key key,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: 44,
        height: 44,
        child: Center(
          child: Text(
            label,
            style: AppTypography.mono(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AppColors.textMuted,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildWeightStepButton({
    required Key key,
    required String label,
    required VoidCallback? onTap,
  }) {
    return InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        width: 44,
        height: 44,
        child: Center(
          child: Text(
            label,
            style: AppTypography.mono(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: onTap == null
                  ? AppColors.textSubtle
                  : AppColors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}
