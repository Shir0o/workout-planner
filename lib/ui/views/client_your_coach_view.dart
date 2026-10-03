import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../view_models/workout_view_model.dart';

class ClientYourCoachView extends StatelessWidget {
  final WorkoutViewModel viewModel;

  const ClientYourCoachView({super.key, required this.viewModel});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        final rel = viewModel.clientCoachRelationship;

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
                    key: const Key('your-coach-back-btn'),
                    onTap: () => Navigator.pop(context),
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

                  // Title: YOUR COACH
                  Text(
                    'YOUR COACH',
                    style: AppTypography.display(fontSize: 48, height: 0.95),
                  ),
                  const SizedBox(height: 18),

                  // Coach Identity Card
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.surface1,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: AppColors.surface3,
                            borderRadius: BorderRadius.circular(24),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            rel.coachInitials,
                            style: AppTypography.mono(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                rel.coachName,
                                style: AppTypography.body(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Coaching you since ${rel.coachingSinceDate}',
                                style: AppTypography.mono(
                                  fontSize: 11,
                                  color: AppColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Pro via Coach Pill / Banner
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primaryLime,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'PRO · VIA ${rel.coachName.split(" ").first.toUpperCase()}',
                          style: AppTypography.display(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textDark,
                          ),
                        ),
                        Text(
                          '\$0',
                          style: AppTypography.mono(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textDark,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),

                  // Permissions Card
                  Text(
                    '${rel.coachName.split(" ").first.toUpperCase()} CAN',
                    style: AppTypography.mono(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textMuted,
                      letterSpacing: 0.6,
                    ),
                  ),
                  const SizedBox(height: 8),

                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.surface1,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildPermRow(
                          '✓',
                          'See plans, logs, progress',
                          isPermitted: true,
                        ),
                        _buildPermRow(
                          '✓',
                          'Edit and assign plans',
                          isPermitted: true,
                        ),
                        _buildPermRow(
                          '✓',
                          'Use their AI on your plan',
                          isPermitted: true,
                        ),
                        _buildPermRow(
                          '—',
                          'See your private notes or your own AI chats',
                          isPermitted: false,
                          isLast: true,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),

                  // Recent from coach
                  Text(
                    'RECENT FROM ${rel.coachName.split(" ").first.toUpperCase()}',
                    style: AppTypography.mono(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textMuted,
                      letterSpacing: 0.6,
                    ),
                  ),
                  const SizedBox(height: 8),

                  Container(
                    decoration: BoxDecoration(
                      color: AppColors.surface1,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 13,
                          ),
                          decoration: const BoxDecoration(
                            border: Border(
                              bottom: BorderSide(color: AppColors.borderLight),
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Kept your bench +2.5 kg',
                                style: AppTypography.body(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                'today',
                                style: AppTypography.mono(
                                  fontSize: 11,
                                  color: AppColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 13,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Reverted lunge → split squat',
                                style: AppTypography.body(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                'today',
                                style: AppTypography.mono(
                                  fontSize: 11,
                                  color: AppColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Leave coach button
                  Center(
                    child: InkWell(
                      key: const Key('leave-coach-btn'),
                      onTap: () {
                        _showLeaveCoachDialog(context, rel.coachName);
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          'Leave coach',
                          style: AppTypography.body(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildPermRow(
    String bullet,
    String text, {
    required bool isPermitted,
    bool isLast = false,
  }) {
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 8),
      child: Row(
        children: [
          Text(
            '$bullet ',
            style: TextStyle(
              color: isPermitted ? AppColors.primaryLime : AppColors.textSubtle,
              fontWeight: FontWeight.bold,
            ),
          ),
          Expanded(
            child: Text(
              text,
              style: AppTypography.body(
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
                color: const Color(0xFFC9CAC1),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showLeaveCoachDialog(BuildContext context, String coachName) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface1,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          'LEAVE COACH?',
          style: AppTypography.display(fontSize: 22, height: 1.0),
        ),
        content: Text(
          'You will keep all your plans and logs, plus 7 days of Pro. $coachName will lose access.',
          style: AppTypography.body(
            fontSize: 14,
            color: const Color(0xFFC9CAC1),
            height: 1.45,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              'Cancel',
              style: AppTypography.mono(
                fontSize: 13,
                color: AppColors.textMuted,
              ),
            ),
          ),
          TextButton(
            key: const Key('confirm-leave-coach-btn'),
            onPressed: () {
              viewModel.leaveCoach();
              Navigator.pop(ctx);
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  backgroundColor: AppColors.surface2,
                  content: Text(
                    'Left $coachName. Kept all data + 7 days Pro.',
                    style: AppTypography.mono(
                      fontSize: 12,
                      color: AppColors.primaryLime,
                    ),
                  ),
                ),
              );
            },
            child: Text(
              'Leave coach',
              style: AppTypography.mono(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
