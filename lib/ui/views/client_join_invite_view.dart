import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../view_models/workout_view_model.dart';

class ClientJoinInviteView extends StatelessWidget {
  final WorkoutViewModel viewModel;
  final String coachName;

  const ClientJoinInviteView({
    super.key,
    required this.viewModel,
    this.coachName = 'Alex Kim',
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 30),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InkWell(
                key: const Key('client-join-close-btn'),
                onTap: () => Navigator.pop(context),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    '✕',
                    style: AppTypography.mono(
                      fontSize: 16,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Avatar
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: AppColors.surface3,
                  borderRadius: BorderRadius.circular(32),
                ),
                alignment: Alignment.center,
                child: Text(
                  'AK',
                  style: AppTypography.mono(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Headline
              RichText(
                text: TextSpan(
                  style: AppTypography.display(fontSize: 48, height: 0.95),
                  children: [
                    TextSpan(text: '$coachName\n'.toUpperCase()),
                    TextSpan(
                      text: 'WANTS TO COACH YOU',
                      style: TextStyle(color: AppColors.textMuted),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Permissions and features card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.surface1,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    _buildFeatureItem(
                      '+ ',
                      'Pro, free while $coachName coaches you',
                      isBold: true,
                      iconColor: AppColors.primaryLime,
                    ),
                    _buildFeatureItem(
                      '+ ',
                      'Starts you on Full Body 3×',
                      isBold: true,
                      iconColor: AppColors.primaryLime,
                    ),
                    _buildFeatureItem(
                      '◉ ',
                      '$coachName sees your plans and logs, and can edit plans',
                    ),
                    _buildFeatureItem(
                      '◉ ',
                      'You can still change things; $coachName sees and may revert',
                      isLast: true,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),

              // Current plan card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.surface1,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'YOUR CURRENT PLAN',
                      style: AppTypography.mono(
                        fontSize: 10.5,
                        color: AppColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Push/Pull/Legs moves to Plans and stays yours. Logs are kept.',
                      style: AppTypography.body(
                        fontSize: 14,
                        color: const Color(0xFFC9CAC1),
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              Text(
                'Leave anytime in Settings → Your coach. You keep everything, plus 7 days of Pro.',
                style: AppTypography.mono(
                  fontSize: 11.5,
                  color: AppColors.textMuted,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 24),

              // Join button
              ElevatedButton(
                key: const Key('client-join-accept-btn'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryLime,
                  foregroundColor: AppColors.textDark,
                  minimumSize: const Size.fromHeight(60),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(30),
                  ),
                  elevation: 0,
                ),
                onPressed: () {
                  viewModel.joinCoach(coachName: coachName);
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      backgroundColor: AppColors.surface2,
                      content: Text(
                        'Joined $coachName coaching!',
                        style: AppTypography.mono(
                          fontSize: 12,
                          color: AppColors.primaryLime,
                        ),
                      ),
                    ),
                  );
                },
                child: Text(
                  'JOIN ${coachName.split(" ").first.toUpperCase()}',
                  style: AppTypography.display(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textDark,
                  ),
                ),
              ),
              const SizedBox(height: 12),

              Center(
                child: InkWell(
                  key: const Key('client-join-not-now-btn'),
                  onTap: () => Navigator.pop(context),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      'Not now',
                      style: AppTypography.body(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFFC9CAC1),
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
  }

  Widget _buildFeatureItem(
    String bullet,
    String text, {
    bool isBold = false,
    Color? iconColor,
    bool isLast = false,
  }) {
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            bullet,
            style: TextStyle(
              color: iconColor ?? AppColors.textMuted,
              fontWeight: FontWeight.bold,
              fontSize: 14,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: AppTypography.body(
                fontSize: 13.5,
                fontWeight: isBold ? FontWeight.w700 : FontWeight.w500,
                color: isBold ? AppColors.textPrimary : const Color(0xFFC9CAC1),
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
