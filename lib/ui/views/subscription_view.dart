import 'package:flutter/material.dart';

import '../../config/pricing.dart';
import '../../domain/models/models.dart';
import '../theme/app_theme.dart';
import '../view_models/workout_view_model.dart';
import 'paywall_sheet.dart';

class SubscriptionView extends StatelessWidget {
  final WorkoutViewModel viewModel;

  const SubscriptionView({super.key, required this.viewModel});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        final sub = viewModel.subscriptionInfo;
        final tier = sub.tier;

        return Scaffold(
          backgroundColor: AppColors.background,
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Back button ← Settings
                  InkWell(
                    key: const Key('subscription-back-settings'),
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

                  // Large Title
                  Text(
                    'SUBSCRIPTION',
                    style: AppTypography.display(fontSize: 48, height: 0.95),
                  ),
                  const SizedBox(height: 20),

                  // Tier specific status card
                  if (tier == SubscriptionTier.trial) ...[
                    _buildTrialCard(context, sub),
                  ] else if (tier == SubscriptionTier.pro) ...[
                    _buildProCard(context, sub),
                  ] else if (tier == SubscriptionTier.coach) ...[
                    _buildCoachCard(context, sub),
                  ] else ...[
                    _buildFreeCard(context, sub),
                  ],

                  const SizedBox(height: 24),

                  // Plan management section
                  Text(
                    'PLAN',
                    style: AppTypography.mono(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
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
                        // Billing row
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Billing',
                                style: AppTypography.body(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                tier == SubscriptionTier.coach
                                    ? 'Monthly · \$29.99'
                                    : '${Pricing.cycleLabel(sub.billingCycle)} · ${Pricing.priceLabel(sub.billingCycle)}',
                                style: AppTypography.mono(
                                  fontSize: 13,
                                  color: const Color(0xFFC9CAC1),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Divider(color: AppColors.borderLight, height: 1),

                        // Switch cycle if on Pro/Trial
                        if (tier != SubscriptionTier.coach) ...[
                          InkWell(
                            key: const Key('subscription-switch-cycle-btn'),
                            onTap: () {
                              final newCycle =
                                  sub.billingCycle == BillingCycle.yearly
                                  ? BillingCycle.monthly
                                  : BillingCycle.yearly;
                              viewModel.switchBillingCycle(newCycle);
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 14,
                              ),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    sub.billingCycle == BillingCycle.yearly
                                        ? 'Switch to monthly'
                                        : 'Switch to yearly (−50%)',
                                    style: AppTypography.body(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    '${Pricing.priceLabel(sub.billingCycle == BillingCycle.yearly ? BillingCycle.monthly : BillingCycle.yearly)} ›',
                                    style: AppTypography.mono(
                                      fontSize: 13,
                                      color: const Color(0xFFC9CAC1),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const Divider(
                            color: AppColors.borderLight,
                            height: 1,
                          ),
                        ],

                        // Manage in App Store button
                        InkWell(
                          key: const Key('subscription-manage-store-btn'),
                          onTap: () => _showStoreHelp(context),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Manage in App Store',
                                  style: AppTypography.body(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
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
                        ),
                        const Divider(color: AppColors.borderLight, height: 1),

                        // Restore purchases
                        InkWell(
                          key: const Key('subscription-restore-purchases-btn'),
                          onTap: () async {
                            final restored = await viewModel.restoreFromStore();
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                backgroundColor: AppColors.surface2,
                                content: Text(
                                  restored
                                      ? 'Purchases restored'
                                      : 'No purchase found for this account',
                                  style: AppTypography.mono(
                                    fontSize: 12,
                                    color: restored
                                        ? AppColors.primaryLime
                                        : AppColors.textMuted,
                                  ),
                                ),
                              ),
                            );
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Restore purchases',
                                  style: AppTypography.body(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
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
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),

                  // If you cancel card
                  Text(
                    'IF YOU CANCEL',
                    style: AppTypography.mono(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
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
                        _buildCancelBullet(
                          'Keep all logs and plans',
                          positive: true,
                        ),
                        _buildCancelBullet(
                          'Keep logging, free',
                          positive: true,
                        ),
                        _buildCancelBullet(
                          'AI can read logs, not edit plans',
                          positive: false,
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  // Action to cancel / switch tier for testing prototype
                  Center(
                    child: InkWell(
                      key: const Key('subscription-cancel-trial-btn'),
                      onTap: () {
                        if (tier == SubscriptionTier.free) {
                          PaywallSheet.show(context, viewModel: viewModel);
                        } else {
                          _showStoreHelp(context);
                        }
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          tier == SubscriptionTier.free
                              ? 'Upgrade to Pro'
                              : 'Cancel subscription',
                          style: AppTypography.body(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: tier == SubscriptionTier.free
                                ? AppColors.primaryLime
                                : AppColors.textMuted,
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

  /// Cancelling and switching plans belong to the store, not to us.
  void _showStoreHelp(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface1,
        title: Text(
          'Manage subscription',
          style: AppTypography.display(fontSize: 22),
        ),
        content: Text(
          'Open your store subscriptions to change or cancel Pro. Your logs and plans stay on this phone.',
          style: AppTypography.body(fontSize: 14, color: AppColors.textMuted),
        ),
        actions: [
          TextButton(
            key: const Key('store-help-close'),
            onPressed: () => Navigator.pop(context),
            child: Text(
              'Got it',
              style: AppTypography.mono(
                fontSize: 12,
                color: AppColors.primaryLime,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // 7d: Subscription · trial active
  Widget _buildTrialCard(BuildContext context, SubscriptionInfo sub) {
    final curDay = sub.trialDayCurrent;
    return Container(
      key: const Key('subscription-trial-card'),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface1,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'PRO TRIAL',
                style: AppTypography.display(
                  fontSize: 28,
                  color: AppColors.primaryLime,
                ),
              ),
              Text(
                'day $curDay of 7',
                style: AppTypography.mono(
                  fontSize: 12,
                  color: const Color(0xFFC9CAC1),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 7-segment progress bar
          Row(
            children: List.generate(7, (i) {
              final isFilled = i < curDay;
              return Expanded(
                child: Container(
                  height: 6,
                  margin: EdgeInsets.only(right: i < 6 ? 4 : 0),
                  decoration: BoxDecoration(
                    color: isFilled
                        ? AppColors.primaryLime
                        : AppColors.borderMedium,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 12),

          RichText(
            text: TextSpan(
              style: AppTypography.body(
                fontSize: 13,
                color: AppColors.textMuted,
                height: 1.5,
              ),
              children: [
                const TextSpan(text: 'First charge '),
                TextSpan(
                  text: sub.billingCycle == BillingCycle.yearly
                      ? '\$29.99 on Oct 8'
                      : '\$4.99 on Oct 8',
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const TextSpan(text: '. We\'ll remind you 2 days before.'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // 7e: Subscription · Pro active
  Widget _buildProCard(BuildContext context, SubscriptionInfo sub) {
    final cycleText = sub.billingCycle == BillingCycle.yearly
        ? 'Yearly'
        : 'Monthly';
    final priceText = sub.billingCycle == BillingCycle.yearly
        ? '\$29.99'
        : '\$4.99';

    return Container(
      key: const Key('subscription-pro-card'),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.primaryLime,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'ACTIVE',
            style: AppTypography.mono(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: AppColors.textDark,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'PRO · $cycleText'.toUpperCase(),
            style: AppTypography.display(
              fontSize: 38,
              height: 0.95,
              color: AppColors.textDark,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Renews Oct 8, 2027 · $priceText',
            style: AppTypography.mono(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.textDark,
            ),
          ),
        ],
      ),
    );
  }

  // 8i: Coach Billing Card
  Widget _buildCoachCard(BuildContext context, SubscriptionInfo sub) {
    return Container(
      key: const Key('subscription-coach-card'),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.primaryLime,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'ACTIVE',
            style: AppTypography.mono(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: AppColors.textDark,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'COACH',
            style: AppTypography.display(
              fontSize: 38,
              height: 0.95,
              color: AppColors.textDark,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '\$29.99/mo · renews Oct 14',
            style: AppTypography.mono(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.textDark,
            ),
          ),
        ],
      ),
    );
  }

  // 7f: Subscription · on Free
  Widget _buildFreeCard(BuildContext context, SubscriptionInfo sub) {
    return Column(
      children: [
        Container(
          key: const Key('subscription-free-card'),
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: AppColors.surface1,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('FREE', style: AppTypography.display(fontSize: 28)),
                  Text(
                    '1 of 1 plans used',
                    style: AppTypography.mono(
                      fontSize: 12,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                height: 6,
                decoration: BoxDecoration(
                  color: const Color(0xFFC9CAC1),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Upgrade button
        ElevatedButton(
          key: const Key('subscription-try-pro-btn'),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primaryLime,
            foregroundColor: AppColors.textDark,
            minimumSize: const Size.fromHeight(56),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(28),
            ),
            elevation: 0,
          ),
          onPressed: () {
            PaywallSheet.show(context, viewModel: viewModel);
          },
          child: Text(
            'TRY PRO 7 DAYS FREE',
            style: AppTypography.display(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: AppColors.textDark,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCancelBullet(String text, {required bool positive}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Text(
            positive ? '✓ ' : '— ',
            style: TextStyle(
              color: positive ? AppColors.primaryLime : AppColors.textSubtle,
              fontWeight: FontWeight.bold,
            ),
          ),
          Expanded(
            child: Text(
              text,
              style: AppTypography.body(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: const Color(0xFFC9CAC1),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
