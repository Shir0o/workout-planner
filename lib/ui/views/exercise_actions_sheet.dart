import 'package:flutter/material.dart';

import '../../domain/models/models.dart';
import '../theme/app_theme.dart';

enum ExerciseAction { progress, swap }

/// One tap on an exercise asks what to do with it. Before this, the tap opened
/// the swap sheet for most lifts, so the progression sheet was unreachable.
class ExerciseActionsSheet extends StatelessWidget {
  final Exercise exercise;

  const ExerciseActionsSheet({super.key, required this.exercise});

  static Future<ExerciseAction?> show(
    BuildContext context, {
    required Exercise exercise,
  }) {
    return showModalBottomSheet<ExerciseAction>(
      context: context,
      backgroundColor: AppColors.surface1,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => ExerciseActionsSheet(exercise: exercise),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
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
            const SizedBox(height: 16),
            Text(
              exercise.name.toUpperCase(),
              style: AppTypography.display(fontSize: 26, height: 1.0),
            ),
            const SizedBox(height: 4),
            Text(
              exercise.meta,
              style: AppTypography.mono(
                fontSize: 12,
                color: AppColors.textMuted,
              ),
            ),
            const SizedBox(height: 16),
            _action(
              context,
              key: const Key('exercise-action-progress'),
              title: 'Progress this lift',
              subtitle: 'Change the weight, add a rep, or add a set',
              color: AppColors.primaryLime,
              onTap: () => Navigator.pop(context, ExerciseAction.progress),
            ),
            const SizedBox(height: 8),
            _action(
              context,
              key: const Key('exercise-action-swap'),
              title: 'Swap exercise',
              subtitle: 'Replace it and keep the sets, load and rest',
              color: AppColors.textPrimary,
              onTap: () => Navigator.pop(context, ExerciseAction.swap),
            ),
            const SizedBox(height: 10),
            Center(
              child: TextButton(
                key: const Key('exercise-action-cancel'),
                onPressed: () => Navigator.pop(context),
                child: Text(
                  'Cancel',
                  style: AppTypography.mono(
                    fontSize: 12,
                    color: AppColors.textMuted,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _action(
    BuildContext context, {
    required Key key,
    required String title,
    required String subtitle,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: AppColors.surface2,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: AppTypography.body(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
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
