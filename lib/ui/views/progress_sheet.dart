import 'package:flutter/material.dart';

import '../../domain/models/models.dart';
import '../theme/app_theme.dart';
import '../view_models/workout_view_model.dart';
import '../widgets/common_widgets.dart';

enum ProgressType { weight, reps, sets }

class ProgressSheet extends StatefulWidget {
  final WorkoutViewModel viewModel;
  final Exercise exercise;

  const ProgressSheet({
    super.key,
    required this.viewModel,
    required this.exercise,
  });

  @override
  State<ProgressSheet> createState() => _ProgressSheetState();
}

class _ProgressSheetState extends State<ProgressSheet> {
  ProgressType _selectedType = ProgressType.weight;
  int _selectedPercent = 4; // default +4%
  DateTime? _lastLoggedAt;
  bool _allRepsHit = false;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  @override
  void didUpdateWidget(covariant ProgressSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.exercise.id != widget.exercise.id) _loadHistory();
  }

  Future<void> _loadHistory() async {
    final last = await widget.viewModel.lastLoggedAtForExercise(
      widget.exercise,
    );
    final hit = await widget.viewModel.allRepsHitLastTime(widget.exercise);
    if (!mounted) return;
    setState(() {
      _lastLoggedAt = last;
      _allRepsHit = hit;
    });
  }

  double get _baseWeight {
    if (widget.exercise.sets.isNotEmpty) {
      final initial = widget.exercise.sets.first.loggedWeight;
      return widget.viewModel.preferredUnit == WeightUnit.kg
          ? initial
          : WeightUnit.kg.toLb(initial);
    }
    return 100.0;
  }

  double get _newWeight {
    return DomainCalculations.calculateProgressionWeight(
      baseWeight: _baseWeight,
      percentIncrease: _selectedPercent.toDouble(),
      unit: widget.viewModel.preferredUnit,
    );
  }

  double get _rawCalculatedWeight {
    return _baseWeight * (1.0 + (_selectedPercent / 100.0));
  }

  double get _e1rmAt4Reps {
    return DomainCalculations.calculateE1RM(weight: _newWeight, reps: 4);
  }

  int get _baseReps =>
      widget.exercise.sets.isEmpty ? 4 : widget.exercise.sets.first.targetReps;

  int get _baseSets =>
      widget.exercise.sets.isEmpty ? 1 : widget.exercise.sets.length;

  String get _headerLabel {
    final last = _lastLoggedAt;
    if (last == null) return 'NO HISTORY YET · START LIGHT';
    final days = DateTime.now().difference(last).inDays;
    if (days < 7) return 'LAST LOGGED THIS WEEK';
    final weeks = (days / 7).floor();
    final period = weeks == 1 ? '1 WEEK' : '$weeks WEEKS';
    return '$period AT THIS WEIGHT · ${_allRepsHit ? 'ALL REPS HIT' : 'BUILD TO THE TOP REP'}';
  }

  @override
  Widget build(BuildContext context) {
    final unitLabel = widget.viewModel.preferredUnit.label;
    final nowWeightStr = _baseWeight % 1 == 0
        ? _baseWeight.toInt().toString()
        : _baseWeight.toStringAsFixed(1);
    final newWeightStr = _newWeight % 1 == 0
        ? _newWeight.toInt().toString()
        : _newWeight.toStringAsFixed(1);
    final rawStr = _rawCalculatedWeight % 1 == 0
        ? _rawCalculatedWeight.toInt().toString()
        : _rawCalculatedWeight.toStringAsFixed(1);
    final e1rmStr = _e1rmAt4Reps.round().toString();

    final isWarning = _selectedPercent > 5;
    final nowValue = switch (_selectedType) {
      ProgressType.weight => '$nowWeightStr $unitLabel',
      ProgressType.reps => '$_baseReps reps',
      ProgressType.sets => '$_baseSets sets',
    };
    final newValue = switch (_selectedType) {
      ProgressType.weight => newWeightStr,
      ProgressType.reps => '${_baseReps + 1}',
      ProgressType.sets => '${_baseSets + 1}',
    };
    final newCaption = switch (_selectedType) {
      ProgressType.weight => unitLabel,
      ProgressType.reps => 'reps',
      ProgressType.sets => 'sets',
    };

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

          // Header
          Text(
            _headerLabel,
            style: AppTypography.mono(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.6,
              color: AppColors.textMuted,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'PROGRESS ${widget.exercise.name.toUpperCase()}',
            style: AppTypography.display(fontSize: 30, height: 1.0),
          ),
          const SizedBox(height: 16),

          // Switcher: WEIGHT | REPS | SETS
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                _buildSwitcherTab(label: 'WEIGHT', type: ProgressType.weight),
                _buildSwitcherTab(label: 'REPS', type: ProgressType.reps),
                _buildSwitcherTab(label: 'SETS', type: ProgressType.sets),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // NOW vs NEW card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'NOW',
                      style: AppTypography.mono(
                        fontSize: 10.5,
                        color: AppColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      nowValue,
                      style: AppTypography.body(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
                Text(
                  '→',
                  style: AppTypography.mono(
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSubtle,
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'NEW · ${newCaption.toUpperCase()}',
                      style: AppTypography.mono(
                        fontSize: 10.5,
                        color: AppColors.textMuted,
                      ),
                    ),
                    Text(
                      newValue,
                      style: AppTypography.display(
                        fontSize: 52,
                        height: 1.0,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          if (_selectedType == ProgressType.weight) ...[
            // Overload chips: +3%, +4%, +5%, Custom +10%
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [3, 4, 5, 10].map((pct) {
                final isSelected = _selectedPercent == pct;
                final label = pct == 10 ? 'Custom +10%' : '+$pct%';
                final chipBg = isSelected
                    ? (pct > 5
                          ? AppColors.coachingAmber
                          : AppColors.primaryLime)
                    : AppColors.surface3;
                final chipColor = isSelected
                    ? AppColors.textDark
                    : AppColors.textPrimary;

                return InkWell(
                  key: Key('overload-chip-$pct'),
                  onTap: () => setState(() => _selectedPercent = pct),
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    height: 44,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: chipBg,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      label,
                      style: AppTypography.mono(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: chipColor,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
          ],

          // Turn 10e: Light lift step warning
          if (widget.viewModel.coachingTipsEnabled &&
              DomainCalculations.isPlateStepOverFivePercent(
                workingWeight: _baseWeight,
                unit: widget.viewModel.preferredUnit,
              ) &&
              _selectedType == ProgressType.weight) ...[
            const SizedBox(height: 14),
            Container(
              key: const Key('light-lift-warning-card'),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.coachingCardBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.coachingCardBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        'LIGHT LIFT STEP WARNING',
                        style: AppTypography.mono(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: AppColors.coachingAmber,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  RichText(
                    text: TextSpan(
                      style: AppTypography.body(
                        fontSize: 13,
                        color: const Color(0xFFE6DCC4),
                        height: 1.45,
                      ),
                      children: [
                        TextSpan(
                          text:
                              '${widget.viewModel.preferredUnit == WeightUnit.kg ? '2.5 kg' : '5 lb'} plate jump is >5% of working weight ($nowWeightStr $unitLabel). ',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const TextSpan(
                          text: 'Recommend +1 rep instead or using smaller fractional plates.',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  InkWell(
                    key: const Key('switch-to-plus-one-rep-btn'),
                    onTap: () {
                      setState(() {
                        _selectedType = ProgressType.reps;
                      });
                    },
                    child: Text(
                      'Switch to +1 rep instead ›',
                      style: AppTypography.mono(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.coachingAmber,
                      ).copyWith(decoration: TextDecoration.underline),
                    ),
                  ),
                ],
              ),
            ),
          ],

          // Explanatory text or warning banner
          if (_selectedType == ProgressType.weight && !isWarning)
            Text(
              '$rawStr rounded to the nearest plate. Estimated 1RM ≈ $e1rmStr at 4 reps.',
              style: AppTypography.body(
                fontSize: 13,
                color: const Color(0xFFA8A99F),
                height: 1.45,
              ),
            )
          else if (_selectedType == ProgressType.weight)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.coachingCardBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.coachingCardBorder),
              ),
              child: RichText(
                text: TextSpan(
                  style: AppTypography.body(
                    fontSize: 13,
                    color: const Color(0xFFE6DCC4),
                    height: 1.45,
                  ),
                  children: const [
                    TextSpan(
                      text: 'Above the ~3–5%/week guideline. ',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppColors.coachingAmber,
                      ),
                    ),
                    TextSpan(
                      text: 'Fine now and then, but big jumps usually stall sooner and raise injury risk.',
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 20),

          // Primary button follows the selected dimension.
          PillButton(
            key: const Key('set-new-weight-btn'),
            label: switch (_selectedType) {
              ProgressType.weight => 'SET NEW WEIGHT',
              ProgressType.reps => 'ADD A REP',
              ProgressType.sets => 'ADD A SET',
            },
            height: 58,
            onTap: () {
              switch (_selectedType) {
                case ProgressType.weight:
                  final weightInKg =
                      widget.viewModel.preferredUnit == WeightUnit.kg
                      ? _newWeight
                      : WeightUnit.lb.toKg(_newWeight);
                  widget.viewModel.progressExercise(
                    exerciseId: widget.exercise.id,
                    newWeight: weightInKg,
                  );
                case ProgressType.reps:
                  widget.viewModel.progressExercise(
                    exerciseId: widget.exercise.id,
                    newReps: _baseReps + 1,
                  );
                case ProgressType.sets:
                  widget.viewModel.progressExercise(
                    exerciseId: widget.exercise.id,
                    newSets: _baseSets + 1,
                  );
              }
              Navigator.of(context).pop();
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSwitcherTab({
    required String label,
    required ProgressType type,
  }) {
    final isSelected = _selectedType == type;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _selectedType = type),
        borderRadius: BorderRadius.circular(9),
        child: Container(
          height: 38,
          decoration: BoxDecoration(
            color: isSelected ? AppColors.textPrimary : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: AppTypography.mono(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: isSelected ? AppColors.textDark : AppColors.textMuted,
            ),
          ),
        ),
      ),
    );
  }
}
