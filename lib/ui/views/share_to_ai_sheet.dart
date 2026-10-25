import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';
import '../view_models/workout_view_model.dart';

class ShareToAiSheet extends StatefulWidget {
  final WorkoutViewModel viewModel;
  final String? customPrompt;

  const ShareToAiSheet({super.key, required this.viewModel, this.customPrompt});

  static Future<void> show(
    BuildContext context, {
    required WorkoutViewModel viewModel,
    String? customPrompt,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) =>
          ShareToAiSheet(viewModel: viewModel, customPrompt: customPrompt),
    );
  }

  @override
  State<ShareToAiSheet> createState() => _ShareToAiSheetState();
}

class _ShareToAiSheetState extends State<ShareToAiSheet> {
  late TextEditingController _textController;
  int _selectedOpenIn = 0; // 0: Claude, 1: ChatGPT, 2: Gemini, 3: Copy
  bool _copied = false;

  bool _isConnected(String name) => widget.viewModel.connectedAis.any(
    (ai) => ai.name.toLowerCase().contains(name.toLowerCase()),
  );

  String _statusFor(String name) =>
      _isConnected(name) ? 'connected' : 'not set up';

  final List<String> _suggestions = [
    'Review progress',
    'Make it 45 min',
    'Swap for home gym',
  ];

  @override
  void initState() {
    super.initState();
    final defaultAsk =
        widget.customPrompt ??
        'Look at my ${widget.viewModel.currentPlan?.name ?? "Full Body 3×"} plan and my last 6 sessions. What should change for week ${widget.viewModel.currentPlanWeek + 1}?';
    _textController = TextEditingController(text: defaultAsk);
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  void _applySuggestion(String suggestion) {
    setState(() {
      if (suggestion == 'Review progress') {
        _textController.text =
            'Look at my ${widget.viewModel.currentPlan?.name ?? "Full Body 3×"} plan and my last 6 sessions. What should change for week ${widget.viewModel.currentPlanWeek + 1}?';
      } else if (suggestion == 'Make it 45 min') {
        _textController.text =
            'Adapt my ${widget.viewModel.currentPlan?.name ?? "Full Body 3×"} plan so workouts take about 45 minutes.';
      } else if (suggestion == 'Swap for home gym') {
        _textController.text =
            'Swap exercises in my ${widget.viewModel.currentPlan?.name ?? "Full Body 3×"} plan to use dumbbells, pull-up bar, and adjustable bench.';
      }
    });
  }

  void _copyToClipboard() {
    Clipboard.setData(ClipboardData(text: _textController.text));
    setState(() {
      _copied = true;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Copied question to clipboard',
          style: AppTypography.mono(fontSize: 12, color: AppColors.background),
        ),
        backgroundColor: AppColors.primaryLime,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface1,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        MediaQuery.of(context).viewInsets.bottom + 30,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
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
          const SizedBox(height: 10),

          // Title
          Text(
            'SHARE TO AI',
            style: AppTypography.display(fontSize: 32, height: 0.95),
          ),
          const SizedBox(height: 14),

          // Ask Label
          Text(
            'ASK',
            style: AppTypography.mono(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 6),

          // Editable prompt container
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.borderLight),
            ),
            child: TextField(
              key: const Key('share-to-ai-input'),
              controller: _textController,
              maxLines: 4,
              style: AppTypography.body(
                fontSize: 15,
                fontWeight: FontWeight.w400,
                color: const Color(0xFFE4E5DC),
                height: 1.45,
              ),
              decoration: const InputDecoration(
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
          const SizedBox(height: 8),

          // Suggestion chips
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: _suggestions.map((s) {
              return GestureDetector(
                onTap: () => _applySuggestion(s),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surface3,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    s,
                    style: AppTypography.mono(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: const Color(0xFFC9CAC1),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),

          // Open In header
          Text(
            'OPEN IN',
            style: AppTypography.mono(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 6),

          // 4-column AI Client selector (Claude, ChatGPT, Gemini, Copy)
          Row(
            children: [
              // Claude
              Expanded(
                child: _buildClientTile(
                  index: 0,
                  name: 'Claude',
                  status: _statusFor('Claude'),
                  statusColor: _isConnected('Claude')
                      ? AppColors.primaryLime
                      : AppColors.textSubtle,
                  selectedBg: const Color(0xFF1C2310),
                  selectedBorder: AppColors.primaryLime,
                ),
              ),
              const SizedBox(width: 6),
              // ChatGPT
              Expanded(
                child: _buildClientTile(
                  index: 1,
                  name: 'ChatGPT',
                  status: _statusFor('ChatGPT'),
                  statusColor: _isConnected('ChatGPT')
                      ? AppColors.primaryLime
                      : AppColors.textSubtle,
                  selectedBg: AppColors.surface2,
                  selectedBorder: AppColors.borderLight,
                ),
              ),
              const SizedBox(width: 6),
              // Gemini
              Expanded(
                child: _buildClientTile(
                  index: 2,
                  name: 'Gemini',
                  status: _statusFor('Gemini'),
                  statusColor: _isConnected('Gemini')
                      ? AppColors.primaryLime
                      : AppColors.textSubtle,
                  selectedBg: AppColors.surface2,
                  selectedBorder: AppColors.borderLight,
                ),
              ),
              const SizedBox(width: 6),
              // Copy
              Expanded(
                child: _buildClientTile(
                  index: 3,
                  name: 'Copy',
                  status: _copied ? 'copied!' : 'clipboard',
                  statusColor: _copied
                      ? AppColors.primaryLime
                      : AppColors.textMuted,
                  selectedBg: AppColors.surface2,
                  selectedBorder: AppColors.borderLight,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Note
          Text(
            'Only the question is sent. Claude reads your plan and logs itself over the connection.',
            style: AppTypography.mono(
              fontSize: 12,
              fontWeight: FontWeight.w400,
              color: AppColors.textMuted,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 16),

          // Action Button
          InkWell(
            key: const Key('share-to-ai-action-btn'),
            onTap: () {
              _copyToClipboard();
              Navigator.pop(context);
            },
            borderRadius: BorderRadius.circular(32),
            child: Container(
              height: 64,
              width: double.infinity,
              decoration: BoxDecoration(
                color: AppColors.primaryLime,
                borderRadius: BorderRadius.circular(32),
              ),
              alignment: Alignment.center,
              child: Text(
                'COPY QUESTION',
                style: AppTypography.display(
                  fontSize: 18,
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
  }

  Widget _buildClientTile({
    required int index,
    required String name,
    required String status,
    required Color statusColor,
    required Color selectedBg,
    required Color selectedBorder,
  }) {
    final isSelected = _selectedOpenIn == index;
    return GestureDetector(
      key: Key('share-client-$name'),
      onTap: () {
        setState(() {
          _selectedOpenIn = index;
        });
        if (index == 3) {
          _copyToClipboard();
        }
      },
      child: Container(
        height: 56,
        decoration: BoxDecoration(
          color: isSelected ? selectedBg : AppColors.background,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected ? selectedBorder : AppColors.borderLight,
            width: 1.5,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              name,
              style: AppTypography.body(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: name == 'Gemini'
                    ? AppColors.textSubtle
                    : AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              status,
              style: AppTypography.mono(
                fontSize: 9.5,
                fontWeight: FontWeight.w400,
                color: statusColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
