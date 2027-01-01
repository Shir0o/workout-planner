import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../view_models/workout_view_model.dart';
import '../widgets/privacy_notice.dart';
import 'connect_ai_view.dart';
import 'delete_account_view.dart';
import 'export_data_sheet.dart';

class PrivacyView extends StatelessWidget {
  final WorkoutViewModel viewModel;

  const PrivacyView({super.key, required this.viewModel});

  void _showRevokeAllDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: AppColors.surface1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Text(
            'REVOKE ALL AI ACCESS',
            style: AppTypography.display(fontSize: 20, height: 1.0),
          ),
          content: Text(
            'Your connected AI clients will receive an error on their next call. You can reconnect anytime in Connect AI.',
            style: AppTypography.body(
              fontSize: 14,
              color: const Color(0xFFC9CAC1),
              height: 1.45,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(
                'Cancel',
                style: AppTypography.mono(
                  fontSize: 13,
                  color: AppColors.textMuted,
                ),
              ),
            ),
            TextButton(
              key: const Key('revoke-all-confirm-btn'),
              onPressed: () async {
                Navigator.of(dialogContext).pop();
                final messenger = ScaffoldMessenger.of(context);
                String text = 'All AI access revoked';
                try {
                  await viewModel.revokeAllAis();
                } catch (e) {
                  text = "Couldn't revoke: $e";
                }
                messenger.showSnackBar(
                  SnackBar(
                    content: Text(text),
                    duration: const Duration(seconds: 2),
                  ),
                );
              },
              child: Text(
                'Revoke all',
                style: AppTypography.mono(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.dangerRed,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        final connectedAis = viewModel.connectedAis;
        final hasAccount = viewModel.hasAccount;

        return Scaffold(
          backgroundColor: AppColors.background,
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ← Settings Header
                  InkWell(
                    key: const Key('privacy-back-settings'),
                    onTap: () => Navigator.of(context).pop(),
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

                  // Title
                  Text(
                    'PRIVACY',
                    style: AppTypography.display(fontSize: 52, height: 0.95),
                  ),
                  const SizedBox(height: 10),

                  // Subtitle
                  Text(
                    'Logs live on this phone. A copy syncs to our server to keep your devices in step and let a connected AI read it. No ads, no tracking.',
                    style: AppTypography.mono(
                      fontSize: 12.5,
                      color: AppColors.textMuted,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 24),

                  // AI ACCESS SECTION (Shown only when account connected / has connected AIs)
                  if (hasAccount && connectedAis.isNotEmpty) ...[
                    Text(
                      'AI ACCESS',
                      style: AppTypography.mono(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.6,
                        color: AppColors.textMuted,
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
                          ...connectedAis.map((ai) {
                            final permissions = <String>[];
                            if (ai.canRead) permissions.add('read');
                            if (ai.canWrite) permissions.add('write');
                            final permStr = permissions.join(' + ');

                            return InkWell(
                              key: Key('privacy-ai-row-${ai.id}'),
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) =>
                                        ConnectAiView(viewModel: viewModel),
                                  ),
                                );
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 14,
                                ),
                                decoration: const BoxDecoration(
                                  border: Border(
                                    bottom: BorderSide(
                                      color: AppColors.borderLight,
                                      width: 1,
                                    ),
                                  ),
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          ai.name,
                                          style: AppTypography.body(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          '$permStr · used ${ai.lastUsed}',
                                          style: AppTypography.mono(
                                            fontSize: 11.5,
                                            color: AppColors.textMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                    Text(
                                      '›',
                                      style: AppTypography.mono(
                                        fontSize: 16,
                                        color: AppColors.textSubtle,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }),

                          // Revoke all AI access button
                          InkWell(
                            key: const Key('revoke-all-ai-access-btn'),
                            onTap: () => _showRevokeAllDialog(context),
                            borderRadius: const BorderRadius.vertical(
                              bottom: Radius.circular(16),
                            ),
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 15,
                              ),
                              child: Text(
                                'Revoke all AI access',
                                style: AppTypography.body(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.dangerRed,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],

                  // Notice when offline / no account connected
                  if (!hasAccount) ...[
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.surface1,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.cloud_off,
                            color: AppColors.textMuted,
                            size: 20,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Offline-only mode. No remote account is connected. Data is saved locally on this device.',
                              style: AppTypography.mono(
                                fontSize: 12,
                                color: AppColors.textMuted,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],

                  // YOUR DATA SECTION
                  Text(
                    'YOUR DATA',
                    style: AppTypography.mono(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.6,
                      color: AppColors.textMuted,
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
                        // Export all data
                        InkWell(
                          key: const Key('privacy-export-all-btn'),
                          onTap: () {
                            ExportDataSheet.show(context, viewModel: viewModel);
                          },
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(16),
                          ),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                            decoration: const BoxDecoration(
                              border: Border(
                                bottom: BorderSide(
                                  color: AppColors.borderLight,
                                  width: 1,
                                ),
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Export all data',
                                      style: AppTypography.body(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      'JSON or CSV · works offline',
                                      style: AppTypography.mono(
                                        fontSize: 11.5,
                                        color: AppColors.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                                Text(
                                  '›',
                                  style: AppTypography.mono(
                                    fontSize: 16,
                                    color: AppColors.textSubtle,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                        // Delete account (shown only when account connected)
                        if (hasAccount)
                          InkWell(
                            key: const Key('privacy-delete-account-btn'),
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) =>
                                      DeleteAccountView(viewModel: viewModel),
                                ),
                              );
                            },
                            borderRadius: const BorderRadius.vertical(
                              bottom: Radius.circular(16),
                            ),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 14,
                              ),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Delete account',
                                        style: AppTypography.body(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.dangerRed,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        viewModel.userEmail.isNotEmpty
                                            ? 'signed in as ${viewModel.userEmail}'
                                            : 'anonymous device account',
                                        style: AppTypography.mono(
                                          fontSize: 11.5,
                                          color: AppColors.textMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                  Text(
                                    '›',
                                    style: AppTypography.mono(
                                      fontSize: 16,
                                      color: AppColors.textSubtle,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),

                        // Erase local data (shown only when no account connected)
                        if (!hasAccount)
                          InkWell(
                            key: const Key('privacy-erase-local-data-btn'),
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) =>
                                      DeleteAccountView(viewModel: viewModel),
                                ),
                              );
                            },
                            borderRadius: const BorderRadius.vertical(
                              bottom: Radius.circular(16),
                            ),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 14,
                              ),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Erase local data',
                                        style: AppTypography.body(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.dangerRed,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        'plans, logs, and settings on this phone',
                                        style: AppTypography.mono(
                                          fontSize: 11.5,
                                          color: AppColors.textMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                  Text(
                                    '›',
                                    style: AppTypography.mono(
                                      fontSize: 16,
                                      color: AppColors.textSubtle,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Privacy policy link
                  InkWell(
                    key: const Key('privacy-policy-link'),
                    onTap: () => openPrivacyPolicy(context),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Text(
                        'Privacy policy ›',
                        style: AppTypography.mono(
                          fontSize: 12,
                          color: const Color(0xFFC9CAC1),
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
}
