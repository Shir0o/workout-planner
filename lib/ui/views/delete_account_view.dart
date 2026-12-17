import 'package:flutter/material.dart';

import '../../config/feature_flags.dart';
import '../theme/app_theme.dart';
import '../view_models/workout_view_model.dart';
import 'export_data_sheet.dart';
import 'hold_to_confirm_delete_view.dart';

class DeleteAccountView extends StatefulWidget {
  final WorkoutViewModel viewModel;

  /// Coach / paywall / subscription UI; off in the MVP (see feature_flags.dart).
  final bool businessFeatures;

  const DeleteAccountView({
    super.key,
    required this.viewModel,
    this.businessFeatures = kBusinessFeatures,
  });

  @override
  State<DeleteAccountView> createState() => _DeleteAccountViewState();
}

class _DeleteAccountViewState extends State<DeleteAccountView> {
  // Keep my data on this phone (default, safer) vs. erase everything.
  late bool _eraseEverything;

  @override
  void initState() {
    super.initState();
    // With no account there is no server copy to keep separate, so the only
    // meaningful choice is erasing the local data.
    _eraseEverything = !widget.viewModel.hasAccount;
  }

  @override
  Widget build(BuildContext context) {
    final viewModel = widget.viewModel;
    final hasAccount = viewModel.hasAccount;
    final planCount =
        (viewModel.currentPlan != null ? 1 : 0) + viewModel.otherPlans.length;
    final sessionCount = viewModel.sessionLogs.length;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 36),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight - 52,
                ),
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // ← Privacy Back Button
                      InkWell(
                        key: const Key('delete-account-back-privacy'),
                        onTap: () => Navigator.of(context).pop(),
                        borderRadius: BorderRadius.circular(4),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Text(
                            '← Privacy',
                            style: AppTypography.mono(
                              fontSize: 12,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Title
                      Text(
                        hasAccount ? 'DELETE ACCOUNT' : 'ERASE DATA',
                        style: AppTypography.display(
                          fontSize: 48,
                          height: 0.95,
                        ),
                      ),
                      const SizedBox(height: 10),

                      // Subtitle
                      Text(
                        hasAccount
                            ? 'Always erased: your sign-in, the server copy, and both AI connections.'
                            : 'Erases your plans, logs, and settings on this phone. The app starts fresh.',
                        style: AppTypography.mono(
                          fontSize: 12.5,
                          color: AppColors.textMuted,
                          height: 1.45,
                        ),
                      ),
                      const SizedBox(height: 20),

                      if (hasAccount) ...[
                        // Choice Option 1: Keep my data on this phone (Default)
                        InkWell(
                          key: const Key('delete-choice-keep-data'),
                          onTap: () => setState(() => _eraseEverything = false),
                          borderRadius: BorderRadius.circular(16),
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppColors.surface1,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: !_eraseEverything
                                    ? AppColors.textPrimary
                                    : AppColors.borderMedium,
                                width: !_eraseEverything ? 2 : 1,
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 22,
                                  height: 22,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: !_eraseEverything
                                          ? AppColors.textPrimary
                                          : AppColors.textSubtle,
                                      width: 2,
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  child: !_eraseEverything
                                      ? Container(
                                          width: 10,
                                          height: 10,
                                          decoration: const BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: AppColors.textPrimary,
                                          ),
                                        )
                                      : null,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Keep my data on this phone',
                                        style: AppTypography.body(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        'Plans and logs stay. Keep training offline, like before you connected an AI.',
                                        style: AppTypography.mono(
                                          fontSize: 12,
                                          color: AppColors.textMuted,
                                          height: 1.45,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],

                      // Choice Option 2: Erase everything
                      InkWell(
                        key: const Key('delete-choice-erase-all'),
                        onTap: () => setState(() => _eraseEverything = true),
                        borderRadius: BorderRadius.circular(16),
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: AppColors.surface1,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: _eraseEverything
                                  ? AppColors.textPrimary
                                  : AppColors.borderMedium,
                              width: _eraseEverything ? 2 : 1,
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 22,
                                height: 22,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: _eraseEverything
                                        ? AppColors.textPrimary
                                        : AppColors.textSubtle,
                                    width: 2,
                                  ),
                                ),
                                alignment: Alignment.center,
                                child: _eraseEverything
                                    ? Container(
                                        width: 10,
                                        height: 10,
                                        decoration: const BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: AppColors.textPrimary,
                                        ),
                                      )
                                    : null,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Erase everything',
                                      style: AppTypography.body(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      hasAccount
                                          ? 'Also wipes this phone: $planCount plans, $sessionCount sessions, PRs. The app starts fresh.'
                                          : 'Wipes this phone: $planCount plans, $sessionCount sessions, PRs. The app starts fresh.',
                                      style: AppTypography.mono(
                                        fontSize: 12,
                                        color: AppColors.textMuted,
                                        height: 1.45,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Apple Billing Notice (Turn 12c)
                      if (widget.businessFeatures &&
                          viewModel.hasActiveSubscription)
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: AppColors.amberCardBg,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: AppColors.amberCardBorder,
                              width: 1,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Pro is billed by Apple',
                                style: AppTypography.body(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.coachingAmber,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Deleting doesn\'t cancel it. Cancel in App Store → Subscriptions ›',
                                style: AppTypography.mono(
                                  fontSize: 12,
                                  color: const Color(0xFFC9CAC1),
                                  height: 1.45,
                                ),
                              ),
                            ],
                          ),
                        ),

                      const SizedBox(height: 24),
                      const Spacer(),

                      // Export first button
                      InkWell(
                        key: const Key('delete-export-first-btn'),
                        onTap: () {
                          ExportDataSheet.show(context, viewModel: viewModel);
                        },
                        borderRadius: BorderRadius.circular(29),
                        child: Container(
                          height: 58,
                          decoration: BoxDecoration(
                            color: AppColors.surface3,
                            borderRadius: BorderRadius.circular(29),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            'Export first',
                            style: AppTypography.body(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),

                      // Continue button
                      InkWell(
                        key: const Key('delete-continue-btn'),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => HoldToConfirmDeleteView(
                                viewModel: viewModel,
                                eraseEverything: _eraseEverything,
                              ),
                            ),
                          );
                        },
                        borderRadius: BorderRadius.circular(29),
                        child: Container(
                          height: 58,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(29),
                            border: Border.all(
                              color: AppColors.dangerRed,
                              width: 1.5,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            'CONTINUE',
                            style: AppTypography.display(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: AppColors.dangerRed,
                              letterSpacing: 0.5,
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
        ),
      ),
    );
  }
}
