import 'package:flutter/material.dart';

import '../../domain/models/models.dart';
import '../theme/app_theme.dart';
import '../view_models/workout_view_model.dart';
import 'assign_plan_multi_client_sheet.dart';
import 'client_detail_view.dart';
import 'invite_client_sheet.dart';

class ClientsView extends StatefulWidget {
  final WorkoutViewModel viewModel;

  const ClientsView({super.key, required this.viewModel});

  @override
  State<ClientsView> createState() => _ClientsViewState();
}

class _ClientsViewState extends State<ClientsView> {
  String _activeTab = 'All'; // 'All', 'To review', 'Flags'

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        final clients = widget.viewModel.coachClients;
        final seatsUsed = widget.viewModel.activeClientSeatCount;
        const totalSeats = 20;

        final reviewCount = clients.where((c) => c.hasChangesToReview).length;
        final flagsCount = clients
            .where((c) => c.amberFlag != null && c.amberFlag!.isNotEmpty)
            .length;

        List<CoachClient> filteredClients = [];
        if (_activeTab == 'All') {
          // Sort order: changes to review first, then flags, then active/pending
          filteredClients = List.from(clients)
            ..sort((a, b) {
              if (a.hasChangesToReview && !b.hasChangesToReview) return -1;
              if (!a.hasChangesToReview && b.hasChangesToReview) return 1;
              final aHasFlag = a.amberFlag != null && a.amberFlag!.isNotEmpty;
              final bHasFlag = b.amberFlag != null && b.amberFlag!.isNotEmpty;
              if (aHasFlag && !bHasFlag) return -1;
              if (!aHasFlag && bHasFlag) return 1;
              return 0;
            });
        } else if (_activeTab == 'To review') {
          filteredClients = clients.where((c) => c.hasChangesToReview).toList();
        } else if (_activeTab == 'Flags') {
          filteredClients = clients
              .where((c) => c.amberFlag != null && c.amberFlag!.isNotEmpty)
              .toList();
        }

        return Scaffold(
          backgroundColor: AppColors.background,
          body: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header: ← Settings / Clients · 14 / 20 seats
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          InkWell(
                            key: const Key('clients-back-btn'),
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
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.surface1,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '$seatsUsed / $totalSeats seats',
                              style: AppTypography.mono(
                                fontSize: 11,
                                color: AppColors.primaryLime,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'CLIENTS',
                        style: AppTypography.display(
                          fontSize: 44,
                          height: 0.95,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Review client workout changes, manage plans, and track progress.',
                        style: AppTypography.body(
                          fontSize: 13,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),

                // Filter tabs
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20.0,
                    vertical: 6.0,
                  ),
                  child: Row(
                    children: [
                      _buildFilterChip('All', clients.length),
                      const SizedBox(width: 8),
                      _buildFilterChip(
                        'To review',
                        reviewCount,
                        isAlert: reviewCount > 0,
                      ),
                      const SizedBox(width: 8),
                      _buildFilterChip(
                        'Flags',
                        flagsCount,
                        isWarning: flagsCount > 0,
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 8),
                const Divider(color: AppColors.surface2, height: 1),

                // Client list
                Expanded(
                  child: filteredClients.isEmpty
                      ? Center(
                          child: Text(
                            'No clients in this category',
                            style: AppTypography.body(
                              fontSize: 14,
                              color: AppColors.textMuted,
                            ),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          itemCount: filteredClients.length,
                          separatorBuilder: (context, index) => const Divider(
                            color: AppColors.surface2,
                            height: 1,
                            indent: 76,
                          ),
                          itemBuilder: (context, index) {
                            final client = filteredClients[index];
                            return _buildClientTile(client);
                          },
                        ),
                ),

                // Bottom action bar: Assign plan | Invite client
                Container(
                  padding: const EdgeInsets.all(16.0),
                  decoration: const BoxDecoration(
                    color: AppColors.surface1,
                    border: Border(
                      top: BorderSide(color: AppColors.surface2, width: 1),
                    ),
                  ),
                  child: SafeArea(
                    top: false,
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            key: const Key('clients-assign-plan-btn'),
                            onPressed: () {
                              AssignPlanMultiClientSheet.show(
                                context,
                                viewModel: widget.viewModel,
                              );
                            },
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: AppColors.surface2),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: Text(
                              'Assign plan',
                              style: AppTypography.body(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton(
                            key: const Key('clients-invite-client-btn'),
                            onPressed: () {
                              InviteClientSheet.show(
                                context,
                                viewModel: widget.viewModel,
                              );
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primaryLime,
                              foregroundColor: AppColors.textDark,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: Text(
                              'Invite client',
                              style: AppTypography.body(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textDark,
                              ),
                            ),
                          ),
                        ),
                      ],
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

  Widget _buildFilterChip(
    String label,
    int count, {
    bool isAlert = false,
    bool isWarning = false,
  }) {
    final isSelected = _activeTab == label;

    Color badgeBg;
    Color badgeTextColor;
    if (isSelected) {
      badgeBg = AppColors.textDark.withValues(alpha: 0.15);
      badgeTextColor = AppColors.textDark;
    } else if (isAlert) {
      badgeBg = Colors.white;
      badgeTextColor = Colors.black;
    } else if (isWarning) {
      badgeBg = AppColors.coachingAmber;
      badgeTextColor = Colors.black;
    } else {
      badgeBg = AppColors.surface2;
      badgeTextColor = AppColors.textMuted;
    }

    return GestureDetector(
      key: Key('client-tab-$label'),
      onTap: () {
        setState(() {
          _activeTab = label;
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primaryLime : AppColors.surface1,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? AppColors.primaryLime : AppColors.surface2,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: AppTypography.mono(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected ? AppColors.textDark : AppColors.textPrimary,
              ),
            ),
            if (count > 0) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    color: badgeTextColor,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildClientTile(CoachClient client) {
    return InkWell(
      key: Key('client-tile-${client.id}'),
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) =>
                ClientDetailView(viewModel: widget.viewModel, client: client),
          ),
        );
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 12.0),
        child: Row(
          children: [
            // Avatar
            CircleAvatar(
              radius: 20,
              backgroundColor: AppColors.surface2,
              child: Text(
                client.initials,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
            ),
            const SizedBox(width: 14),

            // Info
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        client.name,
                        style: AppTypography.body(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(width: 8),
                      _buildStatusBadge(client),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${client.activePlanName} · Wk ${client.blockCurrentWeek} · ${client.lastTrainedDate}',
                    style: AppTypography.mono(
                      fontSize: 11.5,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),

            const Icon(
              Icons.chevron_right,
              color: AppColors.textMuted,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusBadge(CoachClient client) {
    if (client.hasChangesToReview) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          '${client.pendingChangesCount} changes',
          style: const TextStyle(
            color: Colors.black,
            fontSize: 10,
            fontWeight: FontWeight.bold,
          ),
        ),
      );
    } else if (client.amberFlag != null && client.amberFlag!.isNotEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: AppColors.coachingAmber.withValues(alpha: 0.2),
          border: Border.all(
            color: AppColors.coachingAmber.withValues(alpha: 0.6),
          ),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          client.amberFlag!,
          style: const TextStyle(
            color: AppColors.coachingAmber,
            fontSize: 10,
            fontWeight: FontWeight.bold,
          ),
        ),
      );
    } else if (client.status == ClientStatus.pendingInvite) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: AppColors.surface2,
          borderRadius: BorderRadius.circular(4),
        ),
        child: const Text(
          'Pending',
          style: TextStyle(color: AppColors.textMuted, fontSize: 10),
        ),
      );
    }
    return const SizedBox.shrink();
  }
}
