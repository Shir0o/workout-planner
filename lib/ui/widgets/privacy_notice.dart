import 'package:flutter/material.dart';

import '../../config/feature_flags.dart';
import '../theme/app_theme.dart';

const String kNoticeAtCollectionSummary =
    'Forma keeps your plans and workout logs on this device. If you connect '
    'an AI, an anonymous account is created and the Worker stores your plan '
    'and workout history so your AI can use them. No email, name, location, '
    'or third-party analytics. We do not sell or share personal information. '
    'You can revoke AI access, export your data, or delete your account at '
    'any time.';

Widget _noticeHeader() {
  return Text(
    'NOTICE AT COLLECTION',
    style: AppTypography.mono(
      fontSize: 10.5,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.6,
      color: AppColors.textMuted,
    ),
  );
}

/// Compact disclosure shown at the point where data collection begins.
class NoticeAtCollection extends StatelessWidget {
  final Key linkKey;
  final bool compact;

  const NoticeAtCollection({
    super.key,
    this.linkKey = const Key('notice-privacy-policy-link'),
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(compact ? 12 : 14),
      decoration: BoxDecoration(
        color: AppColors.surface1,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _noticeHeader(),
          const SizedBox(height: 6),
          Text(
            kNoticeAtCollectionSummary,
            style: AppTypography.mono(
              fontSize: compact ? 11 : 11.5,
              color: AppColors.textMuted,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 4),
          InkWell(
            key: linkKey,
            onTap: () => showPrivacyPolicyDialog(context),
            borderRadius: BorderRadius.circular(4),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                'Privacy policy ›',
                style: AppTypography.mono(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primaryLime,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Shared Privacy Policy / Notice at Collection dialog.
Future<void> showPrivacyPolicyDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: AppColors.surface1,
      title: Text('Privacy policy', style: AppTypography.display(fontSize: 22)),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _noticeHeader(),
            const SizedBox(height: 6),
            Text(
              kNoticeAtCollectionSummary,
              style: AppTypography.body(
                fontSize: 13,
                color: AppColors.textMuted,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 12),
            SelectableText(
              kPrivacyPolicyUrl.isEmpty
                  ? 'The policy URL is not configured in this build. Set PRIVACY_POLICY_URL when building.'
                  : kPrivacyPolicyUrl,
              key: const Key('privacy-policy-url'),
              style: AppTypography.mono(
                fontSize: 12,
                color: AppColors.textPrimary,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const Key('privacy-policy-close-btn'),
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: Text(
            'Close',
            style: AppTypography.mono(
              fontSize: 12,
              color: AppColors.primaryLime,
            ),
          ),
        ),
      ],
    ),
  );
}
