import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../config/feature_flags.dart';
import '../../domain/models/models.dart';
import '../theme/app_theme.dart';
import '../view_models/workout_view_model.dart';
import '../widgets/privacy_notice.dart';
import 'paywall_sheet.dart';

class ConnectAiView extends StatefulWidget {
  final WorkoutViewModel viewModel;

  /// Coach / paywall / subscription UI; off in the MVP (see feature_flags.dart).
  final bool businessFeatures;

  const ConnectAiView({
    super.key,
    required this.viewModel,
    this.businessFeatures = kBusinessFeatures,
  });

  @override
  State<ConnectAiView> createState() => _ConnectAiViewState();
}

class _ConnectAiViewState extends State<ConnectAiView> {
  static const Duration _clipboardAutoClearDelay = Duration(seconds: 60);

  bool _busy = false;
  Timer? _clipboardClearTimer;

  WorkoutViewModel get viewModel => widget.viewModel;

  @override
  void initState() {
    super.initState();
    viewModel.refreshConnectedAis();
  }

  @override
  void dispose() {
    _clipboardClearTimer?.cancel();
    // The full URL is shown once; leaving the screen hides it.
    viewModel.clearNewMcpUrl(notify: false);
    super.dispose();
  }

  void _copyWithAutoClear(String text) {
    Clipboard.setData(ClipboardData(text: text));
    _clipboardClearTimer?.cancel();
    _clipboardClearTimer = Timer(
      _clipboardAutoClearDelay,
      () => _clearClipboardIfUnchanged(text),
    );
    _snack(
      'Server URL copied (clears in ${_clipboardAutoClearDelay.inSeconds}s)',
    );
  }

