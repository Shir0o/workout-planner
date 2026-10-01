import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../../domain/models/models.dart';
import '../view_models/workout_view_model.dart';

class ProgressView extends StatelessWidget {
  final WorkoutViewModel viewModel;

  const ProgressView({super.key, required this.viewModel});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        final unit = viewModel.preferredUnit.label;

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

                  // Deload Card
                  Container(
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
                              'In 4 weeks · week 6',
                              style: AppTypography.body(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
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

                  // Muscle Bars
                  Column(
                    children: [
                      _buildMuscleBar('Chest', 7, 20, isAmber: true),
                      const SizedBox(height: 10),
                      _buildMuscleBar('Back', 9, 20, isAmber: true),
                      const SizedBox(height: 10),
                      _buildMuscleBar('Shoulders', 4, 20, isAmber: true),
                      const SizedBox(height: 10),
                      _buildMuscleBar('Quads', 10, 20, isAmber: false),
                      const SizedBox(height: 10),
                      _buildMuscleBar('Hams / glutes', 10, 20, isAmber: false),
                      const SizedBox(height: 10),
                      _buildMuscleBar(
                        'Rotation',
                        9,
                        20,
                        isAmber: false,
                        isMuted: true,
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Balance Summary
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
                            children: const [
                              TextSpan(text: 'Upper '),
                              TextSpan(
                                text: '20',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                              TextSpan(text: ' · Lower '),
                              TextSpan(
                                text: '20',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          'BALANCED',
                          style: AppTypography.mono(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primaryLime,
                          ),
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

                  _buildE1rmRow('Back squat', 113, '↑ 3', unit),
                  _buildE1rmRow('Trap-bar deadlift', 158, '↑ 5', unit),
                  _buildE1rmRow('Bench press', 91, '—', unit),
                  _buildE1rmRow(
                    'Overhead press',
                    52,
                    '↑ 1',
                    unit,
                    isLast: true,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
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
