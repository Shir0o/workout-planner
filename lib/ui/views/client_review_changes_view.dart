import 'package:flutter/material.dart';

import '../../domain/models/models.dart';
import '../theme/app_theme.dart';
import '../view_models/workout_view_model.dart';

class ClientReviewChangesView extends StatefulWidget {
  final WorkoutViewModel viewModel;
  final CoachClient client;

  const ClientReviewChangesView({
    super.key,
    required this.viewModel,
    required this.client,
  });

  @override
  State<ClientReviewChangesView> createState() =>
      _ClientReviewChangesViewState();
}

class _ClientReviewChangesViewState extends State<ClientReviewChangesView> {
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        final currentClient = widget.viewModel.coachClients.firstWhere(
          (c) => c.id == widget.client.id,
          orElse: () => widget.client,
        );

        final pendingChanges = currentClient.changesToReview
            .where((c) => c.reviewStatus == ChangeReviewStatus.pending)
            .toList();

        return Scaffold(
          backgroundColor: AppColors.background,
          body: SafeArea(
            child: Stack(
              children: [
                Positioned.fill(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 120),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Back ← Client Name
                        InkWell(
                          key: const Key('client-review-back-btn'),
                          onTap: () => Navigator.pop(context),
                          borderRadius: BorderRadius.circular(4),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Text(
                              '← ${currentClient.name}',
                              style: AppTypography.mono(
                                fontSize: 12,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ),
                        ),
                        Text(
                          'REVIEW CHANGES',
                          style: AppTypography.mono(
                            fontSize: 11,
                            color: AppColors.textMuted,
                          ),
                        ),
                        const SizedBox(height: 4),

                        // Title: "2 CHANGES"
                        Text(
                          '${currentClient.pendingChangesCount} CHANGES',
                          style: AppTypography.display(
                            fontSize: 48,
                            height: 0.95,
                          ),
                        ),
                        const SizedBox(height: 8),

                        Text(
                          '${currentClient.name} made these in the app. They\'re live for them now. Revert puts your version back and tells them.',
                          style: AppTypography.body(
                            fontSize: 14,
                            color: AppColors.textMuted,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 18),

                        if (pendingChanges.isEmpty) ...[
                          Container(
                            padding: const EdgeInsets.all(24),
                            decoration: BoxDecoration(
                              color: AppColors.surface1,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            alignment: Alignment.center,
                            child: Column(
                              children: [
                                const Text(
                                  '✓',
                                  style: TextStyle(
                                    color: AppColors.primaryLime,
                                    fontSize: 28,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'All changes reviewed',
                                  style: AppTypography.body(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ] else ...[
                          Column(
                            children: pendingChanges.map((change) {
                              return _buildChangeCard(
                                context,
                                currentClient,
                                change,
                              );
                            }).toList(),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),

                // Bottom: "Keep all" button
                if (pendingChanges.isNotEmpty)
                  Positioned(
                    left: 20,
                    right: 20,
                    bottom: 24,
                    child: Column(
                      children: [
                        InkWell(
                          key: const Key('client-review-keep-all-btn'),
                          onTap: () {
                            widget.viewModel.keepAllClientChanges(
                              currentClient.id,
                            );
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                backgroundColor: AppColors.surface2,
                                content: Text(
                                  'Kept all client changes',
                                  style: AppTypography.mono(
                                    fontSize: 12,
                                    color: AppColors.primaryLime,
                                  ),
                                ),
                              ),
                            );
                          },
                          borderRadius: BorderRadius.circular(29),
                          child: Container(
                            height: 58,
                            width: double.infinity,
                            decoration: BoxDecoration(
                              color: AppColors.surface1,
                              borderRadius: BorderRadius.circular(29),
                              border: Border.all(
                                color: AppColors.borderMedium,
                                width: 1.5,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              'KEEP ALL',
                              style: AppTypography.display(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Changes you don\'t touch stay as they are',
                          style: AppTypography.mono(
                            fontSize: 11,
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
    );
  }

  Widget _buildChangeCard(
    BuildContext context,
    CoachClient client,
    ClientChangeItem change,
  ) {
    return Container(
      key: Key('change-card-${change.id}'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface1,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                change.workoutKey.toUpperCase(),
                style: AppTypography.mono(
                  fontSize: 10.5,
                  color: AppColors.textMuted,
                ),
              ),
              Text(
                change.dayLabel,
                style: AppTypography.mono(
                  fontSize: 11,
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          Text(
            change.exerciseName,
            style: AppTypography.body(
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),

          // Strikethrough before -> after
          Row(
            children: [
              Text(
                change.beforeText,
                style: AppTypography.mono(
                  fontSize: 14,
                  color: AppColors.textSubtle,
                ).copyWith(decoration: TextDecoration.lineThrough),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8.0),
                child: Text('→', style: TextStyle(color: AppColors.textMuted)),
              ),
              Text(
                change.afterText,
                style: AppTypography.mono(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),

          // Optional amber guardrail explanation
          if (change.guardrailTip != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.amberCardBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.amberCardBorder),
              ),
              child: Text(
                change.guardrailTip!,
                style: AppTypography.body(
                  fontSize: 12.5,
                  height: 1.45,
                  color: AppColors.coachingAmber,
                ),
              ),
            ),
          ],

          const SizedBox(height: 14),

          // Revert vs Keep Buttons
          Row(
            children: [
              Expanded(
                child: InkWell(
                  key: Key('revert-change-btn-${change.id}'),
                  onTap: () {
                    widget.viewModel.reviewClientChange(
                      clientId: client.id,
                      changeId: change.id,
                      keep: false,
                    );
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        backgroundColor: AppColors.surface2,
                        content: Text(
                          'Reverted ${change.exerciseName}',
                          style: AppTypography.mono(
                            fontSize: 12,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                    );
                  },
                  borderRadius: BorderRadius.circular(23),
                  child: Container(
                    height: 46,
                    decoration: BoxDecoration(
                      color: AppColors.surface3,
                      borderRadius: BorderRadius.circular(23),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      'Revert',
                      style: AppTypography.body(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: InkWell(
                  key: Key('keep-change-btn-${change.id}'),
                  onTap: () {
                    widget.viewModel.reviewClientChange(
                      clientId: client.id,
                      changeId: change.id,
                      keep: true,
                    );
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        backgroundColor: AppColors.surface2,
                        content: Text(
                          'Kept change for ${change.exerciseName}',
                          style: AppTypography.mono(
                            fontSize: 12,
                            color: AppColors.primaryLime,
                          ),
                        ),
                      ),
                    );
                  },
                  borderRadius: BorderRadius.circular(23),
                  child: Container(
                    height: 46,
                    decoration: BoxDecoration(
                      color: AppColors.primaryLime,
                      borderRadius: BorderRadius.circular(23),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      'KEEP',
                      style: AppTypography.display(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textDark,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
