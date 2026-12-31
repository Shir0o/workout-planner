import 'package:flutter/material.dart';

import '../../domain/models/models.dart';
import '../theme/app_theme.dart';
import '../view_models/workout_view_model.dart';
import '../widgets/privacy_notice.dart';
import 'connect_ai_view.dart';

class OnboardingView extends StatelessWidget {
  final WorkoutViewModel viewModel;

  const OnboardingView({super.key, required this.viewModel});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        final currentUnit = viewModel.preferredUnit;

        return Scaffold(
          backgroundColor: AppColors.background,
          body: SafeArea(
            child: Stack(
              children: [
                Positioned.fill(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(24, 40, 24, 220),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Top label
                        Text(
                          'WORKOUT PLANNER',
                          style: AppTypography.mono(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.8,
                            color: AppColors.primaryLime,
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Large Headline
                        Text(
                          'LOG LIFTS.\nLET YOUR AI\nPLAN THEM.',
                          style: AppTypography.display(
                            fontSize: 56,
                            height: 0.92,
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Subtitle
                        Text(
                          'No account needed to log. Everything stays on this phone until you connect an AI, start a trial, buy Pro, or create a recovery code.',
                          style: AppTypography.body(
                            fontSize: 15,
                            fontWeight: FontWeight.w400,
                            color: const Color(0xFFA8A99F),
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: 26),

                        // Unit Toggle Card
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surface1,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Units',
                                style: AppTypography.body(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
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
                                    GestureDetector(
                                      key: const Key('onboarding-unit-kg'),
                                      onTap: () => viewModel.setWeightUnit(
                                        WeightUnit.kg,
                                      ),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                          vertical: 8,
                                        ),
                                        decoration: BoxDecoration(
                                          color: currentUnit == WeightUnit.kg
                                              ? AppColors.textPrimary
                                              : Colors.transparent,
                                          borderRadius: BorderRadius.circular(
                                            9,
                                          ),
                                        ),
                                        child: Text(
                                          'kg',
                                          style: AppTypography.mono(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            color: currentUnit == WeightUnit.kg
                                                ? AppColors.background
                                                : AppColors.textMuted,
                                          ),
                                        ),
                                      ),
                                    ),
                                    GestureDetector(
                                      key: const Key('onboarding-unit-lb'),
                                      onTap: () => viewModel.setWeightUnit(
                                        WeightUnit.lb,
                                      ),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                          vertical: 8,
                                        ),
                                        decoration: BoxDecoration(
                                          color: currentUnit == WeightUnit.lb
                                              ? AppColors.textPrimary
                                              : Colors.transparent,
                                          borderRadius: BorderRadius.circular(
                                            9,
                                          ),
                                        ),
                                        child: Text(
                                          'lb',
                                          style: AppTypography.mono(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            color: currentUnit == WeightUnit.lb
                                                ? AppColors.background
                                                : AppColors.textMuted,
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
                        const SizedBox(height: 18),
                        const NoticeAtCollection(
                          key: Key('onboarding-notice-at-collection'),
                          linkKey: Key('onboarding-privacy-policy-link'),
                          compact: true,
                        ),
                      ],
                    ),
                  ),
                ),

                // Fixed bottom CTA actions
                Positioned(
                  left: 20,
                  right: 20,
                  bottom: 30,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Start suggested plan (primary pill button, 72px)
                      InkWell(
                        key: const Key('onboarding-start-suggested-btn'),
                        onTap: () {
                          if (viewModel.startSuggestedPlan() &&
                              Navigator.canPop(context)) {
                            Navigator.pop(context);
                          }
                        },
                        borderRadius: BorderRadius.circular(36),
                        child: Container(
                          height: 72,
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: AppColors.primaryLime,
                            borderRadius: BorderRadius.circular(36),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                'START SUGGESTED PLAN',
                                style: AppTypography.display(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.textDark,
                                  letterSpacing: 0.5,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Full Body 3× · Galpin protocol',
                                style: AppTypography.mono(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                  color: AppColors.textDark,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),

                      // Connect your AI (secondary outline pill button, 58px)
                      InkWell(
                        key: const Key('onboarding-connect-ai-btn'),
                        onTap: () {
                          // Complete onboarding so returning users are set up
                          viewModel.completeOnboarding();
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) =>
                                  ConnectAiView(viewModel: viewModel),
                            ),
                          );
                        },
                        borderRadius: BorderRadius.circular(29),
                        child: Container(
                          height: 58,
                          width: double.infinity,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(29),
                            border: Border.all(
                              color: AppColors.borderMedium,
                              width: 1.5,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            'CONNECT YOUR AI',
                            style: AppTypography.display(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),

                      // Start blank (subtle text button, 40px)
                      InkWell(
                        key: const Key('onboarding-start-blank-btn'),
                        onTap: () {
                          if (viewModel.startBlankPlan() &&
                              Navigator.canPop(context)) {
                            Navigator.pop(context);
                          }
                        },
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          height: 40,
                          alignment: Alignment.center,
                          child: Text(
                            'Start blank',
                            style: AppTypography.mono(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: AppColors.textMuted,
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
