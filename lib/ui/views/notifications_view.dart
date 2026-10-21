import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../view_models/workout_view_model.dart';

class NotificationsView extends StatelessWidget {
  final WorkoutViewModel viewModel;

  const NotificationsView({super.key, required this.viewModel});

  void _showQuietHoursPicker(BuildContext context) {
    final prefs = viewModel.notificationPreferences;
    int startHour = prefs.quietHoursStartHour;
    int startMinute = prefs.quietHoursStartMinute;
    int endHour = prefs.quietHoursEndHour;
    int endMinute = prefs.quietHoursEndMinute;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Container(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 36),
              decoration: const BoxDecoration(
                color: AppColors.surface1,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.surface3,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'QUIET HOURS SCHEDULE',
                    style: AppTypography.display(fontSize: 22, height: 1.0),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'AI and progress notifications will be queued until the morning. Rest timer alerts remain exempt.',
                    style: AppTypography.body(
                      fontSize: 13,
                      color: AppColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _buildSchedulePicker(
                        label: 'START',
                        hour: startHour,
                        minute: startMinute,
                        onChanged: (h, m) {
                          setSheetState(() {
                            startHour = h;
                            startMinute = m;
                          });
                        },
                      ),
                      Text(
                        'to',
                        style: AppTypography.mono(
                          fontSize: 14,
                          color: AppColors.textMuted,
                        ),
                      ),
                      _buildSchedulePicker(
                        label: 'END',
                        hour: endHour,
                        minute: endMinute,
                        onChanged: (h, m) {
                          setSheetState(() {
                            endHour = h;
                            endMinute = m;
                          });
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  InkWell(
                    key: const Key('save-quiet-hours-btn'),
                    onTap: () {
                      viewModel.setQuietHoursSchedule(
                        startHour: startHour,
                        startMinute: startMinute,
                        endHour: endHour,
                        endMinute: endMinute,
                      );
                      Navigator.of(ctx).pop();
                    },
                    borderRadius: BorderRadius.circular(28),
                    child: Container(
                      height: 54,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: AppColors.primaryLime,
                        borderRadius: BorderRadius.circular(28),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        'SAVE SCHEDULE',
                        style: AppTypography.display(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textDark,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildSchedulePicker({
    required String label,
    required int hour,
    required int minute,
    required void Function(int hour, int minute) onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTypography.mono(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: AppColors.textMuted,
            letterSpacing: 0.6,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.surface2,
            borderRadius: BorderRadius.circular(12),
          ),
          child: DropdownButton<int>(
            key: Key('quiet-hours-dropdown-${label.toLowerCase()}'),
            value: hour,
            dropdownColor: AppColors.surface2,
            underline: const SizedBox.shrink(),
            icon: const Icon(
              Icons.keyboard_arrow_down,
              color: AppColors.textMuted,
              size: 18,
            ),
            style: AppTypography.mono(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
            items: List.generate(24, (i) => i).map((h) {
              final hStr = h.toString().padLeft(2, '0');
              return DropdownMenuItem<int>(value: h, child: Text('$hStr:00'));
            }).toList(),
            onChanged: (val) {
              if (val != null) {
                onChanged(val, 0);
              }
            },
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        final prefs = viewModel.notificationPreferences;

        return Scaffold(
          backgroundColor: AppColors.background,
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Back ← Settings
                  InkWell(
                    key: const Key('notifications-back-settings'),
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

                  // Header
                  Text(
                    'NOTIFICATIONS',
                    style: AppTypography.display(fontSize: 44, height: 0.95),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Choose which alerts you want when notifications arrive.',
                    style: AppTypography.body(
                      fontSize: 14,
                      color: AppColors.textMuted,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Delivery is not wired up yet; preferences are stored locally
                  Text(
                    'Delivery comes in a later version. Your choices are saved on this phone and will apply then.',
                    key: const Key('notifications-delivery-note'),
                    style: AppTypography.body(
                      fontSize: 12.5,
                      color: AppColors.textMuted,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 20),

                  // 4 Switches Card Header
                  Text(
                    'NOTIFICATION PREFERENCES',
                    style: AppTypography.mono(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(height: 8),

                  // 4 Switches Container
                  Container(
                    decoration: BoxDecoration(
                      color: AppColors.surface1,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      children: [
                        _buildSwitchRow(
                          key: 'switch-new-ai-plan',
                          title: 'New AI plan received',
                          subtitle: 'Alert when AI writes a new workout block',
                          value: prefs.newAiPlan,
                          onChanged: (v) =>
                              viewModel.toggleNotificationPref(newAiPlan: v),
                        ),
                        const Divider(color: AppColors.borderLight, height: 1),
                        _buildSwitchRow(
                          key: 'switch-plan-edited-summary',
                          title: 'Plan edited summary',
                          subtitle: 'Summary sent 2 min after last chat change',
                          value: prefs.planEditedSummary,
                          onChanged: (v) => viewModel.toggleNotificationPref(
                            planEditedSummary: v,
                          ),
                        ),
                        const Divider(color: AppColors.borderLight, height: 1),
                        _buildSwitchRow(
                          key: 'switch-time-to-progress',
                          title: 'Time to progress alerts',
                          subtitle: '07:00 reminder on session day (3-5% step)',
                          value: prefs.timeToProgress,
                          onChanged: (v) => viewModel.toggleNotificationPref(
                            timeToProgress: v,
                          ),
                        ),
                        const Divider(color: AppColors.borderLight, height: 1),
                        _buildSwitchRow(
                          key: 'switch-rest-timer',
                          title: 'Rest timer completion',
                          subtitle: 'Vibration & alert banner when countdown hits target',
                          value: prefs.restTimerCompletion,
                          onChanged: (v) => viewModel.toggleNotificationPref(
                            restTimerCompletion: v,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Quiet Hours Section Header
                  Text(
                    'QUIET HOURS',
                    style: AppTypography.mono(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Quiet hours card
                  Container(
                    decoration: BoxDecoration(
                      color: AppColors.surface1,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      children: [
                        _buildSwitchRow(
                          key: 'switch-quiet-hours',
                          title: 'Quiet hours enabled',
                          subtitle: 'Hold AI & progress alerts until morning (rest timer exempt)',
                          value: prefs.quietHoursEnabled,
                          onChanged: (v) => viewModel.toggleNotificationPref(
                            quietHoursEnabled: v,
                          ),
                        ),
                        if (prefs.quietHoursEnabled) ...[
                          const Divider(
                            color: AppColors.borderLight,
                            height: 1,
                          ),
                          InkWell(
                            key: const Key('quiet-hours-schedule-row'),
                            onTap: () => _showQuietHoursPicker(context),
                            borderRadius: const BorderRadius.vertical(
                              bottom: Radius.circular(16),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 15,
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
                                        'Schedule',
                                        style: AppTypography.body(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Default 22:00 to 07:00',
                                        style: AppTypography.mono(
                                          fontSize: 11,
                                          color: AppColors.textMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                  Row(
                                    children: [
                                      Text(
                                        prefs.quietHoursRangeDisplay,
                                        style: AppTypography.mono(
                                          fontSize: 13,
                                          color: AppColors.primaryLime,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      const Text(
                                        '›',
                                        style: TextStyle(
                                          color: AppColors.textSubtle,
                                          fontSize: 18,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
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

  Widget _buildSwitchRow({
    required String key,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTypography.body(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: AppTypography.body(
                    fontSize: 12,
                    color: AppColors.textMuted,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          GestureDetector(
            key: Key(key),
            onTap: () => onChanged(!value),
            child: Container(
              width: 44,
              height: 26,
              decoration: BoxDecoration(
                color: value ? AppColors.primaryLime : AppColors.surface3,
                borderRadius: BorderRadius.circular(13),
              ),
              child: AnimatedAlign(
                duration: const Duration(milliseconds: 150),
                alignment: value ? Alignment.centerRight : Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color: value ? AppColors.textDark : AppColors.textMuted,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
