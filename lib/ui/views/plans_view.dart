import 'package:flutter/material.dart';

import '../../config/feature_flags.dart';
import '../theme/app_theme.dart';
import '../view_models/workout_view_model.dart';
import 'paywall_sheet.dart';
import 'share_to_ai_sheet.dart';
import 'workout_editor_view.dart';

class PlansView extends StatelessWidget {
  final WorkoutViewModel viewModel;

  /// Coach / paywall / subscription UI; off in the MVP (see feature_flags.dart).
  final bool businessFeatures;

  const PlansView({
    super.key,
    required this.viewModel,
    this.businessFeatures = kBusinessFeatures,
  });

  bool _blockedByActiveSession(BuildContext context) {
    if (!viewModel.hasActiveSession) return false;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Finish or discard your workout before changing plans.'),
      ),
    );
    return true;
  }

  Future<void> _startNewPlan(BuildContext context) async {
    if (_blockedByActiveSession(context)) return;
    if (businessFeatures &&
        !viewModel.hasActiveSubscription &&
        viewModel.otherPlans.isNotEmpty) {
      PaywallSheet.show(context, viewModel: viewModel);
      return;
    }
    final plan = viewModel.currentPlan;
    final hasExercises =
        plan != null && plan.workouts.any((w) => w.exercises.isNotEmpty);
    var name = 'My Plan';
    var weeks = '12';
    var source = 'Custom Plan';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: AppColors.surface1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Text(
            'NEW PLAN',
            style: AppTypography.display(fontSize: 20, height: 1.0),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (hasExercises) ...[
                  Text(
                    '${plan.name} moves to Other plans. You can switch back from there.',
                    style: AppTypography.body(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      height: 1.4,
                      color: AppColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                TextField(
                  key: const Key('plans-new-plan-name'),
                  autofocus: true,
                  controller: TextEditingController(text: name),
                  onChanged: (value) => name = value,
                  decoration: const InputDecoration(labelText: 'Name'),
                ),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('plans-new-plan-weeks'),
                  keyboardType: TextInputType.number,
                  controller: TextEditingController(text: weeks),
                  onChanged: (value) => weeks = value,
                  decoration: const InputDecoration(
                    labelText: 'Weeks',
                    helperText: '1 to 52',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('plans-new-plan-source'),
                  controller: TextEditingController(text: source),
                  onChanged: (value) => source = value,
                  decoration: const InputDecoration(
                    labelText: 'Source',
                    helperText: 'Book, coach, or "Custom Plan"',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              key: const Key('plans-new-plan-cancel-btn'),
              onPressed: () => Navigator.pop(context),
              child: Text(
                'Cancel',
                style: AppTypography.mono(
                  fontSize: 13,
                  color: AppColors.textMuted,
                ),
              ),
            ),
            TextButton(
              key: const Key('plans-new-plan-confirm-btn'),
              onPressed: () => Navigator.pop(context, true),
              child: Text(
                'Start plan',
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
    if (confirmed != true || !context.mounted) return;

    final parsedWeeks = int.tryParse(weeks.trim());
    viewModel.startNewPlan(
      name: name.trim().isEmpty ? null : name.trim(),
      totalWeeks: parsedWeeks != null && parsedWeeks >= 1 && parsedWeeks <= 52
          ? parsedWeeks
          : null,
      sourceCitation: source.trim().isEmpty ? null : source.trim(),
    );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.surface2,
        content: Text(
          'Started new blank plan',
          style: AppTypography.mono(fontSize: 12, color: AppColors.primaryLime),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        final currentPlan = viewModel.currentPlan;
        final otherPlans = viewModel.otherPlans;

        return Scaffold(
          backgroundColor: AppColors.background,
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Top row: ← Settings, + New plan
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      InkWell(
                        key: const Key('plans-back-settings'),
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
                      InkWell(
                        key: const Key('plans-new-plan-btn'),
                        onTap: () => _startNewPlan(context),
                        borderRadius: BorderRadius.circular(4),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Text(
                            '+ New plan',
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
                  const SizedBox(height: 12),

                  // Big header
                  Text(
                    'PLANS',
                    style: AppTypography.display(fontSize: 52, height: 0.95),
                  ),
                  const SizedBox(height: 18),

                  // ACTIVE header
                  Text(
                    'ACTIVE',
                    style: AppTypography.mono(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.6,
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Active Plan Card
                  if (currentPlan != null)
                    Container(
                      key: const Key('active-plan-card'),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.surface1,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Title & week
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Text(
                                currentPlan.name.toUpperCase(),
                                style: AppTypography.display(
                                  fontSize: 28,
                                  height: 1.0,
                                ),
                              ),
                              Text(
                                'wk ${viewModel.currentPlanWeek} / ${currentPlan.totalWeeks}',
                                style: AppTypography.mono(
                                  fontSize: 11,
                                  color: AppColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),

                          // Citation
                          Text(
                            currentPlan.sourceCitation,
                            style: AppTypography.mono(
                              fontSize: 11.5,
                              color: AppColors.textMuted,
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 12),

                          // Workouts list
                          Container(
                            decoration: const BoxDecoration(
                              border: Border(
                                top: BorderSide(color: AppColors.surface3),
                              ),
                            ),
                            child: Column(
                              children: currentPlan.workouts.map((w) {
                                final isLast =
                                    w.id == currentPlan.workouts.last.id;
                                return InkWell(
                                  key: Key('plan-workout-row-${w.id}'),
                                  onTap: () {
                                    if (_blockedByActiveSession(context)) {
                                      return;
                                    }
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (context) => WorkoutEditorView(
                                          viewModel: viewModel,
                                          workoutId: w.id,
                                        ),
                                      ),
                                    );
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                    ),
                                    decoration: BoxDecoration(
                                      border: isLast
                                          ? null
                                          : const Border(
                                              bottom: BorderSide(
                                                color: AppColors.surface3,
                                              ),
                                            ),
                                    ),
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          w.title,
                                          style: AppTypography.body(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        Text(
                                          '${w.exercises.length} exercises ›',
                                          style: AppTypography.mono(
                                            fontSize: 12,
                                            color: AppColors.textMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                          const SizedBox(height: 12),

                          // Actions: + Workout, Share to AI
                          Row(
                            children: [
                              Expanded(
                                child: InkWell(
                                  key: const Key('plan-add-workout-btn'),
                                  onTap: () {
                                    if (_blockedByActiveSession(context)) {
                                      return;
                                    }
                                    viewModel.createNewWorkoutInCurrentPlan();
                                  },
                                  borderRadius: BorderRadius.circular(22),
                                  child: Container(
                                    height: 44,
                                    decoration: BoxDecoration(
                                      color: AppColors.surface3,
                                      borderRadius: BorderRadius.circular(22),
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      '+ Workout',
                                      style: AppTypography.mono(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: InkWell(
                                  key: const Key('plan-share-to-ai-btn'),
                                  onTap: () {
                                    ShareToAiSheet.show(
                                      context,
                                      viewModel: viewModel,
                                    );
                                  },
                                  borderRadius: BorderRadius.circular(22),
                                  child: Container(
                                    height: 44,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF1C2310),
                                      borderRadius: BorderRadius.circular(22),
                                      border: Border.all(
                                        color: const Color(0xFF3A4A1C),
                                      ),
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      'Share to AI',
                                      style: AppTypography.mono(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.primaryLime,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                  if (otherPlans.isNotEmpty) ...[
                    const SizedBox(height: 22),

                    // OTHER PLANS header
                    Text(
                      'OTHER PLANS',
                      style: AppTypography.mono(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.6,
                      ),
                    ),
                    const SizedBox(height: 8),

                    // Other plans list
                    Container(
                      decoration: BoxDecoration(
                        color: AppColors.surface1,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        children: otherPlans.map((op) {
                          final isLast = op.id == otherPlans.last.id;
                          return InkWell(
                            key: Key('other-plan-row-${op.id}'),
                            onTap: () {
                              if (_blockedByActiveSession(context)) return;
                              viewModel.activatePlan(op);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  backgroundColor: AppColors.surface2,
                                  content: Text(
                                    'Activated ${op.name}',
                                    style: AppTypography.mono(
                                      fontSize: 12,
                                      color: AppColors.primaryLime,
                                    ),
                                  ),
                                ),
                              );
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 14,
                              ),
                              decoration: BoxDecoration(
                                border: isLast
                                    ? null
                                    : const Border(
                                        bottom: BorderSide(
                                          color: AppColors.surface3,
                                        ),
                                      ),
                              ),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          op.name,
                                          style: AppTypography.body(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          op.sourceCitation,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTypography.mono(
                                            fontSize: 11,
                                            color: AppColors.textMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 12),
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
                          );
                        }).toList(),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
