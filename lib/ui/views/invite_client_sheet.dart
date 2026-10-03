import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';
import '../view_models/workout_view_model.dart';

class InviteClientSheet extends StatefulWidget {
  final WorkoutViewModel viewModel;

  const InviteClientSheet({super.key, required this.viewModel});

  static Future<void> show(
    BuildContext context, {
    required WorkoutViewModel viewModel,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => InviteClientSheet(viewModel: viewModel),
    );
  }

  @override
  State<InviteClientSheet> createState() => _InviteClientSheetState();
}

class _InviteClientSheetState extends State<InviteClientSheet> {
  final _nameController = TextEditingController(text: 'New Client');
  String _selectedPlan = 'Full Body 3×';
  final String _inviteLink = 'wkp.app/j/alex-7Q4K';

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final seatNumber = widget.viewModel.coachClients.length + 1;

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
      child: SingleChildScrollView(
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
            const SizedBox(height: 14),

            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                InkWell(
                  onTap: () => Navigator.pop(context),
                  child: Padding(
                    padding: const EdgeInsets.all(4.0),
                    child: Text(
                      '✕ Close',
                      style: AppTypography.mono(
                        fontSize: 12,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),

            Text(
              'INVITE\nA CLIENT',
              style: AppTypography.display(fontSize: 44, height: 0.95),
            ),
            const SizedBox(height: 8),

            Text(
              'Send the link any way you like. They get Pro free while you coach them.',
              style: AppTypography.body(
                fontSize: 14,
                color: AppColors.textMuted,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 16),

            // Client name input
            TextField(
              key: const Key('invite-client-name-input'),
              controller: _nameController,
              style: AppTypography.body(
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
              decoration: InputDecoration(
                labelText: 'CLIENT NAME',
                labelStyle: AppTypography.mono(
                  fontSize: 10.5,
                  color: AppColors.textMuted,
                ),
                filled: true,
                fillColor: AppColors.surface2,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
              ),
            ),
            const SizedBox(height: 16),

            Text(
              'START THEM ON',
              style: AppTypography.mono(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: AppColors.textMuted,
                letterSpacing: 0.6,
              ),
            ),
            const SizedBox(height: 8),

            Container(
              decoration: BoxDecoration(
                color: AppColors.surface2,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  _buildPlanRow('Full Body 3×', '12 wks'),
                  const Divider(color: AppColors.borderLight, height: 1),
                  _buildPlanRow('Strength 4×4', '8 wks'),
                  const Divider(color: AppColors.borderLight, height: 1),
                  _buildPlanRow('No plan yet', ''),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Invite link card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.surface2,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'INVITE LINK · SINGLE USE · 7 DAYS',
                    style: AppTypography.mono(
                      fontSize: 10,
                      color: AppColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _inviteLink,
                          style: AppTypography.mono(
                            fontSize: 14,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      InkWell(
                        key: const Key('invite-client-copy-btn'),
                        onTap: () {
                          Clipboard.setData(ClipboardData(text: _inviteLink));
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              backgroundColor: AppColors.surface2,
                              content: Text(
                                'Invite link copied',
                                style: AppTypography.mono(
                                  fontSize: 12,
                                  color: AppColors.primaryLime,
                                ),
                              ),
                            ),
                          );
                        },
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surface3,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            'Copy',
                            style: AppTypography.mono(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            Text(
              'Seat $seatNumber of 20 · included in your plan',
              style: AppTypography.mono(
                fontSize: 11,
                color: AppColors.textMuted,
              ),
            ),
            const SizedBox(height: 16),

            // Share invite button
            ElevatedButton(
              key: const Key('invite-client-share-btn'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryLime,
                foregroundColor: AppColors.textDark,
                minimumSize: const Size.fromHeight(58),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(29),
                ),
                elevation: 0,
              ),
              onPressed: () {
                final name = _nameController.text.trim();
                if (name.isNotEmpty) {
                  widget.viewModel.inviteClient(
                    clientName: name,
                    initialPlanName: _selectedPlan,
                  );
                }
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    backgroundColor: AppColors.surface2,
                    content: Text(
                      'Invite sent to $name',
                      style: AppTypography.mono(
                        fontSize: 12,
                        color: AppColors.primaryLime,
                      ),
                    ),
                  ),
                );
              },
              child: Text(
                'SHARE INVITE',
                style: AppTypography.display(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textDark,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlanRow(String planName, String duration) {
    final isSelected = _selectedPlan == planName;
    return InkWell(
      onTap: () => setState(() => _selectedPlan = planName),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: Row(
          children: [
            Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: isSelected
                      ? AppColors.primaryLime
                      : AppColors.borderMedium,
                  width: isSelected ? 5 : 1.5,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                planName,
                style: AppTypography.body(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (duration.isNotEmpty)
              Text(
                duration,
                style: AppTypography.mono(
                  fontSize: 11,
                  color: AppColors.textMuted,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
