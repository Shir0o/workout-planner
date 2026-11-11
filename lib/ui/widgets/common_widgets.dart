import 'package:flutter/material.dart';

import '../../domain/models/models.dart';
import '../theme/app_theme.dart';

class ExerciseRoleBadge extends StatelessWidget {
  final ExerciseRole role;

  const ExerciseRoleBadge({super.key, required this.role});

  @override
  Widget build(BuildContext context) {
    Color bg;
    Color textColor;
    Border? border;

    switch (role) {
      case ExerciseRole.str:
        bg = AppColors.badgeStrBg;
        textColor = AppColors.badgeStrText;
        break;
      case ExerciseRole.hyp:
        bg = AppColors.badgeHypBg;
        textColor = AppColors.badgeHypText;
        break;
      case ExerciseRole.rot:
        bg = AppColors.badgeRotBg;
        textColor = AppColors.badgeRotText;
        break;
      case ExerciseRole.wu:
        bg = Colors.transparent;
        textColor = AppColors.textMuted;
        border = Border.all(color: AppColors.borderMedium);
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(4),
        border: border,
      ),
      child: Text(
        role.label,
        style: AppTypography.mono(
          fontSize: 9.5,
          fontWeight: FontWeight.w700,
          color: textColor,
        ),
      ),
    );
  }
}

class PillButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final Color backgroundColor;
  final Color textColor;
  final double height;
  final Border? border;

  const PillButton({
    super.key,
    required this.label,
    required this.onTap,
    this.backgroundColor = AppColors.primaryLime,
    this.textColor = AppColors.textDark,
    this.height = 72,
    this.border,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(height / 2),
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(height / 2),
          border: border,
        ),
        alignment: Alignment.center,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label.toUpperCase(),
              maxLines: 1,
              softWrap: false,
              style: AppTypography.display(
                fontSize: height >= 70 ? 20 : 16,
                fontWeight: FontWeight.w800,
                color: textColor,
                letterSpacing: 0.5,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
