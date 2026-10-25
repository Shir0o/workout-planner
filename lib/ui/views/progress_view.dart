import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../../domain/models/models.dart';
import '../view_models/workout_view_model.dart';

class ProgressView extends StatefulWidget {
  final WorkoutViewModel viewModel;

  const ProgressView({super.key, required this.viewModel});

  @override
  State<ProgressView> createState() => _ProgressViewState();
}

class _ProgressViewState extends State<ProgressView> {
  final int _deloadWeek = 6;
  bool _setsAdded = false;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        final unit = widget.viewModel.preferredUnit.label;
        final currentWeek = widget.viewModel.currentTrainingWeek;
        final weeksUntilDeload = (_deloadWeek - currentWeek).clamp(
          0,
          _deloadWeek,
        );

        // Real sets from the last 7 days of logs
        final weekly = widget.viewModel.weeklySetsByMuscle;
        final chestSets = weekly[MuscleGroup.chest]!;
        final backSets = weekly[MuscleGroup.back]!;
        final shoulderSets = weekly[MuscleGroup.shoulders]!;
        final quadSets = weekly[MuscleGroup.quads]!;
        final hamSets = weekly[MuscleGroup.hamsGlutes]!;
        final rotSets = weekly[MuscleGroup.rotation]!;
        final e1rms = widget.viewModel.e1rmEntries;
        final showUpperTip =
            chestSets + backSets + shoulderSets > 0 &&
            (chestSets < 10 || backSets < 10 || shoulderSets < 10);

        final upperTotal = chestSets + backSets + shoulderSets;
        final lowerTotal = quadSets + hamSets;

