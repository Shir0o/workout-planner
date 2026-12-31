import 'package:flutter/material.dart';

import '../../config/pricing.dart';
import '../../domain/models/models.dart';
import '../theme/app_theme.dart';
import '../view_models/workout_view_model.dart';
import '../widgets/privacy_notice.dart';

enum PaywallStyle { sheet, table, stacked }

class PaywallSheet extends StatefulWidget {
  final WorkoutViewModel viewModel;
  final PaywallStyle initialStyle;

  const PaywallSheet({
    super.key,
    required this.viewModel,
    this.initialStyle = PaywallStyle.sheet,
  });

  static Future<void> show(
    BuildContext context, {
    required WorkoutViewModel viewModel,
    PaywallStyle style = PaywallStyle.sheet,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) =>
          PaywallSheet(viewModel: viewModel, initialStyle: style),
    );
  }

  @override
  State<PaywallSheet> createState() => _PaywallSheetState();
}

class _PaywallSheetState extends State<PaywallSheet> {
  late PaywallStyle _style;
  BillingCycle _selectedCycle = BillingCycle.yearly;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _style = widget.initialStyle;
    _selectedCycle = widget.viewModel.subscriptionInfo.billingCycle;
  }

  @override
  Widget build(BuildContext context) {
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
            const SizedBox(height: 12),

            // Style switcher toggle: 7b (Sheet) · 7a (Table) · 7c (Stacked)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    _buildStyleTab(
                      'Sheet',
                      PaywallStyle.sheet,
                      'paywall-tab-sheet',
                    ),
                    const SizedBox(width: 6),
                    _buildStyleTab(
                      'Table',
                      PaywallStyle.table,
                      'paywall-tab-table',
                    ),
                    const SizedBox(width: 6),
                    _buildStyleTab(
                      'Stacked',
                      PaywallStyle.stacked,
                      'paywall-tab-stacked',
                    ),
                  ],
                ),
                InkWell(
                  key: const Key('paywall-close-btn'),
                  onTap: () => Navigator.pop(context),
                  child: Padding(
                    padding: const EdgeInsets.all(4.0),
                    child: Text(
                      '✕',
                      style: AppTypography.mono(
                        fontSize: 14,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Content body based on style
            if (_style == PaywallStyle.sheet) ...[
              _buildSheetContent(),
            ] else if (_style == PaywallStyle.table) ...[
              _buildTableContent(),
            ] else ...[
              _buildStackedContent(),
            ],

            const SizedBox(height: 12),
            const NoticeAtCollection(
              key: Key('paywall-notice-at-collection'),
              linkKey: Key('paywall-privacy-policy-link'),
              compact: true,
            ),
            const SizedBox(height: 16),

            // Primary CTA: Start 7-day free trial
            ElevatedButton(
              key: const Key('paywall-start-trial-btn'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryLime,
                foregroundColor: AppColors.textDark,
                minimumSize: const Size.fromHeight(60),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(30),
                ),
                elevation: 0,
              ),
              onPressed: _busy ? null : _start,
              child: Text(
                _busy ? 'STARTING…' : 'START 7-DAY FREE TRIAL',
                style: AppTypography.display(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textDark,
                ),
              ),
            ),
            const SizedBox(height: 10),

            // Subtext + Restore purchases
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'Then ${Pricing.perPeriodLabel(_selectedCycle)} · cancel anytime · ',
                  style: AppTypography.mono(
                    fontSize: 11,
                    color: AppColors.textMuted,
                  ),
                ),
                InkWell(
                  key: const Key('paywall-restore-btn'),
                  onTap: _busy ? null : _restore,
                  child: Text(
                    'Restore',
                    style: AppTypography.mono(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ).copyWith(decoration: TextDecoration.underline),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Center(
              child: InkWell(
                key: const Key('paywall-not-now-btn'),
                onTap: () => Navigator.pop(context),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    'Not now',
                    style: AppTypography.body(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFFC9CAC1),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _start() async {
    setState(() => _busy = true);
    try {
      final outcome = await widget.viewModel.purchasePro(_selectedCycle);
      if (!mounted) return;
      if (outcome == PurchaseOutcome.cancelled) return;
      Navigator.pop(context);
      final message = switch (outcome) {
        PurchaseOutcome.purchased => "You're on Pro",
        PurchaseOutcome.trialStarted => 'Pro trial started · 7 days left',
        PurchaseOutcome.cancelled => 'Purchase cancelled',
        PurchaseOutcome.unavailable => 'Store is not available in this build',
      };
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.surface2,
          content: Text(
            message,
            style: AppTypography.mono(
              fontSize: 12,
              color: AppColors.primaryLime,
            ),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.surface2,
          content: Text(
            "Couldn't start: $e",
            style: AppTypography.mono(
              fontSize: 12,
              color: AppColors.coachingAmber,
            ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore() async {
    setState(() => _busy = true);
    try {
      final restored = await widget.viewModel.restoreFromStore();
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.surface2,
          content: Text(
            restored
                ? 'Purchases restored'
                : 'No purchase found for this account',
            style: AppTypography.mono(
              fontSize: 12,
              color: restored ? AppColors.primaryLime : AppColors.textMuted,
            ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _buildStyleTab(String label, PaywallStyle style, String keyName) {
    final isSelected = _style == style;
    return InkWell(
      key: Key(keyName),
      onTap: () => setState(() => _style = style),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.textPrimary : AppColors.surface2,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: AppTypography.mono(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: isSelected ? AppColors.textDark : AppColors.textMuted,
          ),
        ),
      ),
    );
  }

  // Turn 7b: Sheet over Connect AI (2 columns: Free · now vs Pro adds)
  Widget _buildSheetContent() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'READ IS FREE · WRITE IS PRO',
          style: AppTypography.mono(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: AppColors.primaryLime,
            letterSpacing: 0.6,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'CONNECT YOUR AI',
          style: AppTypography.display(fontSize: 38, height: 0.95),
        ),
        const SizedBox(height: 14),

        // Two columns
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surface2,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'FREE · NOW',
                      style: AppTypography.mono(
                        fontSize: 10.5,
                        color: AppColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Log sets\nRest timer\nProgress\n1 plan, edit by hand\nAI reads your logs',
                      style: AppTypography.body(
                        fontSize: 13,
                        height: 1.45,
                        color: const Color(0xFFC9CAC1),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surface2,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.primaryLime, width: 1.5),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'PRO ADDS',
                      style: AppTypography.mono(
                        fontSize: 10.5,
                        color: AppColors.primaryLime,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'AI writes plans\nAI edits + Undo\nShare to AI\nUnlimited plans',
                      style: AppTypography.body(
                        fontSize: 13,
                        height: 1.45,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Billing Selector
        _buildBillingPlanCards(),
      ],
    );
  }

  // Turn 7a: Full comparison table
  Widget _buildTableContent() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'LET YOUR AI\nBUILD THE PLAN',
          style: AppTypography.display(fontSize: 36, height: 0.95),
        ),
        const SizedBox(height: 8),
        Text(
          'Connect Claude, Gemini, ChatGPT or any MCP client. Logging stays free forever.',
          style: AppTypography.body(
            fontSize: 13,
            color: AppColors.textMuted,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 14),

        // Table container
        Container(
          decoration: BoxDecoration(
            color: AppColors.surface2,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            children: [
              _buildTableRow(
                title: '',
                freeVal: 'Free',
                proVal: 'Pro',
                isHeader: true,
              ),
              _buildTableRow(
                title: 'Logger, rest timer, progress',
                freeVal: '✓',
                proVal: '✓',
              ),
              _buildTableRow(title: 'Data export', freeVal: '✓', proVal: '✓'),
              _buildTableRow(title: 'Plans', freeVal: '1', proVal: '∞'),
              _buildTableRow(
                title: 'Connect AI (reads logs)',
                freeVal: '✓',
                proVal: '✓',
              ),
              _buildTableRow(
                title: 'AI creates & edits plans',
                freeVal: '—',
                proVal: '✓',
              ),
              _buildTableRow(
                title: 'Share to AI',
                freeVal: '—',
                proVal: '✓',
                isLast: true,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Billing Selector
        _buildBillingPlanCards(),
      ],
    );
  }

  Widget _buildTableRow({
    required String title,
    required String freeVal,
    required String proVal,
    bool isHeader = false,
    bool isLast = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        border: isLast
            ? null
            : const Border(bottom: BorderSide(color: AppColors.borderLight)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: isHeader
                  ? AppTypography.mono(
                      fontSize: 10.5,
                      color: AppColors.textMuted,
                    )
                  : AppTypography.body(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
            ),
          ),
          SizedBox(
            width: 52,
            child: Text(
              freeVal,
              textAlign: TextAlign.center,
              style: AppTypography.mono(
                fontSize: 12,
                color: freeVal == '—'
                    ? AppColors.textSubtle
                    : const Color(0xFFC9CAC1),
              ),
            ),
          ),
          SizedBox(
            width: 52,
            child: Text(
              proVal,
              textAlign: TextAlign.center,
              style: AppTypography.mono(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.primaryLime,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Turn 7c: Stacked plan cards
  Widget _buildStackedContent() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'PICK A PLAN',
          style: AppTypography.display(fontSize: 38, height: 0.95),
        ),
        const SizedBox(height: 12),

        // Pro Card (On Top)
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surface2,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.primaryLime, width: 2),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'PRO',
                    style: AppTypography.display(
                      fontSize: 26,
                      color: AppColors.primaryLime,
                    ),
                  ),
                  Text(
                    Pricing.perPeriodLabel(_selectedCycle),
                    style: AppTypography.display(fontSize: 24),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _buildBullet('Everything in Free'),
              _buildBullet('Connect any MCP AI'),
              _buildBullet('AI creates & edits plans, with Undo'),
              _buildBullet('AI reads your logs to adjust'),
              _buildBullet('Unlimited plans'),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // Free Card (Current)
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surface2,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('FREE', style: AppTypography.display(fontSize: 24)),
                  Text(
                    'Current',
                    style: AppTypography.mono(
                      fontSize: 12,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _buildBullet('Logger, timer, progress, calendar', isPro: false),
              _buildBullet('1 plan, edit by hand', isPro: false),
              _buildBullet('AI reads your logs', isPro: false),
              _buildBullet('Export your data', isPro: false),
            ],
          ),
        ),
        const SizedBox(height: 14),

        _buildBillingPlanCards(),
      ],
    );
  }

  Widget _buildBullet(String text, {bool isPro = true}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Text(
            '✓ ',
            style: TextStyle(
              color: isPro ? AppColors.primaryLime : const Color(0xFFC9CAC1),
              fontWeight: FontWeight.bold,
            ),
          ),
          Expanded(
            child: Text(
              text,
              style: AppTypography.body(
                fontSize: 13,
                fontWeight: isPro ? FontWeight.w600 : FontWeight.w500,
                color: isPro ? AppColors.textPrimary : const Color(0xFFC9CAC1),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBillingPlanCards() {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface2,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          InkWell(
            key: const Key('paywall-select-yearly'),
            onTap: () => setState(() => _selectedCycle = BillingCycle.yearly),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: _selectedCycle == BillingCycle.yearly
                            ? AppColors.primaryLime
                            : AppColors.borderMedium,
                        width: _selectedCycle == BillingCycle.yearly ? 5 : 1.5,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Row(
                      children: [
                        Text(
                          'Yearly',
                          style: AppTypography.body(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primaryLime,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            Pricing.yearlyDiscountLabel,
                            style: AppTypography.mono(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textDark,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    Pricing.priceLabel(BillingCycle.yearly),
                    style: AppTypography.mono(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '\$2.50/mo',
                    style: AppTypography.mono(
                      fontSize: 11,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const Divider(color: AppColors.borderLight, height: 1),
          InkWell(
            key: const Key('paywall-select-monthly'),
            onTap: () => setState(() => _selectedCycle = BillingCycle.monthly),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: _selectedCycle == BillingCycle.monthly
                            ? AppColors.primaryLime
                            : AppColors.borderMedium,
                        width: _selectedCycle == BillingCycle.monthly ? 5 : 1.5,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Monthly',
                      style: AppTypography.body(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    Pricing.priceLabel(BillingCycle.monthly),
                    style: AppTypography.mono(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '/mo',
                    style: AppTypography.mono(
                      fontSize: 11,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
