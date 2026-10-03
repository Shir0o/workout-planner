import 'package:flutter/material.dart';

import '../../domain/models/models.dart';
import '../theme/app_theme.dart';
import '../view_models/workout_view_model.dart';
import 'client_review_changes_view.dart';
import 'remove_client_sheet.dart';

class ClientDetailView extends StatelessWidget {
  final WorkoutViewModel viewModel;
  final CoachClient client;

  const ClientDetailView({
    super.key,
    required this.viewModel,
    required this.client,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        final currentClient = viewModel.coachClients.firstWhere(
          (c) => c.id == client.id,
          orElse: () => client,
        );

        return Scaffold(
          backgroundColor: AppColors.background,
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Top bar: ← Clients · •••
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      InkWell(
                        key: const Key('client-detail-back-btn'),
                        onTap: () => Navigator.pop(context),
                        borderRadius: BorderRadius.circular(4),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Text(
                            '← Clients',
                            style: AppTypography.mono(
                              fontSize: 12,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        key: const Key('client-detail-more-btn'),
                        icon: const Text(
                          '•••',
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 18,
                          ),
                        ),
                        onPressed: () {
                          _showMoreOptions(context, currentClient);
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Client Name
                  Text(
                    currentClient.name.toUpperCase(),
                    style: AppTypography.display(fontSize: 48, height: 0.95),
                  ),
                  const SizedBox(height: 6),

                  Text(
                    '${currentClient.activePlanName} · week ${currentClient.blockCurrentWeek} of ${currentClient.blockTotalWeeks} · deload in 2 wks',
                    style: AppTypography.mono(
                      fontSize: 12,
                      color: AppColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Three metric cards: This block, Last, PRs
                  Row(
                    children: [
                      Expanded(
                        child: _buildMetricCard(
                          title: 'THIS BLOCK',
                          value:
                              '${currentClient.blockSessionsDone}/${currentClient.blockSessionsTotal}',
                          subtitle: 'sessions',
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildMetricCard(
                          title: 'LAST',
                          value: currentClient.lastTrainedDate.contains('today')
                              ? 'Today'
                              : 'Past',
                          subtitle: 'Workout B',
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildMetricCard(
                          title: 'PRS',
                          value: '${currentClient.prsThisWeek}',
                          subtitle: 'this week',
                          valueColor: AppColors.primaryLime,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Changes to review banner (White banner per spec)
                  if (currentClient.hasChangesToReview) ...[
                    InkWell(
                      key: const Key('client-review-banner-btn'),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => ClientReviewChangesView(
                              viewModel: viewModel,
                              client: currentClient,
                            ),
                          ),
                        );
                      },
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.textPrimary,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${currentClient.name.split(" ").first.toUpperCase()} CHANGED ${currentClient.pendingChangesCount} THINGS',
                                    style: AppTypography.display(
                                      fontSize: 16,
                                      color: AppColors.textDark,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Already applied · keep or revert',
                                    style: AppTypography.mono(
                                      fontSize: 11,
                                      color: AppColors.textDark,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              'Review ›',
                              style: AppTypography.mono(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textDark,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                  ],

                  // Recent logs section
                  Text(
                    'RECENT LOGS',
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
                      children: currentClient.recentLogsSummary.isNotEmpty
                          ? currentClient.recentLogsSummary.map((log) {
                              final isLast =
                                  log == currentClient.recentLogsSummary.last;
                              return Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 13,
                                ),
                                decoration: BoxDecoration(
                                  border: isLast
                                      ? null
                                      : const Border(
                                          bottom: BorderSide(
                                            color: AppColors.borderLight,
                                          ),
                                        ),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        log,
                                        style: AppTypography.body(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }).toList()
                          : [
                              Padding(
                                padding: const EdgeInsets.all(16.0),
                                child: Text(
                                  'No recent logs available',
                                  style: AppTypography.mono(
                                    fontSize: 12,
                                    color: AppColors.textMuted,
                                  ),
                                ),
                              ),
                            ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Plan & Progress Links
                  Container(
                    decoration: BoxDecoration(
                      color: AppColors.surface1,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 15,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Plan · ${currentClient.activePlanName}',
                                style: AppTypography.body(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                'Edit ›',
                                style: AppTypography.mono(
                                  fontSize: 13,
                                  color: const Color(0xFFC9CAC1),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Divider(color: AppColors.borderLight, height: 1),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 15,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Progress & calendar',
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
                                ),
                              ),
                            ],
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

  Widget _buildMetricCard({
    required String title,
    required String value,
    required String subtitle,
    Color? valueColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface1,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: AppTypography.mono(fontSize: 10, color: AppColors.textMuted),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: AppTypography.display(
              fontSize: 24,
              color: valueColor ?? AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: AppTypography.mono(
              fontSize: 10.5,
              color: AppColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }

  void _showMoreOptions(BuildContext context, CoachClient client) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return Container(
          decoration: const BoxDecoration(
            color: AppColors.surface1,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                key: const Key('more-option-remove-client'),
                title: Text(
                  'Remove client',
                  style: AppTypography.body(
                    fontSize: 16,
                    color: AppColors.textPrimary,
                  ),
                ),
                onTap: () {
                  Navigator.pop(context);
                  RemoveClientSheet.show(
                    context,
                    viewModel: viewModel,
                    client: client,
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }
}
