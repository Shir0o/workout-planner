import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../view_models/workout_view_model.dart';
import '../widgets/hold_to_delete_button.dart';
import 'delete_success_view.dart';

class HoldToConfirmDeleteView extends StatelessWidget {
  final WorkoutViewModel viewModel;
  final bool eraseEverything;

  const HoldToConfirmDeleteView({
    super.key,
    required this.viewModel,
    required this.eraseEverything,
  });

  @override
  Widget build(BuildContext context) {
    final hasAccount = viewModel.hasAccount;
    final email = viewModel.userEmail.isNotEmpty
        ? viewModel.userEmail
        : 'anonymous device account';
    final connectedAisList = viewModel.connectedAis.isNotEmpty
        ? viewModel.connectedAis.map((a) => a.name).join(', ')
        : 'No AI connected';

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 36),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ← Back Button
              InkWell(
                key: const Key('hold-delete-back-btn'),
                onTap: () => Navigator.of(context).pop(),
                borderRadius: BorderRadius.circular(4),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    '← Back',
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
                'THIS CAN\'T BE UNDONE',
                style: AppTypography.display(fontSize: 48, height: 0.95),
              ),
              const SizedBox(height: 22),

              // Summary Card of what gets erased vs kept
              Container(
                decoration: BoxDecoration(
                  color: AppColors.surface1,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    if (hasAccount) ...[
                      _buildRow(
                        label: 'Sign-in $email',
                        status: 'erased',
                        statusColor: AppColors.dangerRed,
                        isLast: false,
                      ),
                      _buildRow(
                        label: 'Server copy',
                        status: 'erased',
                        statusColor: AppColors.dangerRed,
                        isLast: false,
                      ),
                      _buildRow(
                        label: connectedAisList,
                        status: 'disconnected',
                        statusColor: AppColors.dangerRed,
                        isLast: false,
                      ),
                      _buildRow(
                        label: 'Plans + logs on this phone',
                        status: eraseEverything ? 'erased' : 'kept',
                        statusColor: eraseEverything
                            ? AppColors.dangerRed
                            : AppColors.primaryLime,
                        isLast: true,
                      ),
                    ] else ...[
                      _buildRow(
                        label: 'Plans + logs on this phone',
                        status: 'erased',
                        statusColor: AppColors.dangerRed,
                        isLast: false,
                      ),
                      _buildRow(
                        label: 'Settings + preferences',
                        status: 'erased',
                        statusColor: AppColors.dangerRed,
                        isLast: true,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Informational footnote
              Text(
                hasAccount
                    ? 'Erased from our server right away when online. If you\'re offline, the delete is queued and sent the next time you connect. Forma does not keep a separate archive of deleted accounts. Cloudflare, as the hosting provider, may keep short-lived backups under its own terms.'
                    : 'Erased from this phone right away.',
                style: AppTypography.mono(
                  fontSize: 12,
                  color: AppColors.textMuted,
                  height: 1.45,
                ),
              ),

              const Spacer(),

              // 3-Second Hold to Delete interactive button
              HoldToDeleteButton(
                key: const Key('hold-to-delete-button'),
                label: 'Hold to delete',
                onConfirmed: () async {
                  if (eraseEverything) {
                    await viewModel.wipeAllData();
                    if (context.mounted) {
                      // Navigate back to the root of the app (which will render onboarding/fresh state)
                      Navigator.of(context).popUntil((route) => route.isFirst);
                    }
                  } else {
                    await viewModel.deleteRemoteAccountOnly();
                    if (context.mounted) {
                      Navigator.pushReplacement(
                        context,
                        MaterialPageRoute(
                          builder: (context) =>
                              DeleteSuccessView(viewModel: viewModel),
                        ),
                      );
                    }
                  }
                },
              ),
              const SizedBox(height: 12),

              // Sub-text hint
              Center(
                child: Text(
                  'Hold for 3 s · let go to stop',
                  style: AppTypography.mono(
                    fontSize: 11.5,
                    color: AppColors.textMuted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRow({
    required String label,
    required String status,
    required Color statusColor,
    required bool isLast,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        border: isLast
            ? null
            : const Border(
                bottom: BorderSide(color: AppColors.borderLight, width: 1),
              ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              style: AppTypography.body(
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 12),
          Text(
            status,
            style: AppTypography.mono(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: statusColor,
            ),
          ),
        ],
      ),
    );
  }
}
