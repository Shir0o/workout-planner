import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/models/models.dart';
import '../theme/app_theme.dart';
import '../view_models/workout_view_model.dart';

class ConnectAiView extends StatelessWidget {
  final WorkoutViewModel viewModel;

  const ConnectAiView({super.key, required this.viewModel});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        final connectedAis = viewModel.connectedAis;

        return Scaffold(
          backgroundColor: AppColors.background,
          body: SafeArea(
            child: Stack(
              children: [
                Positioned.fill(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 110),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Header: ← Settings
                        InkWell(
                          key: const Key('connect-ai-back-settings'),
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
                          viewModel.subscriptionTier == SubscriptionTier.coach
                              ? 'COACH MCP'
                              : 'CONNECT AI',
                          style: AppTypography.display(
                            fontSize: 44,
                            height: 0.95,
                          ),
                        ),
                        const SizedBox(height: 8),

                        // Description
                        Text(
                          viewModel.subscriptionTier == SubscriptionTier.coach
                              ? 'Your Coach MCP endpoint covers your own workouts plus all ${viewModel.coachClients.length} clients in your roster. Claude or ChatGPT can read logs and propose adjustments across your entire client base.'
                              : 'Add this as a custom connector (MCP) in your AI app. Works with Claude, ChatGPT, Gemini and any MCP client.',
                          style: AppTypography.body(
                            fontSize: 14,
                            fontWeight: FontWeight.w400,
                            color: const Color(0xFFA8A99F),
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 18),

                        // Server URL & Token
                        Text(
                          'SERVER URL',
                          style: AppTypography.mono(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.6,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          height: 52,
                          padding: const EdgeInsets.only(left: 14, right: 6),
                          decoration: BoxDecoration(
                            color: AppColors.surface1,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  viewModel.subscriptionTier ==
                                          SubscriptionTier.coach
                                      ? 'mcp.wkp.app/c/alex'
                                      : viewModel.mcpServerUrl,
                                  style: AppTypography.mono(
                                    fontSize: 13,
                                    color: const Color(0xFFE4E5DC),
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              InkWell(
                                key: const Key('copy-server-url-btn'),
                                onTap: () {
                                  final urlToCopy =
                                      viewModel.subscriptionTier ==
                                          SubscriptionTier.coach
                                      ? 'https://mcp.wkp.app/c/alex'
                                      : viewModel.mcpServerUrl;
                                  Clipboard.setData(
                                    ClipboardData(text: urlToCopy),
                                  );
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Server URL copied'),
                                      duration: Duration(seconds: 1),
                                    ),
                                  );
                                },
                                borderRadius: BorderRadius.circular(10),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.primaryLime,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    'Copy',
                                    style: AppTypography.mono(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textDark,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),

                        Text(
                          'TOKEN',
                          style: AppTypography.mono(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.6,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          height: 52,
                          padding: const EdgeInsets.only(left: 14, right: 6),
                          decoration: BoxDecoration(
                            color: AppColors.surface1,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  viewModel.mcpTokenMasked,
                                  style: AppTypography.mono(
                                    fontSize: 13,
                                    color: AppColors.textSubtle,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              InkWell(
                                key: const Key('copy-token-btn'),
                                onTap: () {
                                  Clipboard.setData(
                                    const ClipboardData(
                                      text: 'wp_live_secret_token_3a9c',
                                    ),
                                  );
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Token copied'),
                                      duration: Duration(seconds: 1),
                                    ),
                                  );
                                },
                                borderRadius: BorderRadius.circular(10),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.surface3,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    'Copy',
                                    style: AppTypography.mono(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),

                        // Connected AIs List Header
                        Text(
                          'CONNECTED · ${connectedAis.length}',
                          style: AppTypography.mono(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.6,
                          ),
                        ),
                        const SizedBox(height: 8),

                        // Connected AI Cards
                        Column(
                          children: connectedAis.map((ai) {
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 8.0),
                              child: Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: AppColors.surface1,
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.baseline,
                                      textBaseline: TextBaseline.alphabetic,
                                      children: [
                                        Text(
                                          ai.name,
                                          style: AppTypography.body(
                                            fontSize: 17,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        Text(
                                          'last used ${ai.lastUsed}',
                                          style: AppTypography.mono(
                                            fontSize: 11,
                                            color: AppColors.textMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 10),
                                    Row(
                                      children: [
                                        // Read checkbox / badge
                                        InkWell(
                                          key: Key('ai-${ai.id}-read-toggle'),
                                          onTap: () =>
                                              viewModel.toggleAiPermission(
                                                aiId: ai.id,
                                                isRead: true,
                                              ),
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 6,
                                            ),
                                            decoration: BoxDecoration(
                                              color: ai.canRead
                                                  ? AppColors.primaryLime
                                                  : Colors.transparent,
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                              border: ai.canRead
                                                  ? null
                                                  : Border.all(
                                                      color: AppColors
                                                          .borderMedium,
                                                    ),
                                            ),
                                            child: Text(
                                              ai.canRead ? 'Read ✓' : 'Read',
                                              style: AppTypography.mono(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                                color: ai.canRead
                                                    ? AppColors.textDark
                                                    : AppColors.textMuted,
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),

                                        // Write checkbox / badge
                                        InkWell(
                                          key: Key('ai-${ai.id}-write-toggle'),
                                          onTap: () =>
                                              viewModel.toggleAiPermission(
                                                aiId: ai.id,
                                                isRead: false,
                                              ),
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 6,
                                            ),
                                            decoration: BoxDecoration(
                                              color: ai.canWrite
                                                  ? AppColors.primaryLime
                                                  : Colors.transparent,
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                              border: ai.canWrite
                                                  ? null
                                                  : Border.all(
                                                      color: AppColors
                                                          .borderMedium,
                                                    ),
                                            ),
                                            child: Text(
                                              ai.canWrite ? 'Write ✓' : 'Write',
                                              style: AppTypography.mono(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                                color: ai.canWrite
                                                    ? AppColors.textDark
                                                    : AppColors.textMuted,
                                              ),
                                            ),
                                          ),
                                        ),
                                        const Spacer(),

                                        // Revoke action
                                        InkWell(
                                          key: Key('ai-${ai.id}-revoke-btn'),
                                          onTap: () =>
                                              viewModel.revokeAi(ai.id),
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 6,
                                            ),
                                            child: Text(
                                              'Revoke',
                                              style: AppTypography.mono(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                                color: const Color(0xFFE57A5A),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  ),
                ),

                // Bottom pill CTA: Setup guide per app
                Positioned(
                  left: 20,
                  right: 20,
                  bottom: 30,
                  child: Container(
                    height: 58,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(29),
                      border: Border.all(
                        color: AppColors.borderMedium,
                        width: 1.5,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      'SETUP GUIDE PER APP',
                      style: AppTypography.display(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