  Future<void> _clearClipboardIfUnchanged(String copied) async {
    try {
      final current = await Clipboard.getData(Clipboard.kTextPlain);
      if (current?.text == copied) {
        await Clipboard.setData(const ClipboardData(text: ''));
      }
    } catch (_) {
      // Best-effort: some platforms block reading the clipboard.
    }
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text), duration: const Duration(seconds: 2)),
    );
  }

  Future<void> _connect() async {
    final choice = await showModalBottomSheet<_ConnectChoice>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface1,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _ConnectAiSheet(canWriteAllowed: viewModel.canEditPlans),
    );
    if (choice == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await viewModel.connectAi(
        clientName: choice.name,
        canWrite: choice.canWrite && viewModel.canEditPlans,
      );
    } catch (e) {
      _snack("Couldn't connect: $e");
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _run(Future<void> Function() action, String failure) async {
    try {
      await action();
    } catch (e) {
      _snack('$failure: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        final connectedAis = viewModel.connectedAis;
        final isCoach =
            widget.businessFeatures &&
            viewModel.subscriptionTier == SubscriptionTier.coach;

        return Scaffold(
          backgroundColor: AppColors.background,
          body: SafeArea(
            child: Stack(
              children: [
                Positioned.fill(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 110),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Header: ← Settings
                        InkWell(
                          key: const Key('connect-ai-back-settings'),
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

                        // Title
                        Text(
                          isCoach ? 'COACH MCP' : 'CONNECT AI',
                          style: AppTypography.display(
                            fontSize: 44,
                            height: 0.95,
                          ),
                        ),
                        const SizedBox(height: 8),

                        // Description
                        Text(
                          isCoach
                              ? 'Your Coach MCP endpoint covers your own workouts plus all ${viewModel.coachClients.length} clients in your roster. Claude or ChatGPT can read logs and propose adjustments across your entire client base.'
                              : 'Add this as a custom connector (MCP) in your AI app. Works with Claude, ChatGPT, Gemini and any MCP client.',
                          style: AppTypography.body(
                            fontSize: 14,
                            fontWeight: FontWeight.w400,
                            color: const Color(0xFFA8A99F),
                            height: 1.45,
                          ),
                        ),
                        if (widget.businessFeatures &&
                            !viewModel.canEditPlans) ...[
                          const SizedBox(height: 14),
                          Container(
                            key: const Key('connect-ai-free-banner'),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppColors.surface1,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'READ-ONLY ON FREE',
                                  style: AppTypography.mono(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 0.6,
                                    color: AppColors.primaryLime,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Your AI can read your plan and logs. When it tries to edit, the change is saved on Today and waits for Pro.',
                                  style: AppTypography.body(
                                    fontSize: 13,
                                    color: AppColors.textMuted,
                                    height: 1.4,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                InkWell(
                                  key: const Key('connect-ai-upgrade-btn'),
                                  onTap: () => PaywallSheet.show(
                                    context,
                                    viewModel: viewModel,
                                  ),
                                  child: Text(
                                    'Unlock edits ›',
                                    style: AppTypography.mono(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.primaryLime,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 14),
                        const NoticeAtCollection(
                          key: Key('connect-ai-notice-at-collection'),
                          linkKey: Key('connect-ai-privacy-policy-link'),
                          compact: true,
                        ),
                        const SizedBox(height: 18),

                        if (isCoach)
                          ...(viewModel.mcpEndpoint.isNotEmpty
                              ? _buildUrlBox(
                                  label: 'SERVER URL',
                                  shown: viewModel.mcpEndpoint,
                                  copied: viewModel.mcpEndpoint,
                                )
                              : [_buildServerNotConfigured()])
                        else if (!viewModel.hasAccount &&
                            !viewModel.isServerConfigured)
                          _buildServerNotConfigured()
                        else ...[
                          if (viewModel.mcpServerUrl.isNotEmpty)
                            ..._buildNewUrl()
                          else if (viewModel.hasAccount &&
                              viewModel.mcpTokenMasked.isNotEmpty) ...[
                            Text(
                              'LATEST URL',
                              style: AppTypography.mono(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.6,
                              ),
                            ),
                            const SizedBox(height: 8),
                            _box(
                              Text(
                                viewModel.mcpTokenMasked,
                                key: const Key('connect-ai-masked-url'),
                                style: AppTypography.mono(
                                  fontSize: 13,
                                  color: AppColors.textSubtle,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(height: 14),
                          ],
                          if (viewModel.hasAccount)
                            _buildAddButton()
                          else
                            _buildConnectCard(),
                        ],
                        const SizedBox(height: 24),

                        // Connected AIs List Header
                        Text(
                          'CONNECTED · ${connectedAis.length}',
                          style: AppTypography.mono(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.6,
                          ),
                        ),
                        const SizedBox(height: 8),

                        // Connected AI Cards
                        if (connectedAis.isEmpty)
                          Container(
                            key: const Key('connect-ai-empty-state'),
                            width: double.infinity,
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppColors.surface1,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Text(
                              'No AI connected yet.',
                              style: AppTypography.body(
                                fontSize: 14,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ),
                        Column(
                          children: connectedAis.map(_buildAiCard).toList(),
                        ),
                      ],
                    ),
                  ),
                ),

                // Bottom pill CTA: Setup guide per app
                Positioned(
                  left: 20,
                  right: 20,
                  bottom: 30,
                  child: Container(
                    height: 58,
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      borderRadius: BorderRadius.circular(29),
                      border: Border.all(
                        color: AppColors.borderMedium,
                        width: 1.5,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      'SETUP GUIDE PER APP',
                      style: AppTypography.display(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _box(Widget child, {Widget? trailing}) {
    return Container(
      height: 52,
      padding: const EdgeInsets.only(left: 14, right: 6),
      decoration: BoxDecoration(
        color: AppColors.surface1,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Expanded(child: child),
          ?trailing,
        ],
      ),
    );
  }

  List<Widget> _buildUrlBox({
    required String label,
    required String shown,
    required String copied,
  }) {
    return [
      Text(
        label,
        style: AppTypography.mono(
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.6,
        ),
      ),
      const SizedBox(height: 8),
      _box(
        Text(
          shown,
          key: const Key('connect-ai-server-url'),
          style: AppTypography.mono(
            fontSize: 13,
            color: const Color(0xFFE4E5DC),
          ),
          overflow: TextOverflow.ellipsis,
        ),
        trailing: InkWell(
          key: const Key('copy-server-url-btn'),
          onTap: () => _copyWithAutoClear(copied),
          borderRadius: BorderRadius.circular(10),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.primaryLime,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              'Copy',
              style: AppTypography.mono(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.textDark,
              ),
            ),
          ),
        ),
      ),
    ];
  }

  List<Widget> _buildNewUrl() {
    final url = viewModel.mcpServerUrl;
    return [
      ..._buildUrlBox(
        label: 'YOUR MCP URL · SHOWN ONCE',
        shown: url,
        copied: url,
      ),
      const SizedBox(height: 8),
      Text(
        "Paste this into your AI's custom connector / MCP settings. Anyone with this URL can use the access you granted, so keep it private.",
        key: const Key('connect-ai-url-hint'),
        style: AppTypography.mono(
          fontSize: 11.5,
          color: AppColors.textMuted,
          height: 1.45,
        ),
      ),
      const SizedBox(height: 10),
      InkWell(
        key: const Key('connect-ai-url-done-btn'),
        onTap: () => viewModel.clearNewMcpUrl(),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Text(
            'Done, I saved it',
            style: AppTypography.mono(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.primaryLime,
            ).copyWith(decoration: TextDecoration.underline),
          ),
        ),
      ),
      const SizedBox(height: 14),
    ];
  }

  Widget _buildServerNotConfigured() {
    return Container(
      key: const Key('connect-ai-server-not-configured'),
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface1,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.cloud_off, color: AppColors.textMuted, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Server not configured',
                  style: AppTypography.body(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'This build has no sync server, so AI connections are off. Everything else works offline.',
                  style: AppTypography.mono(
                    fontSize: 12,
                    color: AppColors.textMuted,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buttonLabel(String text, {required Color color}) {
    if (_busy) {
      return SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(strokeWidth: 2, color: color),
      );
    }
    return Text(
      text,
      style: AppTypography.display(
        fontSize: 16,
        fontWeight: FontWeight.w800,
        color: color,
        letterSpacing: 0.5,
      ),
    );
  }

  Widget _buildConnectCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface1,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Connect your AI to get a private server URL. No email or sign-in needed.',
            style: AppTypography.body(
              fontSize: 14,
              color: const Color(0xFFE4E5DC),
              height: 1.45,
            ),
          ),
          const SizedBox(height: 14),
          InkWell(
            key: const Key('connect-ai-connect-btn'),
            onTap: _busy ? null : _connect,
            borderRadius: BorderRadius.circular(29),
            child: Container(
              height: 52,
              width: double.infinity,
              decoration: BoxDecoration(
                color: AppColors.primaryLime,
                borderRadius: BorderRadius.circular(29),
              ),
              alignment: Alignment.center,
              child: _buttonLabel('CONNECT', color: AppColors.textDark),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAddButton() {
    return InkWell(
      key: const Key('connect-ai-add-btn'),
      onTap: _busy ? null : _connect,
      borderRadius: BorderRadius.circular(29),
      child: Container(
        height: 52,
        width: double.infinity,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(29),
          border: Border.all(color: AppColors.primaryLime, width: 1.5),
        ),
        alignment: Alignment.center,
        child: _buttonLabel(
          '+ CONNECT ANOTHER AI',
          color: AppColors.primaryLime,
        ),
      ),
    );
  }

  Widget _scopeBadge(String label, bool on) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: on ? AppColors.primaryLime : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        border: on ? null : Border.all(color: AppColors.borderMedium),
      ),
      child: Text(
        on ? '$label ✓' : label,
        style: AppTypography.mono(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: on ? AppColors.textDark : AppColors.textMuted,
        ),
      ),
    );
  }

  Widget _buildAiCard(ConnectedAi ai) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surface1,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Flexible(
                  child: Text(
                    ai.name,
                    style: AppTypography.body(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  'last used ${ai.lastUsed}',
                  style: AppTypography.mono(
                    fontSize: 11,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                // Read is part of every token; revoke to remove access
                KeyedSubtree(
                  key: Key('ai-${ai.id}-read-toggle'),
                  child: _scopeBadge('Read', ai.canRead),
                ),
                const SizedBox(width: 6),
                InkWell(
                  key: Key('ai-${ai.id}-write-toggle'),
                  onTap: () => _run(
                    () => viewModel.toggleAiPermission(
                      aiId: ai.id,
                      isRead: false,
                    ),
                    "Couldn't change access",
                  ),
                  borderRadius: BorderRadius.circular(10),
                  child: _scopeBadge('Write', ai.canWrite),
                ),
                const Spacer(),
                InkWell(
                  key: Key('ai-${ai.id}-revoke-btn'),
                  onTap: () =>
                      _run(() => viewModel.revokeAi(ai.id), "Couldn't revoke"),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 6,
                    ),
                    child: Text(
                      'Revoke',
                      style: AppTypography.mono(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFFE57A5A),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ConnectChoice {
  final String name;
  final bool canWrite;
  const _ConnectChoice(this.name, this.canWrite);
}

/// Picks the AI's display name and access level before creating a token.
class _ConnectAiSheet extends StatefulWidget {
  final bool canWriteAllowed;

  const _ConnectAiSheet({required this.canWriteAllowed});

  @override
  State<_ConnectAiSheet> createState() => _ConnectAiSheetState();
}

class _ConnectAiSheetState extends State<_ConnectAiSheet> {
  static const _names = ['Claude', 'ChatGPT', 'Gemini', 'Other'];

  String _name = 'Claude';
  bool _canWrite = false;
  final _otherController = TextEditingController();

  @override
  void dispose() {
    _otherController.dispose();
    super.dispose();
  }

  String get _resolvedName =>
      _name == 'Other' ? _otherController.text.trim() : _name;

  Widget _chip({
    required Key key,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? AppColors.primaryLime : AppColors.surface2,
          borderRadius: BorderRadius.circular(12),
          border: selected ? null : Border.all(color: AppColors.borderMedium),
        ),
        child: Text(
          label,
          style: AppTypography.mono(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: selected ? AppColors.textDark : AppColors.textPrimary,
          ),
        ),
      ),
    );
  }

  Widget _label(String text) => Text(
    text,
    style: AppTypography.mono(
      fontSize: 10.5,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.6,
      color: AppColors.textMuted,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final canCreate = _resolvedName.isNotEmpty;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        20 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('CONNECT AN AI', style: AppTypography.display(fontSize: 28)),
            const SizedBox(height: 16),
            _label('WHICH AI'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _names
                  .map(
                    (n) => _chip(
                      key: Key('connect-ai-name-${n.toLowerCase()}'),
                      label: n,
                      selected: _name == n,
                      onTap: () => setState(() => _name = n),
                    ),
                  )
                  .toList(),
            ),
            if (_name == 'Other') ...[
              const SizedBox(height: 10),
              TextField(
                key: const Key('connect-ai-name-other-field'),
                controller: _otherController,
                autofocus: true,
                maxLength: 60,
                onChanged: (_) => setState(() {}),
                style: AppTypography.body(fontSize: 15),
                decoration: InputDecoration(
                  hintText: 'Name, e.g. Le Chat',
                  counterText: '',
                  filled: true,
                  fillColor: AppColors.surface2,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 18),
            _label('ACCESS'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                _chip(
                  key: const Key('connect-ai-access-read'),
                  label: 'Read only',
                  selected: !_canWrite,
                  onTap: () => setState(() => _canWrite = false),
                ),
                if (widget.canWriteAllowed)
                  _chip(
                    key: const Key('connect-ai-access-readwrite'),
                    label: 'Read & write',
                    selected: _canWrite,
                    onTap: () => setState(() => _canWrite = true),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              _canWrite
                  ? 'Can read your plan and history and edit your plan. Every edit shows up here with Undo.'
                  : 'Can read your plan and history. It cannot change anything.',
              style: AppTypography.mono(
                fontSize: 11.5,
                color: AppColors.textMuted,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 16),
            const NoticeAtCollection(
              key: Key('connect-ai-sheet-notice-at-collection'),
              linkKey: Key('connect-ai-sheet-privacy-policy-link'),
              compact: true,
            ),
            const SizedBox(height: 16),
            InkWell(
              key: const Key('connect-ai-create-btn'),
              onTap: canCreate
                  ? () => Navigator.of(context).pop(
                      _ConnectChoice(
                        _resolvedName,
                        widget.canWriteAllowed && _canWrite,
                      ),
                    )
                  : null,
              borderRadius: BorderRadius.circular(29),
              child: Container(
                height: 52,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: canCreate
                      ? AppColors.primaryLime
                      : AppColors.surfaceHighlight,
                  borderRadius: BorderRadius.circular(29),
                ),
                alignment: Alignment.center,
                child: Text(
                  'CREATE URL',
                  style: AppTypography.display(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: canCreate ? AppColors.textDark : AppColors.textMuted,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
