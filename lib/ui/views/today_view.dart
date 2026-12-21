import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../config/feature_flags.dart';
import '../../config/pricing.dart';
import '../../domain/models/models.dart';
import '../theme/app_theme.dart';
import '../view_models/workout_view_model.dart';
import '../widgets/common_widgets.dart';
import 'connect_ai_view.dart';
import 'logger_view.dart';
import 'exercise_actions_sheet.dart';
import 'paywall_sheet.dart';
import 'progress_sheet.dart';
import 'settings_view.dart';
import 'short_on_time_view.dart';
import 'swap_guardrail_sheet.dart';
import 'trial_ending_flow_sheet.dart';
import 'workout_editor_view.dart';

class TodayView extends StatelessWidget {
  final WorkoutViewModel viewModel;

  /// Coach / paywall / subscription UI; off in the MVP (see feature_flags.dart).
  final bool businessFeatures;

  const TodayView({
    super.key,
    required this.viewModel,
    this.businessFeatures = kBusinessFeatures,
  });

  /// Sync notes such as "Plan updated from server" as a SnackBar.
  void _showPendingMessage(BuildContext context) {
    final message = viewModel.takeMessage();
    if (message == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!context.mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          key: const Key('sync-message-snackbar'),
          content: Text(message),
          duration: const Duration(seconds: 3),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        final workout = viewModel.selectedWorkout;
        final plan = viewModel.currentPlan;
        final activeWorkout = viewModel.activeSessionWorkout;
        final aiChange = viewModel.latestAiChange;
        _showPendingMessage(context);

        if (workout == null || plan == null) {
          return _buildEmptyState(context);
        }
        if (workout.exercises.isEmpty) {
          return _buildEmptyWorkoutState(context, workout);
        }

        return Scaffold(
          backgroundColor: AppColors.background,
          body: SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    key: const Key('today-workout-scroll'),
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Top header: Date & week of 12 + settings gear
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Text(
                                '${DateFormat('EEE d MMM').format(DateTime.now())} · ${viewModel.isPlanBlockComplete ? 'BLOCK COMPLETE' : 'WEEK ${viewModel.currentPlanWeek} OF ${plan.totalWeeks}'}'
                                    .toUpperCase(),
                                style: AppTypography.mono(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 0.8,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Semantics(
                              button: true,
                              label: 'Settings',
                              child: SizedBox(
                                key: const Key('today-settings-button'),
                                width: 48,
                                height: 48,
                                child: Center(
                                  child: Material(
                                    color: Colors.transparent,
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(20),
                                      onTap: () {
                                        Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (context) => SettingsView(
                                              viewModel: viewModel,
                                            ),
                                          ),
                                        );
                                      },
                                      child: Container(
                                        width: 40,
                                        height: 40,
                                        decoration: const BoxDecoration(
                                          color: AppColors.surface2,
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(
                                          Icons.settings_outlined,
                                          size: 20,
                                          color: AppColors.textMuted,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        if (viewModel.isPlanBlockComplete) ...[
                          Container(
                            key: const Key('today-block-complete-banner'),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppColors.surface1,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'BLOCK COMPLETE',
                                        style: AppTypography.mono(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 0.6,
                                          color: AppColors.primaryLime,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        'You finished ${plan.totalWeeks} weeks. Start the next block on the same plan.',
                                        style: AppTypography.body(
                                          fontSize: 13,
                                          color: AppColors.textMuted,
                                          height: 1.4,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),
                                InkWell(
                                  key: const Key('today-start-next-block-btn'),
                                  onTap: viewModel.startNextBlock,
                                  child: Text(
                                    'START ›',
                                    style: AppTypography.mono(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.primaryLime,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],

                        // Workout Title (e.g. WORKOUT B)
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            workout.title.toUpperCase(),
                            maxLines: 1,
                            softWrap: false,
                            style: AppTypography.display(
                              fontSize: 56,
                              height: 0.92,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),

                        // Meta: 5 exercises · ~60 min · Full Body 3×
                        Wrap(
                          spacing: 14,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              '${workout.exercises.length} exercises',
                              style: AppTypography.mono(
                                fontSize: 12,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            Text(
                              '~${workout.estimatedMinutes} min',
                              style: AppTypography.mono(
                                fontSize: 12,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            Text(
                              workout.subtitle,
                              style: AppTypography.mono(
                                fontSize: 12,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),

                        if (viewModel.hasActiveSession) ...[
                          Container(
                            key: const Key('today-resume-banner'),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF1C2310),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: const Color(0xFF3A4A1C),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.play_circle_outline,
                                  size: 18,
                                  color: AppColors.primaryLime,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'IN PROGRESS · ${(activeWorkout ?? workout).title.toUpperCase()} · ${viewModel.formatDuration(viewModel.sessionDurationSeconds)}',
                                    style: AppTypography.mono(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.primaryLime,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                        ],

                        // A/B/C Workout Switcher Pills + Short on time button.
                        // Each keeps its compact visual pill inside a 48x48dp
                        // minimum hit target (same pattern as the settings gear).
                        // The pills form one cohesive Wrap unit so SHORT ON TIME
                        // wraps onto its own row instead of splitting the pills.
                        SizedBox(
                          width: double.infinity,
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: List.generate(plan.workouts.length, (
                                  index,
                                ) {
                                  final w = plan.workouts[index];
                                  final isSelected =
                                      index == viewModel.selectedWorkoutIndex;
                                  return ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      minWidth: 48,
                                      minHeight: 48,
                                    ),
                                    child: Material(
                                      color: Colors.transparent,
                                      child: InkWell(
                                        onTap: () =>
                                            viewModel.selectWorkout(index),
                                        borderRadius: BorderRadius.circular(12),
                                        child: Center(
                                          widthFactor: 1,
                                          heightFactor: 1,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 14,
                                              vertical: 8,
                                            ),
                                            decoration: BoxDecoration(
                                              color: isSelected
                                                  ? AppColors.textPrimary
                                                  : AppColors.surface2,
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                            child: Text(
                                              isSelected
                                                  ? '${w.key} · next'
                                                  : w.key,
                                              maxLines: 1,
                                              softWrap: false,
                                              style: AppTypography.mono(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                                color: isSelected
                                                    ? AppColors.textDark
                                                    : AppColors.textMuted,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                }),
                              ),
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minWidth: 48,
                                  minHeight: 48,
                                ),
                                child: Material(
                                  color: Colors.transparent,
                                  child: InkWell(
                                    key: const Key('today-short-on-time-btn'),
                                    onTap: () {
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (context) => ShortOnTimeView(
                                            viewModel: viewModel,
                                          ),
                                        ),
                                      );
                                    },
                                    borderRadius: BorderRadius.circular(12),
                                    child: Center(
                                      widthFactor: 1,
                                      heightFactor: 1,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 8,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppColors.coachingCardBg,
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                          border: Border.all(
                                            color: AppColors.coachingCardBorder,
                                          ),
                                        ),
                                        child: Text(
                                          'SHORT ON TIME',
                                          style: AppTypography.mono(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.coachingAmber,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        // Turn 7g: Pro trial ending card (2 days left, dismissible)
                        if (businessFeatures &&
                            viewModel.subscriptionTier ==
                                SubscriptionTier.trial &&
                            viewModel.subscriptionInfo.trialDaysRemaining <=
                                2 &&
                            !viewModel.dismissedTrialEndingTodayCard) ...[
                          const SizedBox(height: 12),
                          Container(
                            key: const Key('today-trial-ending-card'),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppColors.surface1,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: AppColors.primaryLime.withValues(
                                  alpha: 0.5,
                                ),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          width: 8,
                                          height: 8,
                                          decoration: const BoxDecoration(
                                            color: AppColors.primaryLime,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          'PRO TRIAL · ${viewModel.subscriptionInfo.trialDaysRemaining} DAYS LEFT',
                                          style: AppTypography.mono(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.primaryLime,
                                            letterSpacing: 0.6,
                                          ),
                                        ),
                                      ],
                                    ),
                                    InkWell(
                                      key: const Key(
                                        'dismiss-trial-ending-btn',
                                      ),
                                      onTap: () => viewModel
                                          .dismissTrialEndingTodayCard(),
                                      child: const Icon(
                                        Icons.close,
                                        size: 16,
                                        color: AppColors.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Your trial ends in ${viewModel.subscriptionInfo.trialDaysRemaining} days. Keep Pro to keep AI plan edits and unlimited plans. Logging stays free.',
                                  style: AppTypography.body(
                                    fontSize: 13,
                                    color: const Color(0xFFE4E5DC),
                                    height: 1.4,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    ElevatedButton(
                                      key: const Key('today-keep-pro-btn'),
                                      onPressed: () {
                                        PaywallSheet.show(
                                          context,
                                          viewModel: viewModel,
                                        );
                                      },
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: AppColors.primaryLime,
                                        foregroundColor: AppColors.textDark,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 8,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                        ),
                                      ),
                                      child: Text(
                                        'Keep Pro (${Pricing.perPeriodLabel(viewModel.subscriptionInfo.billingCycle)})',
                                        style: AppTypography.mono(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.textDark,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    TextButton(
                                      key: const Key('today-manage-sub-btn'),
                                      onPressed: () {
                                        TrialEndingFlowSheet.show(
                                          context,
                                          viewModel: viewModel,
                                        );
                                      },
                                      child: Text(
                                        'Manage ›',
                                        style: AppTypography.mono(
                                          fontSize: 12,
                                          color: AppColors.textMuted,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],

                        // Turn 8g: Coach changes banner on client's Today view (neutral grey card)
                        if (businessFeatures &&
                            viewModel.clientCoachRelationship.hasCoach &&
                            viewModel
                                .clientCoachRelationship
                                .recentCoachActions
                                .isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Container(
                            key: const Key('today-coach-change-banner'),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppColors.coachCardBg,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: AppColors.coachCardBorder,
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                CircleAvatar(
                                  radius: 12,
                                  backgroundColor: AppColors.surface3,
                                  child: Text(
                                    viewModel
                                        .clientCoachRelationship
                                        .coachInitials,
                                    style: const TextStyle(
                                      color: AppColors.textPrimary,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'COACH · ${viewModel.clientCoachRelationship.coachName.toUpperCase()}',
                                        style: AppTypography.mono(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.neutralGrey,
                                          letterSpacing: 0.6,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        viewModel
                                            .clientCoachRelationship
                                            .recentCoachActions
                                            .first,
                                        style: AppTypography.body(
                                          fontSize: 13,
                                          color: const Color(0xFFE4E5DC),
                                          height: 1.4,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],

                        // Turn 7i: Inactive dashed AI card on Today when on Free tier
                        if (businessFeatures &&
                            viewModel.subscriptionTier ==
                                SubscriptionTier.free &&
                            viewModel.heldAiEdit != null) ...[
                          const SizedBox(height: 12),
                          Container(
                            key: const Key('today-held-ai-card'),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppColors.surface1.withValues(alpha: 0.6),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: AppColors.textSubtle.withValues(
                                  alpha: 0.4,
                                ),
                                style: BorderStyle.solid,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.lock_outline,
                                          size: 14,
                                          color: AppColors.textMuted,
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          '${viewModel.heldAiEdit!.aiName.toUpperCase()} · NOT APPLIED',
                                          style: AppTypography.mono(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.textMuted,
                                            letterSpacing: 0.6,
                                          ),
                                        ),
                                      ],
                                    ),
                                    InkWell(
                                      key: const Key('dismiss-held-ai-btn'),
                                      onTap: () =>
                                          viewModel.dismissHeldAiEdit(),
                                      child: const Icon(
                                        Icons.close,
                                        size: 16,
                                        color: AppColors.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  viewModel.heldAiEdit!.summary,
                                  style: AppTypography.body(
                                    fontSize: 13,
                                    color: AppColors.textMuted,
                                    height: 1.4,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    ElevatedButton(
                                      key: const Key('apply-held-ai-pro-btn'),
                                      onPressed: () async {
                                        if (viewModel.canEditPlans) {
                                          await viewModel.applyHeldEdit(
                                            viewModel.heldAiEdit!,
                                          );
                                        } else {
                                          PaywallSheet.show(
                                            context,
                                            viewModel: viewModel,
                                          );
                                        }
                                      },
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: AppColors.surface2,
                                        foregroundColor: AppColors.primaryLime,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 6,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                        ),
                                      ),
                                      child: Text(
                                        'Apply with Pro ›',
                                        style: AppTypography.mono(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.primaryLime,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Text(
                                      'Edit by hand',
                                      style: AppTypography.mono(
                                        fontSize: 11,
                                        color: AppColors.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],

                        // Turn 10f: Coming back after 14+ days break banner (Amber tip, dismissible)
                        if (viewModel.isBackAfterBreak) ...[
                          const SizedBox(height: 12),
                          Container(
                            key: const Key('today-break-coaching-banner'),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppColors.coachingCardBg,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: AppColors.coachingCardBorder,
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  '👋 ',
                                  style: TextStyle(fontSize: 16),
                                ),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'WELCOME BACK · 14+ DAYS BREAK',
                                        style: AppTypography.mono(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.coachingAmber,
                                          letterSpacing: 0.6,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        'Tendons lag behind muscle — recommend starting at ~80% load today.',
                                        style: AppTypography.body(
                                          fontSize: 13,
                                          color: const Color(0xFFE9DFC6),
                                          height: 1.4,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                InkWell(
                                  key: const Key('dismiss-break-banner-btn'),
                                  onTap: () =>
                                      viewModel.dismissTip('back_after_break'),
                                  child: const Padding(
                                    padding: EdgeInsets.all(2.0),
                                    child: Icon(
                                      Icons.close,
                                      size: 16,
                                      color: AppColors.coachingAmber,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],

                        // Turn 10d: Skipped deload warning banner (if lifter trains past week 6 without deload)
                        if (viewModel.hasSkippedDeload) ...[
                          const SizedBox(height: 12),
                          Container(
                            key: const Key('today-skipped-deload-banner'),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppColors.coachingCardBg,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: AppColors.coachingCardBorder,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      'DELOAD RECOMMENDED',
                                      style: AppTypography.mono(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.coachingAmber,
                                        letterSpacing: 0.6,
                                      ),
                                    ),
                                    InkWell(
                                      key: const Key(
                                        'dismiss-skipped-deload-btn',
                                      ),
                                      onTap: () => viewModel.dismissTip(
                                        'skipped_deload',
                                      ),
                                      child: const Icon(
                                        Icons.close,
                                        size: 16,
                                        color: AppColors.coachingAmber,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Consider a short deload or move deload to week 7.',
                                  style: AppTypography.body(
                                    fontSize: 13,
                                    color: const Color(0xFFE9DFC6),
                                    height: 1.4,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    InkWell(
                                      key: const Key('move-deload-week7-btn'),
                                      onTap: () => viewModel.dismissDeloadTip(),
                                      child: Text(
                                        'Dismiss',
                                        style:
                                            AppTypography.mono(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: AppColors.coachingAmber,
                                            ).copyWith(
                                              decoration:
                                                  TextDecoration.underline,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],

                        // AI Change Card (Turn 5a: "<AI> changed this · 2 min ago" w/ Undo)
                        if (aiChange != null) ...[
                          const SizedBox(height: 18),
                          Container(
                            key: const Key('ai-change-card'),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppColors.aiCardBg,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: AppColors.aiCardBorder),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${aiChange.clientName.toUpperCase()} CHANGED THIS · ${viewModel.relativeTimeLabel(aiChange.createdAt)}',
                                        style: AppTypography.mono(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.primaryLime,
                                          letterSpacing: 0.6,
                                        ),
                                      ),
                                    ),
                                    // No earlier plan to restore for a first plan
                                    if (aiChange.before != null) ...[
                                      InkWell(
                                        key: const Key('ai-change-undo'),
                                        onTap: () =>
                                            viewModel.undoChange(aiChange.id),
                                        child: Text(
                                          'Undo',
                                          style:
                                              AppTypography.mono(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                                color: AppColors.primaryLime,
                                              ).copyWith(
                                                decoration:
                                                    TextDecoration.underline,
                                              ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                    ],
                                    InkWell(
                                      key: const Key('ai-change-dismiss'),
                                      onTap: () =>
                                          viewModel.dismissChange(aiChange.id),
                                      child: const Text(
                                        '✕',
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: AppColors.primaryLime,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  aiChange.summary,
                                  style: AppTypography.body(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                    color: const Color(0xFFE4E5DC),
                                    height: 1.4,
                                  ),
                                ),
                                if (viewModel.pendingRemoteChange?.id ==
                                    aiChange.id) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    'Applies after this workout.',
                                    key: const Key('ai-change-pending-note'),
                                    style: AppTypography.mono(
                                      fontSize: 11,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],

                        // Turn 10c: Rapid plan change alert / churn warning under AI card
                        if (viewModel.hasRapidPlanChanges) ...[
                          const SizedBox(height: 10),
                          Container(
                            key: const Key('today-rapid-changes-tip'),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.coachingCardBg,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: AppColors.coachingCardBorder,
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  '⚠️ ',
                                  style: TextStyle(fontSize: 14),
                                ),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'RAPID PLAN CHANGE ALERT',
                                        style: AppTypography.mono(
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.coachingAmber,
                                          letterSpacing: 0.5,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        'Aim to keep core exercises for 6-12 weeks to measure strength progress.',
                                        style: AppTypography.body(
                                          fontSize: 12.5,
                                          color: const Color(0xFFE9DFC6),
                                          height: 1.35,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                InkWell(
                                  key: const Key('dismiss-rapid-changes-btn'),
                                  onTap: () => viewModel.dismissTip(
                                    'rapid_plan_changes',
                                  ),
                                  child: const Icon(
                                    Icons.close,
                                    size: 16,
                                    color: AppColors.coachingAmber,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],

                        const SizedBox(height: 18),

                        // Exercise List with role badges
                        ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: workout.exercises.length,
                          separatorBuilder: (context, index) => const Divider(
                            color: AppColors.borderLight,
                            height: 1,
                          ),
                          itemBuilder: (context, index) {
                            final ex = workout.exercises[index];
                            return InkWell(
                              key: Key('today-exercise-$index'),
                              onTap: () => _openExerciseActions(
                                context,
                                exercise: ex,
                                workoutTitle: workout.title,
                                exerciseIndex: index + 1,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14.0,
                                ),
                                child: Row(
                                  children: [
                                    ExerciseRoleBadge(role: ex.role),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Wrap(
                                        alignment: WrapAlignment.spaceBetween,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        spacing: 10,
                                        runSpacing: 2,
                                        children: [
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Flexible(
                                                child: Text(
                                                  ex.name,
                                                  style: AppTypography.body(
                                                    fontSize: 16,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ),
                                              if (ex.changedByAi) ...[
                                                const SizedBox(width: 4),
                                                Container(
                                                  width: 6,
                                                  height: 6,
                                                  decoration:
                                                      const BoxDecoration(
                                                        color: AppColors
                                                            .primaryLime,
                                                        shape: BoxShape.circle,
                                                      ),
                                                ),
                                              ],
                                            ],
                                          ),
                                          if (ex.canProgress)
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 6,
                                                    vertical: 2,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: AppColors.primaryLime,
                                                borderRadius:
                                                    BorderRadius.circular(4),
                                              ),
                                              child: Text(
                                                'TIME TO PROGRESS',
                                                style: AppTypography.mono(
                                                  fontSize: 9.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: AppColors.textDark,
                                                ),
                                              ),
                                            ),
                                          Text(
                                            ex.meta,
                                            style: AppTypography.mono(
                                              fontSize: 12,
                                              color: AppColors.textMuted,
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
                        ),
                      ],
                    ),
                  ),
                ),

                // Docked bottom CTA bar: START WORKOUT B
                Container(
                  key: const Key('today-bottom-cta-bar'),
                  decoration: const BoxDecoration(
                    color: AppColors.background,
                    border: Border(
                      top: BorderSide(color: AppColors.borderLight),
                    ),
                  ),
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                  child: PillButton(
                    label:
                        '${viewModel.hasActiveSession ? 'RESUME' : 'START'} ${viewModel.hasActiveSession ? (activeWorkout ?? workout).title : workout.title}',
                    onTap: () {
                      viewModel.startWorkout();
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) =>
                              LoggerView(viewModel: viewModel),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _openExerciseActions(
    BuildContext context, {
    required Exercise exercise,
    required String workoutTitle,
    required int exerciseIndex,
  }) async {
    if (viewModel.hasActiveSession) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Finish or discard your workout before changing plans.',
          ),
        ),
      );
      return;
    }
    final action = await ExerciseActionsSheet.show(context, exercise: exercise);
    if (action == null || !context.mounted) return;
    switch (action) {
      case ExerciseAction.progress:
        await showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          builder: (context) =>
              ProgressSheet(viewModel: viewModel, exercise: exercise),
        );
      case ExerciseAction.swap:
        await showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          builder: (context) => SwapGuardrailSheet(
            viewModel: viewModel,
            exercise: exercise,
            workoutTitle: workoutTitle,
            exerciseIndex: exerciseIndex,
          ),
        );
    }
  }

  Widget _buildEmptyWorkoutState(BuildContext context, Workout workout) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 120, 24, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'THIS WORKOUT IS EMPTY',
                    style: AppTypography.mono(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.6,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'ADD THE FIRST\nEXERCISE',
                    style: AppTypography.display(fontSize: 52, height: 0.92),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    '${workout.title} has no exercises yet. Add one by hand, or start the suggested plan.',
                    style: AppTypography.body(
                      fontSize: 15,
                      color: const Color(0xFFA8A99F),
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              left: 20,
              right: 20,
              bottom: 30,
              child: Column(
                children: [
                  PillButton(
                    key: const Key('empty-workout-add-exercise'),
                    label: 'ADD EXERCISE',
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => WorkoutEditorView(
                            viewModel: viewModel,
                            workoutId: workout.id,
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  PillButton(
                    key: const Key('empty-workout-use-suggested'),
                    label: 'USE SUGGESTED PLAN',
                    backgroundColor: Colors.transparent,
                    textColor: AppColors.textPrimary,
                    border: Border.all(
                      color: AppColors.borderMedium,
                      width: 1.5,
                    ),
                    onTap: viewModel.startSuggestedPlan,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Align(
                alignment: Alignment.topRight,
                child: GestureDetector(
                  key: const Key('empty-settings-button'),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) =>
                            SettingsView(viewModel: viewModel),
                      ),
                    );
                  },
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: AppColors.surface2,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.settings_outlined,
                      size: 20,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 120, 24, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'NO PLAN YET',
                    style: AppTypography.mono(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.6,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'LET YOUR AI\nWRITE THE PLAN',
                    style: AppTypography.display(fontSize: 52, height: 0.92),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Connect Claude, ChatGPT or Gemini once. Paste a podcast or article into the chat, ask for a plan, and it shows up here.',
                    style: AppTypography.body(
                      fontSize: 15,
                      fontWeight: FontWeight.w400,
                      color: const Color(0xFFA8A99F),
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              left: 20,
              right: 20,
              bottom: 30,
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surface1,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'OR START FROM',
                          style: AppTypography.mono(
                            fontSize: 10.5,
                            letterSpacing: 0.6,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Full Body 3× · Galpin protocol',
                          style: AppTypography.body(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        InkWell(
                          key: const Key('empty-use-suggested-plan'),
                          onTap: viewModel.startSuggestedPlan,
                          child: Text(
                            'Use suggested plan →',
                            style: AppTypography.mono(
                              fontSize: 12,
                              color: AppColors.primaryLime,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  PillButton(
                    key: const Key('empty-connect-ai-button'),
                    label: 'CONNECT YOUR AI',
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) =>
                              ConnectAiView(viewModel: viewModel),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  PillButton(
                    label: 'ADD WORKOUT MANUALLY',
                    backgroundColor: Colors.transparent,
                    textColor: AppColors.textPrimary,
                    height: 58,
                    border: Border.all(
                      color: AppColors.borderMedium,
                      width: 1.5,
                    ),
                    onTap: () {
                      viewModel.createNewWorkoutInCurrentPlan();
                      final plan = viewModel.currentPlan;
                      if (plan == null || plan.workouts.isEmpty) return;
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => WorkoutEditorView(
                            viewModel: viewModel,
                            workoutId: plan.workouts.last.id,
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
