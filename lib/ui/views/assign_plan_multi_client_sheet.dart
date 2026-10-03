import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../view_models/workout_view_model.dart';

class AssignPlanMultiClientSheet extends StatefulWidget {
  final WorkoutViewModel viewModel;

  const AssignPlanMultiClientSheet({super.key, required this.viewModel});

  static Future<void> show(
    BuildContext context, {
    required WorkoutViewModel viewModel,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => AssignPlanMultiClientSheet(viewModel: viewModel),
    );
  }

  @override
  State<AssignPlanMultiClientSheet> createState() =>
      _AssignPlanMultiClientSheetState();
}

class _AssignPlanMultiClientSheetState
    extends State<AssignPlanMultiClientSheet> {
  String _selectedPlan = 'Strength 4×4 · 8 wks';
  final Set<String> _selectedClientIds = {};
  bool _startAfterCurrentBlock = true; // Default true per Turn 8h spec

  @override
  void initState() {
    super.initState();
    // Pre-select first 3 clients if available per 8h spec
    final clients = widget.viewModel.coachClients;
    for (int i = 0; i < clients.length && i < 3; i++) {
      _selectedClientIds.add(clients[i].id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final clients = widget.viewModel.coachClients;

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
          const SizedBox(height: 14),

          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              InkWell(
                onTap: () => Navigator.pop(context),
                child: Padding(
                  padding: const EdgeInsets.all(4.0),
                  child: Text(
                    '✕ Close',
                    style: AppTypography.mono(
                      fontSize: 12,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),

          Text(
            'ASSIGN PLAN',
            style: AppTypography.display(fontSize: 44, height: 0.95),
          ),
          const SizedBox(height: 16),

          // Plan Selector Row
          InkWell(
            key: const Key('assign-plan-cycle-btn'),
            onTap: () {
              setState(() {
                if (_selectedPlan.contains('Strength 4×4')) {
                  _selectedPlan = 'Full Body 3× · 12 wks';
                } else if (_selectedPlan.contains('Full Body 3×')) {
                  _selectedPlan = 'Upper/Lower · 12 wks';
                } else {
                  _selectedPlan = 'Strength 4×4 · 8 wks';
                }
              });
            },
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: AppColors.surface2,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'PLAN',
                        style: AppTypography.mono(
                          fontSize: 10.5,
                          color: AppColors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _selectedPlan,
                        style: AppTypography.body(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    'Change ›',
                    style: AppTypography.mono(
                      fontSize: 13,
                      color: const Color(0xFFC9CAC1),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),

          // To: X selected · Select all
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'TO · ${_selectedClientIds.length} SELECTED',
                style: AppTypography.mono(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textMuted,
                  letterSpacing: 0.6,
                ),
              ),
              InkWell(
                key: const Key('assign-plan-select-all-btn'),
                onTap: () {
                  setState(() {
                    if (_selectedClientIds.length == clients.length) {
                      _selectedClientIds.clear();
                    } else {
                      _selectedClientIds.addAll(clients.map((c) => c.id));
                    }
                  });
                },
                child: Text(
                  _selectedClientIds.length == clients.length
                      ? 'Deselect all'
                      : 'Select all',
                  style: AppTypography.mono(
                    fontSize: 12,
                    color: const Color(0xFFC9CAC1),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Clients list
          Container(
            decoration: BoxDecoration(
              color: AppColors.surface2,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: clients.map((c) {
                final isSelected = _selectedClientIds.contains(c.id);
                final isLast = c.id == clients.last.id;
                return InkWell(
                  key: Key('assign-client-row-${c.id}'),
                  onTap: () {
                    setState(() {
                      if (isSelected) {
                        _selectedClientIds.remove(c.id);
                      } else {
                        _selectedClientIds.add(c.id);
                      }
                    });
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      border: isLast
                          ? null
                          : const Border(
                              bottom: BorderSide(color: AppColors.borderLight),
                            ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            color: isSelected
                                ? AppColors.primaryLime
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(7),
                            border: isSelected
                                ? null
                                : Border.all(
                                    color: AppColors.borderMedium,
                                    width: 1.5,
                                  ),
                          ),
                          alignment: Alignment.center,
                          child: isSelected
                              ? const Text(
                                  '✓',
                                  style: TextStyle(
                                    color: AppColors.textDark,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13,
                                  ),
                                )
                              : null,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            c.name,
                            style: AppTypography.body(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Text(
                          'wk ${c.blockCurrentWeek}/${c.blockTotalWeeks}',
                          style: AppTypography.mono(
                            fontSize: 11,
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
          const SizedBox(height: 14),

          // Segmented: Now vs After current block (default after current block)
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: AppColors.surface2,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Expanded(
                  child: InkWell(
                    key: const Key('assign-schedule-now-btn'),
                    onTap: () =>
                        setState(() => _startAfterCurrentBlock = false),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: !_startAfterCurrentBlock
                            ? AppColors.textPrimary
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        'Now',
                        style: AppTypography.mono(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: !_startAfterCurrentBlock
                              ? AppColors.textDark
                              : AppColors.textMuted,
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: InkWell(
                    key: const Key('assign-schedule-after-block-btn'),
                    onTap: () => setState(() => _startAfterCurrentBlock = true),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: _startAfterCurrentBlock
                            ? AppColors.textPrimary
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        'After current block',
                        style: AppTypography.mono(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _startAfterCurrentBlock
                              ? AppColors.textDark
                              : AppColors.textMuted,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // Amber tip: If switching now cuts blocks short
          if (!_startAfterCurrentBlock)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.amberCardBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.amberCardBorder),
              ),
              child: Text(
                'Some clients are mid-block. Switching now cuts their training blocks short; "after current block" queues it.',
                style: AppTypography.body(
                  fontSize: 12.5,
                  color: AppColors.coachingAmber,
                  height: 1.45,
                ),
              ),
            ),
          const SizedBox(height: 10),

          Text(
            'Each client gets their own copy. Their logs and weights carry over.',
            style: AppTypography.mono(fontSize: 11, color: AppColors.textMuted),
          ),
          const SizedBox(height: 16),

          // Assign CTA
          ElevatedButton(
            key: const Key('assign-plan-submit-btn'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryLime,
              foregroundColor: AppColors.textDark,
              minimumSize: const Size.fromHeight(58),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(29),
              ),
              elevation: 0,
            ),
            onPressed: () {
              widget.viewModel.assignPlanToClients(
                planName: _selectedPlan,
                clientIds: _selectedClientIds.toList(),
                startAfterCurrentBlock: _startAfterCurrentBlock,
              );
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  backgroundColor: AppColors.surface2,
                  content: Text(
                    'Assigned $_selectedPlan to ${_selectedClientIds.length} clients',
                    style: AppTypography.mono(
                      fontSize: 12,
                      color: AppColors.primaryLime,
                    ),
                  ),
                ),
              );
            },
            child: Text(
              'ASSIGN TO ${_selectedClientIds.length}',
              style: AppTypography.display(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: AppColors.textDark,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
