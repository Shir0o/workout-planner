import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../view_models/workout_view_model.dart';
import 'paywall_sheet.dart';

class TrialEndingFlowSheet extends StatelessWidget {
  final WorkoutViewModel viewModel;

  const TrialEndingFlowSheet({super.key, required this.viewModel});

  static Future<void> show(
    BuildContext context, {
    required WorkoutViewModel viewModel,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => TrialEndingFlowSheet(viewModel: viewModel),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface1,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.only(
        top: 10,
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 30,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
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
            const SizedBox(height: 12),

            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                InkWell(
                  key: const Key('trial-expired-close-btn'),
                  onTap: () => Navigator.pop(context),
                  child: Padding(
                    padding: const EdgeInsets.all(4.0),
                    child: Text(
                      '✕ Close',
                      style: AppTypography.mono(
                        fontSize: 12,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            Text(
              'YOUR TRIAL\nHAS ENDED',
              style: AppTypography.display(fontSize: 44, height: 0.95),
            ),
            const SizedBox(height: 8),

            Text(
              'Nothing is deleted. Here\'s what changes on Free.',
              style: AppTypography.body(
                fontSize: 14,
                color: AppColors.textMuted,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 18),

            // Before vs Now Table (7h)
            Container(
              decoration: BoxDecoration(
                color: AppColors.surface2,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  _buildRow(
                    title: '',
                    before: 'Before',
                    now: 'Now',
                    isHeader: true,
                  ),
                  _buildRow(title: 'Logs & history', before: '✓', now: '✓'),
                  _buildRow(
                    title: viewModel.currentPlan?.name ?? 'Full Body 3×',
                    before: '✓',
                    now: '✓',
                  ),
                  _buildRow(
                    title: 'Other plans (${viewModel.otherPlans.length})',
                    before: '✓',
                    now: 'read-only',
                  ),
                  _buildRow(
                    title: 'Claude, Gemini',
                    before: '✓',
                    now: 'read-only',
                    isLast: true,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Active plan selector indicator
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.surface2,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Active plan on Free',
                    style: AppTypography.body(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    '${viewModel.currentPlan?.name ?? "Full Body 3×"} ›',
                    style: AppTypography.mono(
                      fontSize: 13,
                      color: const Color(0xFFC9CAC1),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Action 1: Get Pro
            ElevatedButton(
              key: const Key('trial-expired-get-pro-btn'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryLime,
                foregroundColor: AppColors.textDark,
                minimumSize: const Size.fromHeight(58),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(29),
                ),
                elevation: 0,
              ),
              onPressed: () {
                Navigator.pop(context);
                PaywallSheet.show(context, viewModel: viewModel);
              },
              child: Text(
                'GET PRO · \$29.99/YR',
                style: AppTypography.display(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textDark,
                ),
              ),
            ),
            const SizedBox(height: 10),

            // Action 2: Continue on Free
            ElevatedButton(
              key: const Key('trial-expired-continue-free-btn'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.surface2,
                foregroundColor: const Color(0xFFC9CAC1),
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(26),
                ),
                elevation: 0,
              ),
              onPressed: () {
                viewModel.cancelSubscriptionToFree();
                Navigator.pop(context);
              },
              child: Text(
                'Continue on Free',
                style: AppTypography.body(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFFC9CAC1),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRow({
    required String title,
    required String before,
    required String now,
    bool isHeader = false,
    bool isLast = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        border: isLast
            ? null
            : const Border(bottom: BorderSide(color: AppColors.borderLight)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: isHeader
                  ? AppTypography.mono(
                      fontSize: 10.5,
                      color: AppColors.textMuted,
                    )
                  : AppTypography.body(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
            ),
          ),
          SizedBox(
            width: 64,
            child: Text(
              before,
              textAlign: TextAlign.center,
              style: AppTypography.mono(
                fontSize: 11,
                color: before == '✓'
                    ? AppColors.primaryLime
                    : AppColors.textMuted,
              ),
            ),
          ),
          SizedBox(
            width: 64,
            child: Text(
              now,
              textAlign: TextAlign.center,
              style: AppTypography.mono(
                fontSize: 11,
                color: now == '✓' ? AppColors.primaryLime : AppColors.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