        return Scaffold(
          backgroundColor: AppColors.background,
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Back ← Settings
                  InkWell(
                    key: const Key('progress-back-settings'),
                    onTap: () => Navigator.of(context).pop(),
                    borderRadius: BorderRadius.circular(4),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Text(
                        '← Settings',
                        style: AppTypography.mono(
                          fontSize: 12,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  Text(
                    'PROGRESS',
                    style: AppTypography.display(fontSize: 44, height: 0.95),
                  ),
                  const SizedBox(height: 18),

                  // Deload Card (Interactive countdown)
                  InkWell(
                    key: const Key('progress-deload-card'),
                    onTap: null,
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.surface1,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'DELOAD',
                                style: AppTypography.mono(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 0.6,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                currentWeek > _deloadWeek
                                    ? 'Deload due now'
                                    : currentWeek == _deloadWeek
                                    ? 'This week · week $_deloadWeek'
                                    : 'In $weeksUntilDeload weeks · week $_deloadWeek',
                                style: AppTypography.body(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  color: currentWeek >= _deloadWeek
                                      ? AppColors.coachingAmber
                                      : AppColors.textPrimary,
                                ),
                              ),
                            ],
                          ),
                          Text(
                            'A lighter week so you\nrecover and keep progressing',
                            textAlign: TextAlign.right,
                            style: AppTypography.body(
                              fontSize: 12,
                              fontWeight: FontWeight.w400,
                              color: AppColors.textMuted,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),

                  // Sets per week Header
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'SETS PER WEEK',
                        style: AppTypography.mono(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.6,
                        ),
                      ),
                      Text(
                        'TARGET 10–20',
                        style: AppTypography.mono(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Muscle Bars (target 10-20, under-target badge in amber)
                  Column(
                    children: [
                      _buildMuscleBar(
                        'Chest',
                        chestSets,
                        20,
                        isAmber: chestSets < 10,
                      ),
                      const SizedBox(height: 10),
                      _buildMuscleBar(
                        'Back',
                        backSets,
                        20,
                        isAmber: backSets < 10,
                      ),
                      const SizedBox(height: 10),
                      _buildMuscleBar(
                        'Shoulders',
                        shoulderSets,
                        20,
                        isAmber: shoulderSets < 10,
                      ),
                      const SizedBox(height: 10),
                      _buildMuscleBar(
                        'Quads',
                        quadSets,
                        20,
                        isAmber: quadSets < 10,
                      ),
                      const SizedBox(height: 10),
                      _buildMuscleBar(
                        'Hams / glutes',
                        hamSets,
                        20,
                        isAmber: hamSets < 10,
                      ),
                      const SizedBox(height: 10),
                      _buildMuscleBar(
                        'Rotation',
                        rotSets,
                        20,
                        isAmber: false,
                        isMuted: true,
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Balance Summary (Upper 20 · Lower 20 BALANCED)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surface1,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        RichText(
                          text: TextSpan(
                            style: AppTypography.body(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: AppColors.textPrimary,
                            ),
                            children: [
                              const TextSpan(text: 'Upper '),
                              TextSpan(
                                text: '$upperTotal',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const TextSpan(text: ' · Lower '),
                              TextSpan(
                                text: '$lowerTotal',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          upperTotal == lowerTotal ? 'BALANCED' : 'UNBALANCED',
                          style: AppTypography.mono(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: upperTotal == lowerTotal
                                ? AppColors.primaryLime
                                : AppColors.coachingAmber,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Coaching Tip Card
                  if (showUpperTip)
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
                            'This plan puts strength first. For more size in your upper body, add one set to each push and pull exercise to reach about 10 per week.',
                            style: AppTypography.body(
                              fontSize: 13.5,
                              color: const Color(0xFFE6DCC4),
                              height: 1.45,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              InkWell(
                                key: const Key('coaching-add-sets-btn'),
                                onTap: () {
                                  final changed = widget.viewModel
                                      .addSetToHypertrophyLifts();
                                  setState(() {
                                    _setsAdded = changed > 0;
                                  });
                                  if (changed == 0) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'This workout has no hypertrophy lifts to add to.',
                                        ),
                                      ),
                                    );
                                  }
                                },
                                child: Text(
                                  _setsAdded ? 'Sets added ✓' : 'Add sets',
                                  style: AppTypography.body(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.coachingAmber,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 14),
                              InkWell(
                                key: const Key('coaching-not-now-btn'),
                                onTap: () {
                                  setState(() {
                                    _setsAdded = false;
                                  });
                                },
                                child: Text(
                                  'Not now',
                                  style: AppTypography.body(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textMuted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 22),

                  // Estimated 1RM Header
                  Text(
                    'ESTIMATED 1RM',
                    style: AppTypography.mono(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.6,
                    ),
                  ),
                  const SizedBox(height: 6),

                  if (e1rms.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        'Log a heavy set (5 reps or fewer) to see your estimated 1RM.',
                        key: const Key('progress-e1rm-empty'),
                        style: AppTypography.body(
                          fontSize: 13,
                          color: AppColors.textMuted,
                        ),
                      ),
                    )
                  else
                    for (int i = 0; i < e1rms.length; i++)
                      _buildE1rmRow(
                        e1rms[i].exerciseName,
                        _inPreferredUnit(e1rms[i].e1rmKg),
                        _deltaLabel(e1rms[i].deltaKg),
                        unit,
                        isLast: i == e1rms.length - 1,
                      ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  double _inPreferredUnit(double kg) =>
      widget.viewModel.preferredUnit == WeightUnit.kg
      ? kg
      : WeightUnit.kg.toLb(kg);

  String _deltaLabel(double? deltaKg) {
    if (deltaKg == null) return '—';
    final d = _inPreferredUnit(deltaKg).round();
    if (d > 0) return '↑ $d';
    if (d < 0) return '↓ ${-d}';
    return '—';
  }

  Widget _buildMuscleBar(
    String name,
    int sets,
    int maxTarget, {
    required bool isAmber,
    bool isMuted = false,
  }) {
    final ratio = (sets / maxTarget).clamp(0.0, 1.0);
    final barColor = isMuted
        ? AppColors.textSubtle
        : (isAmber ? AppColors.coachingAmber : AppColors.primaryLime);

    return Row(
      children: [
        SizedBox(
          width: 95,
          child: Text(
            name,
            style: AppTypography.body(
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        Expanded(
          child: Container(
            height: 10,
            decoration: BoxDecoration(
              color: AppColors.surface2,
              borderRadius: BorderRadius.circular(5),
            ),
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: ratio,
              child: Container(
                decoration: BoxDecoration(
                  color: barColor,
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        SizedBox(
          width: 24,
          child: Text(
            '$sets',
            textAlign: TextAlign.right,
            style: AppTypography.mono(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: barColor,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildE1rmRow(
    String liftName,
    double value,
    String delta,
    String unit, {
    bool isLast = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: isLast
            ? null
            : const Border(
                bottom: BorderSide(color: AppColors.borderLight, width: 1),
              ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            liftName,
            style: AppTypography.body(
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
          Row(
            children: [
              Text(
                '${value.toInt()} $unit',
                style: AppTypography.mono(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                delta,
                style: AppTypography.mono(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: delta.startsWith('↑')
                      ? AppColors.primaryLime
                      : AppColors.textMuted,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
