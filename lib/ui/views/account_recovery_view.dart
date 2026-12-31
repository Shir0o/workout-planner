import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../view_models/workout_view_model.dart';
import '../widgets/privacy_notice.dart';

/// Attaches a new phone to an existing account. Store restore needs an account
/// identity; until real sign-in lands this code is that identity.
class AccountRecoveryView extends StatefulWidget {
  final WorkoutViewModel viewModel;

  const AccountRecoveryView({super.key, required this.viewModel});

  @override
  State<AccountRecoveryView> createState() => _AccountRecoveryViewState();
}

class _AccountRecoveryViewState extends State<AccountRecoveryView> {
  final _controller = TextEditingController();
  String? _code;
  bool _busy = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _showCode() async {
    setState(() => _busy = true);
    try {
      final code = await widget.viewModel.createRecoveryCode();
      if (!mounted) return;
      setState(() => _code = code);
      if (code == null) _snack("Couldn't create a code — try again");
    } catch (e) {
      if (mounted) _snack("Couldn't create a code: $e");
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore() async {
    final code = _controller.text.trim();
    if (code.isEmpty) return;
    setState(() => _busy = true);
    try {
      final restored = await widget.viewModel.recoverAccount(code);
      if (!mounted) return;
      _snack(
        restored
            ? 'This phone is now on your account'
            : 'That code did not match an account',
      );
      if (restored) _controller.clear();
    } catch (e) {
      if (mounted) _snack("Couldn't restore: $e");
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.surface2,
        content: Text(
          text,
          style: AppTypography.mono(fontSize: 12, color: AppColors.textPrimary),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InkWell(
                key: const Key('recovery-back-settings'),
                onTap: () => Navigator.pop(context),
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
              Text(
                'MOVE TO A\nNEW PHONE',
                style: AppTypography.display(fontSize: 44, height: 0.95),
              ),
              const SizedBox(height: 10),
              Text(
                'Your logs and plans live on this phone. A recovery code attaches a new phone to the same account, so Pro and your AI connections come with you. Creating a code also creates an anonymous account if this phone does not have one yet, and syncs your plan and workout history to the Worker.',
                style: AppTypography.body(
                  fontSize: 14,
                  color: AppColors.textMuted,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 18),
              const NoticeAtCollection(
                key: Key('recovery-notice-at-collection'),
                linkKey: Key('recovery-privacy-policy-link'),
                compact: true,
              ),
              const SizedBox(height: 24),
              Text(
                'YOUR CODE',
                style: AppTypography.mono(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.6,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.surface1,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: _code == null
                    ? Text(
                        'Create a code, write it down, and keep it somewhere private.',
                        style: AppTypography.body(
                          fontSize: 13,
                          color: AppColors.textMuted,
                        ),
                      )
                    : SelectableText(
                        _code!,
                        key: const Key('recovery-code-text'),
                        style: AppTypography.mono(
                          fontSize: 13,
                          color: AppColors.primaryLime,
                        ),
                      ),
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                key: const Key('recovery-create-btn'),
                onPressed: _busy ? null : _showCode,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.surface2,
                  foregroundColor: AppColors.primaryLime,
                  minimumSize: const Size.fromHeight(52),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(26),
                  ),
                  elevation: 0,
                ),
                child: Text(
                  _code == null ? 'CREATE A CODE' : 'REPLACE MY CODE',
                  style: AppTypography.display(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Anyone with this code can open your account. Creating a new code stops the old one from working.',
                style: AppTypography.mono(
                  fontSize: 11,
                  color: AppColors.textSubtle,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 28),
              Text(
                'RESTORE THIS PHONE',
                style: AppTypography.mono(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.6,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                key: const Key('recovery-code-field'),
                controller: _controller,
                style: AppTypography.mono(fontSize: 13),
                decoration: InputDecoration(
                  hintText: 'wpr_…',
                  hintStyle: AppTypography.mono(
                    fontSize: 13,
                    color: AppColors.textSubtle,
                  ),
                  filled: true,
                  fillColor: AppColors.surface1,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                key: const Key('recovery-restore-btn'),
                onPressed: _busy ? null : _restore,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryLime,
                  foregroundColor: AppColors.textDark,
                  minimumSize: const Size.fromHeight(52),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(26),
                  ),
                  elevation: 0,
                ),
                child: Text(
                  'RESTORE',
                  style: AppTypography.display(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
