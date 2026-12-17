import 'package:flutter/material.dart';

import '../../config/feature_flags.dart';
import '../../domain/models/models.dart';
import '../theme/app_theme.dart';
import '../view_models/workout_view_model.dart';
import 'account_recovery_view.dart';
import 'calendar_view.dart';
import 'clients_view.dart';
import 'client_your_coach_view.dart';
import 'connect_ai_view.dart';
import 'notifications_view.dart';
import 'onboarding_view.dart';
import 'plan_detail_view.dart';
import 'plans_view.dart';
import 'privacy_view.dart';
import 'progress_view.dart';
import 'subscription_view.dart';

class SettingsView extends StatelessWidget {
  final WorkoutViewModel viewModel;

  /// Coach / paywall / subscription UI; off in the MVP (see feature_flags.dart).
  final bool businessFeatures;

  const SettingsView({
    super.key,
    required this.viewModel,
    this.businessFeatures = kBusinessFeatures,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        final connectedCount = viewModel.connectedAis.length;
        // Pro gating only exists when business features are on (MVP: off)
        final proGated =
            businessFeatures &&
            viewModel.subscriptionTier == SubscriptionTier.free;
        final now = DateTime.now();

        return Scaffold(
          backgroundColor: AppColors.background,
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Back button ← Today
                  InkWell(
                    key: const Key('settings-back-today'),
                    onTap: () => Navigator.of(context).pop(),
                    borderRadius: BorderRadius.circular(4),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Text(
                        '← Today',
                        style: AppTypography.mono(
                          fontSize: 12,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Large Title
                  Text(
                    'SETTINGS',
                    style: AppTypography.display(fontSize: 52, height: 0.95),
                  ),
                  const SizedBox(height: 20),

                  // Nav Items Group
                  Column(
                    children: [
                      if (businessFeatures) ...[
                        _buildNavTile(
                          title: 'Subscription',
                          subtitle:
                              viewModel.subscriptionTier ==
                                  SubscriptionTier.free
                              ? 'Free · Upgrade to Pro'
                              : viewModel.subscriptionTier ==
                                    SubscriptionTier.trial
                              ? 'Pro trial active · ${viewModel.subscriptionInfo.trialDaysRemaining}d left'
                              : viewModel.subscriptionTier ==
                                    SubscriptionTier.coach
                              ? 'Coach · ${viewModel.activeClientSeatCount}/20 seats'
                              : 'Pro active · \$${viewModel.subscriptionInfo.billingCycle == BillingCycle.yearly ? "29.99/yr" : "4.99/mo"}',
                          subtitleColor:
                              viewModel.subscriptionTier ==
                                  SubscriptionTier.free
                              ? AppColors.textMuted
                              : AppColors.primaryLime,
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) =>
                                    SubscriptionView(viewModel: viewModel),
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 8),
                      ],
                      if (businessFeatures &&
                          (viewModel.subscriptionTier ==
                                  SubscriptionTier.coach ||
                              viewModel.coachClients.isNotEmpty)) ...[
                        _buildNavTile(
                          title: 'Clients',
                          subtitle:
                              '${viewModel.activeClientSeatCount} of 20 seats · ${viewModel.coachClients.where((c) => c.hasChangesToReview).length} to review',
                          subtitleColor:
                              viewModel.coachClients.any(
                                (c) => c.hasChangesToReview,
                              )
                              ? Colors.white
                              : AppColors.textMuted,
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) =>
                                    ClientsView(viewModel: viewModel),
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 8),
                        _buildNavTile(
                          title: 'Move to a new phone',
                          subtitle: 'Recovery code for your account and Pro',
                          subtitleColor: AppColors.textMuted,
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) =>
                                    AccountRecoveryView(viewModel: viewModel),
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 8),
                      ],
                      if (businessFeatures &&
                          viewModel.clientCoachRelationship.hasCoach) ...[
                        _buildNavTile(
                          title: 'Your coach',
                          subtitle:
                              '${viewModel.clientCoachRelationship.coachName} · Pro included',
                          subtitleColor: AppColors.primaryLime,
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) =>
                                    ClientYourCoachView(viewModel: viewModel),
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 8),
                      ],
                      _buildNavTile(
                        title: 'Connect AI',
                        subtitle: proGated
                            ? 'Read-only on Free · edits need Pro'
                            : '$connectedCount connected',
                        subtitleColor: proGated
                            ? AppColors.textMuted
                            : AppColors.primaryLime,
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
                      const SizedBox(height: 8),
                      FutureBuilder<int>(
                        future: viewModel.sessionCountForMonth(now),
                        builder: (context, snapshot) {
                          return _buildNavTile(
                            title: 'Calendar',
                            subtitle:
                                '${snapshot.data ?? 0} sessions this month',
                            subtitleColor: AppColors.textMuted,
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) =>
                                      CalendarView(viewModel: viewModel),
                                ),
                              );
                            },
                          );
                        },
                      ),
                      const SizedBox(height: 8),
                      _buildNavTile(
                        title: 'Progress',
                        subtitle: 'Volume, e1RM per lift',
                        subtitleColor: AppColors.textMuted,
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) =>
                                  ProgressView(viewModel: viewModel),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 8),
                      _buildNavTile(
                        title: 'Plans',
                        subtitle:
                            '${viewModel.currentPlan?.name ?? "No plan"} · edit & workouts',
                        subtitleColor: AppColors.primaryLime,
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) =>
                                  PlansView(viewModel: viewModel),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 8),
                      _buildNavTile(
                        title: 'Plan Details',
                        subtitle:
                            '${viewModel.currentPlan?.name ?? "No plan"} · source + why',
                        subtitleColor: AppColors.textMuted,
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) =>
                                  PlanDetailView(viewModel: viewModel),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 8),
                      _buildNavTile(
                        title: 'Privacy',
                        subtitle: 'AI access, export & delete',
                        subtitleColor: AppColors.textMuted,
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) =>
                                  PrivacyView(viewModel: viewModel),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 8),
                      _buildNavTile(
                        title: 'Notifications',
                        subtitle: 'AI updates, rest alerts & quiet hours',
                        subtitleColor: AppColors.primaryLime,
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) =>
                                  NotificationsView(viewModel: viewModel),
                            ),
                          );
                        },
                      ),
                    ],
                  ),

                  const SizedBox(height: 24),

                  // Preferences Header
                  Text(
                    'PREFERENCES',
                    style: AppTypography.mono(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Preferences Card
                  Container(
                    decoration: BoxDecoration(
                      color: AppColors.surface1,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      children: [
                        // Units row
                        InkWell(
                          key: const Key('pref-units-row'),
                          onTap: () => viewModel.toggleWeightUnit(),
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(16),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 15,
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
                                Text(
                                  viewModel.preferredUnit.label,
                                  style: AppTypography.mono(
                                    fontSize: 13,
                                    color: const Color(0xFFC9CAC1),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const Divider(color: AppColors.borderLight, height: 1),

                        // Logger view row
                        InkWell(
                          key: const Key('pref-logger-view-row'),
                          onTap: () => viewModel.cycleLoggerViewMode(),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 15,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Logger view',
                                  style: AppTypography.body(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  _loggerViewName(viewModel.loggerViewMode),
                                  style: AppTypography.mono(
                                    fontSize: 13,
                                    color: const Color(0xFFC9CAC1),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const Divider(color: AppColors.borderLight, height: 1),

                        // Progression reminder row
                        InkWell(
                          key: const Key('pref-progression-row'),
                          onTap: () => viewModel.cycleProgressionReminder(),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 15,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Progression reminder',
                                  style: AppTypography.body(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  viewModel.progressionReminder,
                                  style: AppTypography.mono(
                                    fontSize: 13,
                                    color: const Color(0xFFC9CAC1),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const Divider(color: AppColors.borderLight, height: 1),

                        // Coaching tips switch row
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 15,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Coaching tips',
                                style: AppTypography.body(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              GestureDetector(
                                key: const Key('coaching-tips-switch'),
                                onTap: () => viewModel.toggleCoachingTips(),
                                child: Container(
                                  width: 44,
                                  height: 26,
                                  decoration: BoxDecoration(
                                    color: viewModel.coachingTipsEnabled
                                        ? AppColors.primaryLime
                                        : AppColors.surface3,
                                    borderRadius: BorderRadius.circular(13),
                                  ),
                                  child: AnimatedAlign(
                                    duration: const Duration(milliseconds: 150),
                                    alignment: viewModel.coachingTipsEnabled
                                        ? Alignment.centerRight
                                        : Alignment.centerLeft,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 3,
                                      ),
                                      child: Container(
                                        width: 20,
                                        height: 20,
                                        decoration: BoxDecoration(
                                          color: viewModel.coachingTipsEnabled
                                              ? AppColors.textDark
                                              : AppColors.textMuted,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Divider(color: AppColors.borderLight, height: 1),

                        // Re-run Onboarding row
                        InkWell(
                          key: const Key('pref-rerun-onboarding-row'),
                          onTap: () {
                            viewModel.resetOnboarding();
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) =>
                                    OnboardingView(viewModel: viewModel),
                              ),
                            );
                          },
                          borderRadius: const BorderRadius.vertical(
                            bottom: Radius.circular(16),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 15,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Re-run Onboarding',
                                  style: AppTypography.body(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  'Test flow ›',
                                  style: AppTypography.mono(
                                    fontSize: 12,
                                    color: AppColors.primaryLime,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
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

  static String _loggerViewName(LoggerViewMode mode) {
    switch (mode) {
      case LoggerViewMode.list:
        return 'List';
      case LoggerViewMode.chips:
        return 'Chips';
      case LoggerViewMode.focus:
        return 'Focus';
    }
  }

  Widget _buildNavTile({
    required String title,
    required String subtitle,
    required Color subtitleColor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface1,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTypography.body(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: AppTypography.mono(
                      fontSize: 12,
                      color: subtitleColor,
                    ),
                  ),
                ],
              ),
            ),
            const Text(
              '›',
              style: TextStyle(
                color: AppColors.textSubtle,
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
