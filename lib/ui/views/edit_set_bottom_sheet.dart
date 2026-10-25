import 'package:flutter/material.dart';

import '../../domain/models/models.dart';
import '../theme/app_theme.dart';
import '../view_models/workout_view_model.dart';
import '../widgets/common_widgets.dart';

class EditSetBottomSheet extends StatefulWidget {
  final WorkoutViewModel viewModel;
  final Exercise exercise;
  final WorkoutSet workoutSet;

  const EditSetBottomSheet({
    super.key,
    required this.viewModel,
    required this.exercise,
    required this.workoutSet,
  });

  @override
  State<EditSetBottomSheet> createState() => _EditSetBottomSheetState();
}

class _EditSetBottomSheetState extends State<EditSetBottomSheet> {
  late double _weight;
  late int _reps;
  late WeightUnit _unit;

  @override
  void initState() {
    super.initState();
    _unit = widget.viewModel.preferredUnit;
    final initialKgWeight = widget.workoutSet.loggedWeight;
    _weight = _unit == WeightUnit.kg
        ? initialKgWeight
        : WeightUnit.kg.toLb(initialKgWeight);
    _reps = widget.workoutSet.loggedReps;
  }

  void _switchUnit(WeightUnit newUnit) {
    if (_unit == newUnit) return;
    setState(() {
      if (newUnit == WeightUnit.lb) {
        _weight = WeightUnit.kg.toLb(_weight);
      } else {
        _weight = WeightUnit.lb.toKg(_weight);
      }
      _unit = newUnit;
      widget.viewModel.setWeightUnit(newUnit);
    });
  }

  void _adjustWeight(double delta) {
    setState(() {
      _weight = (_weight + delta).clamp(0.0, 999.0);
    });
  }

  void _adjustReps(int delta) {
    setState(() {
      _reps = (_reps + delta).clamp(1, 99);
    });
  }

  void _save(bool markCompleted) {
    final weightInKg = _unit == WeightUnit.kg
        ? _weight
        : WeightUnit.lb.toKg(_weight);

    widget.viewModel.updateSetDetails(
      exerciseId: widget.exercise.id,
      setId: widget.workoutSet.id,
      weight: weightInKg,
      reps: _reps,
      markCompleted: markCompleted,
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final weightStep = _unit == WeightUnit.kg ? 2.5 : 5.0;
    final weightStr = _weight % 1 == 0
        ? _weight.toInt().toString()
        : _weight.toStringAsFixed(1);

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface2,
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
        children: [
          // Drag handle
          Container(
            width: 40,
            height: 5,
            decoration: BoxDecoration(
              color: AppColors.borderMedium,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          const SizedBox(height: 18),

          // Header: SET X · EXERCISE NAME and KG/LB toggle
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'SET ${widget.workoutSet.setNumber}',
                      style: AppTypography.mono(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.6,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      widget.exercise.name.toUpperCase(),
                      style: AppTypography.display(fontSize: 26, height: 1.0),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    _buildUnitTogglePill(
                      label: 'KG',
                      isSelected: _unit == WeightUnit.kg,
                      onTap: () => _switchUnit(WeightUnit.kg),
                    ),
                    _buildUnitTogglePill(
                      label: 'LB',
                      isSelected: _unit == WeightUnit.lb,
                      onTap: () => _switchUnit(WeightUnit.lb),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Weight Stepper
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                _buildStepperButton(
                  label: '−',
                  onTap: () => _adjustWeight(-weightStep),
                ),
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        weightStr,
                        style: AppTypography.display(fontSize: 44, height: 1),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'WEIGHT · ${_unit.label.toUpperCase()}',
                        style: AppTypography.mono(
                          fontSize: 10.5,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                _buildStepperButton(
                  label: '+',
                  onTap: () => _adjustWeight(weightStep),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // Reps Stepper
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                _buildStepperButton(label: '−', onTap: () => _adjustReps(-1)),
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        '$_reps',
                        style: AppTypography.display(fontSize: 44, height: 1),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'REPS',
                        style: AppTypography.mono(
                          fontSize: 10.5,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                _buildStepperButton(label: '+', onTap: () => _adjustReps(1)),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // Buttons: Cancel, Save (keeps the set open), Save & mark done
          Row(
            children: [
              InkWell(
                onTap: () => Navigator.of(context).pop(),
                borderRadius: BorderRadius.circular(29),
                child: Container(
                  height: 58,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  decoration: BoxDecoration(
                    color: AppColors.surface3,
                    borderRadius: BorderRadius.circular(29),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    'Cancel',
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
                  key: const Key('edit-set-save-btn'),
                  onTap: () => _save(false),
                  borderRadius: BorderRadius.circular(29),
                  child: Container(
                    height: 58,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(29),
                      border: Border.all(
                        color: AppColors.borderMedium,
                        width: 1.5,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      'SAVE',
                      style: AppTypography.display(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          PillButton(
            label: 'SAVE & MARK DONE',
            height: 58,
            onTap: () => _save(true),
          ),
        ],
      ),
    );
  }

  Widget _buildUnitTogglePill({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(9),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.surface3 : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Text(
          label,
          style: AppTypography.mono(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: isSelected ? AppColors.textPrimary : AppColors.textMuted,
          ),
        ),
      ),
    );
  }

  Widget _buildStepperButton({
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: 60,
        height: 60,
        decoration: BoxDecoration(
          color: AppColors.surface3,
          borderRadius: BorderRadius.circular(16),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: AppTypography.body(fontSize: 28, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}
