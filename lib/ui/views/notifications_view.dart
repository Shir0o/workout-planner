import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../view_models/workout_view_model.dart';

class NotificationsView extends StatelessWidget {
  final WorkoutViewModel viewModel;

  const NotificationsView({super.key, required this.viewModel});

  void _showPermissionSimulationDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: AppColors.surface1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: AppColors.borderMedium),
          ),
          title: Text(
            '"Workout Planner" Would Like to Send You Notifications',
            textAlign: TextAlign.center,
            style: AppTypography.body(
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
          content: Text(
            'Notify when AI modifies plan, when it\'s time to progress, and countdown rest intervals on the lock screen.',
            textAlign: TextAlign.center,
            style: AppTypography.body(
              fontSize: 13,
              color: AppColors.textMuted,
              height: 1.4,
            ),
          ),
          actionsAlignment: MainAxisAlignment.spaceEvenly,
          actions: [
            TextButton(
              key: const Key('notif-perm-dont-allow-btn'),
              onPressed: () {
                viewModel.requestNotificationPermission(granted: false);
                Navigator.of(ctx).pop();
              },
              child: Text(
                'Don\'t Allow',
                style: AppTypography.mono(
                  fontSize: 13,
                  color: AppColors.textMuted,
                ),
              ),
            ),
            TextButton(
              key: const Key('notif-perm-allow-btn'),
              onPressed: () {
                viewModel.requestNotificationPermission(granted: true);
                Navigator.of(ctx).pop();
              },
              child: Text(
                'Allow',
                style: AppTypography.mono(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primaryLime,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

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
              return DropdownMenuItem<int>(
                value: h,
                child: Text('$hStr:00'),
              );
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

  void _showLockScreenPreview(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => LockScreenPreviewSheet(viewModel: viewModel),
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
                    'Push alerts keep plans updated and guide rest between heavy sets.',
                    style: AppTypography.body(
                      fontSize: 14,
                      color: AppColors.textMuted,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 20),

                  // System Permission banner / test simulator
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.surface1,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'SYSTEM PERMISSION',
                                style: AppTypography.mono(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textMuted,
                                  letterSpacing: 0.6,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                viewModel.notificationPermissionGranted
                                    ? 'Allowed · Active'
                                    : 'Not enabled yet',
                                style: AppTypography.body(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: viewModel.notificationPermissionGranted
                                      ? AppColors.primaryLime
                                      : AppColors.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        InkWell(
                          key: const Key('simulate-permission-btn'),
                          onTap: () => _showPermissionSimulationDialog(context),
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.surface2,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              viewModel.notificationPermissionGranted
                                  ? 'Test again'
                                  : 'Enable ›',
                              style: AppTypography.mono(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppColors.primaryLime,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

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
                          subtitle:
                              'Hold AI & progress alerts until morning (rest timer exempt)',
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
                  const SizedBox(height: 28),

                  // Lock Screen Preview CTA
                  InkWell(
                    key: const Key('preview-lock-screen-btn'),
                    onTap: () => _showLockScreenPreview(context),
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.surface1,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.borderMedium),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: AppColors.surface2,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            alignment: Alignment.center,
                            child: const Icon(
                              Icons.phone_iphone,
                              color: AppColors.primaryLime,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Lock Screen Preview',
                                  style: AppTypography.body(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Live Activity & Dynamic Island mock preview',
                                  style: AppTypography.mono(
                                    fontSize: 11,
                                    color: AppColors.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Text(
                            '›',
                            style: TextStyle(
                              color: AppColors.textSubtle,
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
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

/// Turn 11a / 11b: Lock Screen Preview Sheet & Simulated iOS Live Activity / Dynamic Island card
class LockScreenPreviewSheet extends StatelessWidget {
  final WorkoutViewModel viewModel;

  const LockScreenPreviewSheet({super.key, required this.viewModel});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFF10110E),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 40),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Drag handle
          Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.surface3,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 18),

          Text(
            'LOCK SCREEN & LIVE ACTIVITY',
            style: AppTypography.mono(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
              color: AppColors.primaryLime,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'iOS Live Activity & Banner Preview',
            style: AppTypography.display(fontSize: 22, height: 1.0),
          ),
          const SizedBox(height: 20),

          // Simulated iPhone Dynamic Island
          Container(
            width: 210,
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: Colors.black,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFF222222), width: 1),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: AppColors.primaryLime,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Rest 02:45',
                      style: AppTypography.mono(
                        fontSize: 11,
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                Text(
                  '3:00',
                  style: AppTypography.mono(
                    fontSize: 11,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Simulated iOS Lock Screen Live Activity Card
          Container(
            key: const Key('lock-screen-live-activity-card'),
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xFF1E201B),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: const Color(0xFF2D3028), width: 1.5),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.4),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primaryLime,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'STR',
                            style: AppTypography.mono(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textDark,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Back Squat',
                          style: AppTypography.body(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      'Set 2 of 4',
                      style: AppTypography.mono(
                        fontSize: 12,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          '02:45',
                          style: AppTypography.display(
                            fontSize: 36,
                            height: 1.0,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '/ 03:00',
                          style: AppTypography.mono(
                            fontSize: 14,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surface3,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        'RESTING',
                        style: AppTypography.mono(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryLime,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                // Progress line
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: const LinearProgressIndicator(
                    value: 165 / 180,
                    backgroundColor: Color(0xFF2A2D24),
                    valueColor: AlwaysStoppedAnimation<Color>(
                      AppColors.primaryLime,
                    ),
                    minHeight: 5,
                  ),
                ),
                const SizedBox(height: 14),
                // Next set prompt
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF141512),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'NEXT',
                        style: AppTypography.mono(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textMuted,
                          letterSpacing: 0.6,
                        ),
                      ),
                      Text(
                        'Set 3: 100 kg × 4',
                        style: AppTypography.mono(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // Turn 11b: Rest Timer GO Alert banner simulation
          Container(
            key: const Key('rest-timer-go-alert-banner'),
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.aiCardBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.primaryLime, width: 1.2),
            ),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: const BoxDecoration(
                    color: AppColors.primaryLime,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.notifications_active,
                    size: 18,
                    color: AppColors.textDark,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'REST COMPLETE · READY TO GO',
                        style: AppTypography.mono(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryLime,
                          letterSpacing: 0.6,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '3:00 elapsed. Ready for Set 3 (100 kg × 4)',
                        style: AppTypography.body(
                          fontSize: 13,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Dismiss Button
          InkWell(
            key: const Key('dismiss-lock-screen-preview-btn'),
            onTap: () => Navigator.of(context).pop(),
            borderRadius: BorderRadius.circular(26),
            child: Container(
              height: 52,
              width: double.infinity,
              decoration: BoxDecoration(
                color: AppColors.surface2,
                borderRadius: BorderRadius.circular(26),
              ),
              alignment: Alignment.center,
              child: Text(
                'DONE',
                style: AppTypography.mono(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
