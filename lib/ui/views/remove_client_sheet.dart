import 'package:flutter/material.dart';

import '../../domain/models/models.dart';
import '../theme/app_theme.dart';
import '../view_models/workout_view_model.dart';

class RemoveClientSheet extends StatelessWidget {
  final WorkoutViewModel viewModel;
  final CoachClient client;

  const RemoveClientSheet({
    super.key,
    required this.viewModel,
    required this.client,
  });

  static Future<void> show(
    BuildContext context, {
    required WorkoutViewModel viewModel,
    required CoachClient client,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) =>
          RemoveClientSheet(viewModel: viewModel, client: client),
    );
  }

  @override
  Widget build(BuildContext context) {
    final clientName = client.name;
    final firstName = clientName.split(' ').first;

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface1,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.only(
        top: 10,
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 30,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Drag handle
          Center(
            child: Container(
              width: 40,
              height: 5,
              decoration: BoxDecoration(
                color: AppColors.borderMedium,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          const SizedBox(height: 20),

          // Title
          Text(
            'REMOVE $firstName?'.toUpperCase(),
            style: AppTypography.display(fontSize: 38, height: 0.95),
          ),
          const SizedBox(height: 14),

          // Client consequences
          Text(
            clientName.toUpperCase(),
            style: AppTypography.mono(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: AppColors.textMuted,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 8),

          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surface2,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildBullet('Keeps all plans and logs', isPositive: true),
                _buildBullet(
                  'Keeps Pro for 7 more days, then Free',
                  isPositive: true,
                ),
                _buildBullet(
                  'Gets a notice. No message from you is sent',
                  isPositive: true,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Coach consequences
          Text(
            'YOU',
            style: AppTypography.mono(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: AppColors.textMuted,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 8),

          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surface2,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildBullet(
                  'Lose access to their plans and logs',
                  isPositive: false,
                ),
                _buildBullet(
                  'Your AI loses access to them too',
                  isPositive: false,
                ),
                _buildBullet(
                  'Seat frees up · ${viewModel.coachClients.length - 1} of 20',
                  isPositive: true,
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // Remove Button: Neutral white/off-white per Turn 8j spec (not red because nothing gets deleted)
          ElevatedButton(
            key: const Key('remove-client-confirm-btn'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.textPrimary,
              foregroundColor: AppColors.textDark,
              minimumSize: const Size.fromHeight(58),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(29),
              ),
              elevation: 0,
            ),
            onPressed: () {
              viewModel.removeClient(client.id);
              Navigator.pop(context); // pop sheet
              Navigator.pop(context); // pop detail view
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  backgroundColor: AppColors.surface2,
                  content: Text(
                    'Removed $clientName from coaching',
                    style: AppTypography.mono(
                      fontSize: 12,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              );
            },
            child: Text(
              'REMOVE CLIENT',
              style: AppTypography.display(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: AppColors.textDark,
              ),
            ),
          ),
          const SizedBox(height: 12),

          Center(
            child: InkWell(
              onTap: () => Navigator.pop(context),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  'Cancel',
                  style: AppTypography.body(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFFC9CAC1),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),

          Container(
            padding: const EdgeInsets.only(top: 12),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: AppColors.borderLight)),
            ),
            child: Text(
              'When a client taps Leave coach they see the same sheet from their side. The coach gets a notice in Clients for 7 days.',
              style: AppTypography.mono(
                fontSize: 11,
                color: AppColors.textMuted,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBullet(String text, {required bool isPositive}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Text(
            isPositive ? '✓ ' : '— ',
            style: TextStyle(
              color: isPositive ? AppColors.primaryLime : AppColors.textSubtle,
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
