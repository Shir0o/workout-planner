import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config/feature_flags.dart';
import '../theme/app_theme.dart';

typedef PrivacyPolicyLauncher = Future<bool> Function(Uri uri);

Future<bool> _launchExternal(Uri uri) async {
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

Uri? _httpsPolicyUri(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  final uri = Uri.tryParse(trimmed);
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
  return uri;
}

/// Launches the configured privacy policy URL in the browser when it is a
/// valid HTTPS URL. Otherwise, or if launching fails, shows the policy dialog.
Future<void> openPrivacyPolicy(
  BuildContext context, {
  String? url,
  PrivacyPolicyLauncher? launcher,
}) async {
  final target = (url ?? kPrivacyPolicyUrl).trim();
  final uri = _httpsPolicyUri(target);
  if (uri != null) {
    final opened = await (launcher ?? _launchExternal)(uri);
    if (opened) return;
  }
  if (!context.mounted) return;
  await showPrivacyPolicyDialog(context, url: target);
}

const String kNoticeAtCollectionSummary =
    'Forma keeps your plans and workout logs on this device. Connecting an AI, '
    'starting a trial, verifying or restoring a purchase, or creating a '
    'recovery code creates an anonymous account and syncs your plan and '
    'workout history to the Worker. No email, name, location, or third-party '
    'analytics. We do not sell or share personal information. You can revoke '
    'AI access, export your data, or delete your account at any time.';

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
  final String? policyUrl;
  final PrivacyPolicyLauncher? launcher;

  const NoticeAtCollection({
    super.key,
    this.linkKey = const Key('notice-privacy-policy-link'),
    this.compact = false,
    this.policyUrl,
    this.launcher,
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
            onTap: () =>
                openPrivacyPolicy(context, url: policyUrl, launcher: launcher),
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
Future<void> showPrivacyPolicyDialog(BuildContext context, {String? url}) {
  final policyUrl = (url ?? kPrivacyPolicyUrl).trim();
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
              policyUrl.isEmpty
                  ? 'The full privacy policy link is unavailable in this build. Please contact support before syncing or connecting an AI client.'
                  : policyUrl,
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
