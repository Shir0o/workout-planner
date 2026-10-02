import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../view_models/workout_view_model.dart';
import 'share_to_ai_sheet.dart';

class PlanDetailView extends StatelessWidget {
  final WorkoutViewModel viewModel;

  const PlanDetailView({super.key, required this.viewModel});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        final plan = viewModel.currentPlan;
        if (plan == null) {
          return const Scaffold(
            backgroundColor: AppColors.background,
            body: Center(child: Text('No plan')),
          );
        }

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
                    key: const Key('plan-detail-back-settings'),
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
                    'PLAN · ACTIVE · WEEK ${plan.currentWeek} OF ${plan.totalWeeks}'
                        .toUpperCase(),
                    style: AppTypography.mono(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.6,
                    ),
                  ),
                  const SizedBox(height: 8),

                  Text(
                    'FULL BODY\n3× A WEEK',
                    style: AppTypography.display(fontSize: 44, height: 0.95),
                  ),
                  const SizedBox(height: 12),

                  Row(
                    children: [
                      Text(
                        '${plan.workouts.length} workouts',
                        style: AppTypography.mono(
                          fontSize: 12,
                          color: const Color(0xFFC9CAC1),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Text(
                        '~60 min',
                        style: AppTypography.mono(
                          fontSize: 12,
                          color: const Color(0xFFC9CAC1),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Text(
                        'Strength + size',
                        style: AppTypography.mono(
                          fontSize: 12,
                          color: const Color(0xFFC9CAC1),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // Based on card
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.surface1,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'BASED ON',
                          style: AppTypography.mono(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.6,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Optimal Protocols to Build Strength & Grow Muscles',
                          style: AppTypography.body(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            height: 1.3,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Dr. Andy Galpin · Huberman Lab Guest Series, Ep. 2',
                          style: AppTypography.body(
                            fontSize: 13,
                            fontWeight: FontWeight.w400,
                            color: const Color(0xFFA8A99F),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'youtube.com/watch?v=Gu04f6aFuBY ↗',
                          style: AppTypography.mono(
                            fontSize: 12,
                            color: AppColors.primaryLime,
                          ).copyWith(decoration: TextDecoration.underline),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Share to AI button
                  InkWell(
                    key: const Key('plan-detail-share-to-ai-btn'),
                    onTap: () {
                      ShareToAiSheet.show(context, viewModel: viewModel);
                    },
                    borderRadius: BorderRadius.circular(22),
                    child: Container(
                      height: 44,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: const Color(0xFF1C2310),
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(
                          color: const Color(0xFF3A4A1C),
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        'Share to AI',
                        style: AppTypography.mono(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primaryLime,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),

                  // Why it's built this way
                  Text(
                    "WHY IT'S BUILT THIS WAY",
                    style: AppTypography.mono(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.6,
                    ),
                  ),
                  const SizedBox(height: 10),

                  Column(
                    children: [
                      _buildReasonItem(
                        '01',
                        'Full body every session.',
                        'Miss a day and no muscle waits long. The plan survives a busy week.',
                      ),
                      _buildReasonItem(
                        '02',
                        'Heavy lifts first.',
                        '4×4, 3–5 min rest, move the bar fast. Your nervous system is freshest at the start.',
                      ),
                      _buildReasonItem(
                        '03',
                        'Then volume.',
                        'Accessories stop about 2 reps short of failure. Aim for 10–20 hard sets per muscle per week.',
                      ),
                      _buildReasonItem(
                        '04',
                        'Push, pull, squat, hinge, rotate.',
                        'One- and two-leg work, with legs getting as many sets as upper body.',
                      ),
                      _buildReasonItem(
                        '05',
                        'Tempo 3-1-1.',
                        'Lower for 3 seconds, pause briefly, then lift fast with control. Warm-up sets do not count toward volume.',
                      ),
                      _buildReasonItem(
                        '06',
                        'Keep exercises 6–12 weeks.',
                        'Changing them often hides progress. Add 3–5% load when reps are earned.',
                      ),
                      _buildReasonItem(
                        '07',
                        'Bad days are normal.',
                        'Expect 10–50% of sessions to be cut short. Keep the heavy lift and drop accessories.',
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildReasonItem(String num, String bold, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2.0),
            child: Text(
              num,
              style: AppTypography.mono(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.textSubtle,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: RichText(
              text: TextSpan(
                style: AppTypography.body(
                  fontSize: 14,
                  fontWeight: FontWeight.w400,
                  color: const Color(0xFFD6D7CE),
                  height: 1.45,
                ),
                children: [
                  TextSpan(
                    text: '$bold ',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  TextSpan(text: text),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
