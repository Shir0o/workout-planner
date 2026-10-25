import 'package:flutter/material.dart';

import '../../domain/models/models.dart';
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

        final minutes = averageMinutes(plan);
        final reasons = rationalePoints(plan.whyFullBody);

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
                    'PLAN · ACTIVE · WEEK ${viewModel.currentPlanWeek} OF ${plan.totalWeeks}'
                        .toUpperCase(),
                    style: AppTypography.mono(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.6,
                    ),
                  ),
                  const SizedBox(height: 8),

                  Text(
                    plan.name.toUpperCase(),
                    style: AppTypography.display(fontSize: 44, height: 0.95),
                  ),
                  const SizedBox(height: 12),

                  Wrap(
                    spacing: 14,
                    runSpacing: 4,
                    children: [
                      _buildMeta('${plan.workouts.length} workouts'),
                      if (minutes != null) _buildMeta('~$minutes min'),
                      _buildMeta('${plan.totalWeeks} wks'),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // Based on card
                  if (plan.sourceCitation.trim().isNotEmpty) ...[
                    Container(
                      width: double.infinity,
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
                            plan.sourceCitation.trim(),
                            key: const Key('plan-detail-citation'),
                            style: AppTypography.body(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              height: 1.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],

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
                        border: Border.all(color: const Color(0xFF3A4A1C)),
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

                  // Why it's built this way
                  if (reasons.isNotEmpty) ...[
                    const SizedBox(height: 22),
                    Text(
                      "WHY IT'S BUILT THIS WAY",
                      style: AppTypography.mono(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.6,
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (reasons.length == 1)
                      _buildReasonText(reasons.single)
                    else
                      for (var i = 0; i < reasons.length; i++)
                        _buildReasonItem(
                          (i + 1).toString().padLeft(2, '0'),
                          reasons[i],
                        ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// Average planned workout length, or null when the plan has no workouts.
  static int? averageMinutes(Plan plan) {
    if (plan.workouts.isEmpty) return null;
    final total = plan.workouts.fold<int>(
      0,
      (sum, w) => sum + w.estimatedMinutes,
    );
    return (total / plan.workouts.length).round();
  }

  /// Splits the plan's rationale into points. Seed plans separate them with
  /// " · ", AI-written ones (create_plan) are usually a single paragraph.
  static List<String> rationalePoints(String text) {
    return text
        .split(RegExp(r'\s+·\s+|\n+'))
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .map((p) => p[0].toUpperCase() + p.substring(1))
        .toList();
  }

  Widget _buildMeta(String text) {
    return Text(
      text,
      style: AppTypography.mono(fontSize: 12, color: const Color(0xFFC9CAC1)),
    );
  }

  TextStyle get _reasonStyle => AppTypography.body(
    fontSize: 14,
    fontWeight: FontWeight.w400,
    color: const Color(0xFFD6D7CE),
    height: 1.45,
  );

  Widget _buildReasonText(String text) {
    return Text(text, style: _reasonStyle);
  }

  Widget _buildReasonItem(String num, String text) {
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
          Expanded(child: Text(text, style: _reasonStyle)),
        ],
      ),
    );
  }
}
