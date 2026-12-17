import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../view_models/workout_view_model.dart';

class DeleteSuccessView extends StatelessWidget {
  final WorkoutViewModel viewModel;

  const DeleteSuccessView({super.key, required this.viewModel});

  @override
  Widget build(BuildContext context) {
    final planCount =
        (viewModel.currentPlan != null ? 1 : 0) + viewModel.otherPlans.length;
    final sessionCount = viewModel.sessionLogs.length;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 36),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 100),

              // Title
              Text(
                'ACCOUNT DELETED',
                style: AppTypography.display(fontSize: 48, height: 0.95),
              ),
              const SizedBox(height: 14),

              // Explanation
              Text(
                'Your $planCount plans and $sessionCount sessions are still on this phone. Training works exactly as before, just without an AI.',
                style: AppTypography.body(
                  fontSize: 14,
                  fontWeight: FontWeight.w400,
                  color: const Color(0xFFC9CAC1),
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 22),

              // Bullet points
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (viewModel.serverDeleteQueued) ...[
                    Text(
                      'You were offline. The server copy is queued for deletion and will be removed the next time this device connects.',
                      key: const Key('delete-success-queued-note'),
                      style: AppTypography.mono(
                        fontSize: 12,
                        color: AppColors.coachingAmber,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  Text(
                    'Want an AI again? Connect AI makes a new account.',
                    style: AppTypography.mono(
                      fontSize: 12,
                      color: AppColors.textMuted,
                      height: 1.45,
                    ),
                  ),
                ],
              ),

              const Spacer(),

              // Back to Today button
              InkWell(
                key: const Key('delete-success-back-today-btn'),
                onTap: () {
                  Navigator.of(context).popUntil((route) => route.isFirst);
                },
                borderRadius: BorderRadius.circular(31),
                child: Container(
                  height: 62,
                  decoration: BoxDecoration(
                    color: AppColors.primaryLime,
                    borderRadius: BorderRadius.circular(31),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    'BACK TO TODAY',
                    style: AppTypography.display(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textDark,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
