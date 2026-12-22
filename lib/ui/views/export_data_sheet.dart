import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/services/data_export_service.dart';
import '../theme/app_theme.dart';
import '../view_models/workout_view_model.dart';
import 'import_backup_sheet.dart';

enum ExportFormat { json, csv }

class ExportDataSheet extends StatefulWidget {
  /// How long an export stays on the shared clipboard before it is cleared.
  static const Duration clipboardAutoClearDelay = Duration(seconds: 60);

  final WorkoutViewModel viewModel;

  const ExportDataSheet({super.key, required this.viewModel});

  static Future<void> show(
    BuildContext context, {
    required WorkoutViewModel viewModel,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => ExportDataSheet(viewModel: viewModel),
    );
  }

  @override
  State<ExportDataSheet> createState() => _ExportDataSheetState();
}

class _ExportDataSheetState extends State<ExportDataSheet> {
  ExportFormat _selectedFormat = ExportFormat.json;
  bool _copied = false;
  Timer? _clipboardClearTimer;

  @override
  void dispose() {
    _clipboardClearTimer?.cancel();
    super.dispose();
  }

  int get _planCount {
    int count = widget.viewModel.otherPlans.length;
    if (widget.viewModel.currentPlan != null) count += 1;
    return count;
  }

  int get _sessionCount => widget.viewModel.sessionLogs.length;

  int get _setCount {
    int sets = 0;
    for (final l in widget.viewModel.sessionLogs) {
      sets += l.totalSets;
    }
    return sets;
  }

  String _generateExportContent() {
    if (_selectedFormat == ExportFormat.json) {
      final storage = widget.viewModel.storageService;
      return DataExportService.generateJson(
        activePlan: widget.viewModel.currentPlan,
        otherPlans: widget.viewModel.otherPlans,
        sessionLogs: widget.viewModel.sessionLogs,
        preferredUnit: widget.viewModel.preferredUnit,
        loggerView: widget.viewModel.loggerViewMode.name,
        progressionReminderWeeks: widget.viewModel.progressionReminderWeeks,
        coachingTipsEnabled: widget.viewModel.coachingTipsEnabled,
        userEmail: widget.viewModel.hasAccount
            ? widget.viewModel.userEmail
            : null,
        planStartedAt: widget.viewModel.planStartedAt,
        hasAccount: widget.viewModel.hasAccount,
        userId: storage?.getUserId(),
        connectedAis: widget.viewModel.connectedAis,
        entitlement: widget.viewModel.entitlement,
        subscriptionInfo: widget.viewModel.subscriptionInfo,
        heldAiEdits: widget.viewModel.heldAiEdits,
        planChanges: widget.viewModel.planChanges,
        pendingPlanChangeId: storage?.getPendingPlanChangeId(),
        activeSession: widget.viewModel.activeSession,
        notificationPreferences: widget.viewModel.notificationPreferences,
        dismissedTips: widget.viewModel.dismissedTipKeys.toList()..sort(),
        syncOutbox: storage?.getOutbox() ?? const [],
        sessionTombstones: storage?.getSessionTombstones() ?? const [],
        coachClients: widget.viewModel.coachClients,
        clientCoachRelationship: widget.viewModel.clientCoachRelationship,
      );
    } else {
      return DataExportService.generateCsv(
        sessionLogs: widget.viewModel.sessionLogs,
        unit: widget.viewModel.preferredUnit,
      );
    }
  }

  String _getFileSizeEstimate() {
    final content = _generateExportContent();
    final bytes = content.length;
    if (bytes < 1024) {
      return '$bytes B';
    } else if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    } else {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
  }

  void _handleExport() {
    final exportString = _generateExportContent();
    Clipboard.setData(ClipboardData(text: exportString));
    _clipboardClearTimer?.cancel();
    _clipboardClearTimer = Timer(
      ExportDataSheet.clipboardAutoClearDelay,
      () => _clearClipboardIfUnchanged(exportString),
    );

    setState(() {
      _copied = true;
    });

    final ext = _selectedFormat == ExportFormat.json ? 'json' : 'csv';
    final now = DateTime.now();
    final dateStr =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final filename = 'workout-planner-$dateStr.$ext';
    final clearSeconds = ExportDataSheet.clipboardAutoClearDelay.inSeconds;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Exported $filename (copied to clipboard, clears in ${clearSeconds}s)',
          style: AppTypography.mono(fontSize: 12, color: AppColors.background),
        ),
        backgroundColor: AppColors.primaryLime,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _clearClipboardIfUnchanged(String exported) async {
    try {
      final current = await Clipboard.getData(Clipboard.kTextPlain);
      if (current?.text == exported) {
        await Clipboard.setData(const ClipboardData(text: ''));
      }
    } catch (_) {
      // Best-effort: some platforms block reading the clipboard.
    }
    if (!mounted) return;
    setState(() => _copied = false);
  }

  Future<void> _openImport() async {
    await ImportBackupSheet.show(
      context,
      onImport: (bundle) async {
        final imported = widget.viewModel.importBundle(bundle);
        if (!imported) {
          throw const FormatException(
            'Finish or discard your workout before importing.',
          );
        }
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Backup imported',
              style: AppTypography.mono(
                fontSize: 12,
                color: AppColors.textDark,
              ),
            ),
            backgroundColor: AppColors.primaryLime,
            duration: const Duration(seconds: 2),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final sizeEstimate = _getFileSizeEstimate();
    final clearSeconds = ExportDataSheet.clipboardAutoClearDelay.inSeconds;

    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFF1A1B18),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 36),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Drag handle pill
              Center(
                child: Container(
                  width: 40,
                  height: 5,
                  decoration: BoxDecoration(
                    color: const Color(0xFF3A3B36),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              const SizedBox(height: 18),

              // Large Title
              Text(
                'EXPORT YOUR DATA',
                style: AppTypography.display(fontSize: 36, height: 0.95),
              ),
              const SizedBox(height: 18),

              // Data Summary Card
              Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF22231F),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    _buildSummaryRow('Plans', '$_planCount', isLast: false),
                    _buildSummaryRow(
                      'Workout logs',
                      '$_sessionCount sessions · $_setCount sets',
                      isLast: false,
                    ),
                    _buildSummaryRow(
                      'PRs + progress',
                      'e1RM history',
                      isLast: false,
                    ),
                    _buildSummaryRow(
                      'Settings',
                      'units, tips, intervals',
                      isLast: true,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),

              // Format Selector Header
              Text(
                'FORMAT',
                style: AppTypography.mono(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.6,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: 8),

              // Format Selection Grid (JSON vs CSV)
              Row(
                children: [
                  Expanded(
                    child: InkWell(
                      key: const Key('export-format-json'),
                      onTap: () =>
                          setState(() => _selectedFormat = ExportFormat.json),
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.surface1,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: _selectedFormat == ExportFormat.json
                                ? AppColors.primaryLime
                                : const Color(0xFF3A3B36),
                            width: _selectedFormat == ExportFormat.json ? 2 : 1,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'JSON',
                              style: AppTypography.body(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: _selectedFormat == ExportFormat.json
                                    ? AppColors.primaryLime
                                    : AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'everything · paste back here or give to any AI',
                              style: AppTypography.mono(
                                fontSize: 11,
                                color: AppColors.textMuted,
                                height: 1.35,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: InkWell(
                      key: const Key('export-format-csv'),
                      onTap: () =>
                          setState(() => _selectedFormat = ExportFormat.csv),
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.surface1,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: _selectedFormat == ExportFormat.csv
                                ? AppColors.primaryLime
                                : const Color(0xFF3A3B36),
                            width: _selectedFormat == ExportFormat.csv ? 2 : 1,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'CSV',
                              style: AppTypography.body(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: _selectedFormat == ExportFormat.csv
                                    ? AppColors.primaryLime
                                    : AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'one row per set · for spreadsheets',
                              style: AppTypography.mono(
                                fontSize: 11,
                                color: AppColors.textMuted,
                                height: 1.35,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // Export Button
              InkWell(
                key: const Key('export-action-btn'),
                onTap: _handleExport,
                borderRadius: BorderRadius.circular(31),
                child: Container(
                  height: 62,
                  decoration: BoxDecoration(
                    color: AppColors.primaryLime,
                    borderRadius: BorderRadius.circular(31),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    _copied
                        ? 'COPIED · CLEARS IN ${clearSeconds}S'
                        : 'EXPORT · $sizeEstimate',
                    style: AppTypography.display(
                      fontSize: _copied ? 16 : 20,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textDark,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Note below export
              SizedBox(
                width: double.infinity,
                child: Text(
                  'Copies all export data to the shared clipboard, where other '
                  'apps can read it. Forma clears it after $clearSeconds '
                  'seconds if it is unchanged.',
                  textAlign: TextAlign.center,
                  style: AppTypography.mono(
                    fontSize: 11.5,
                    color: AppColors.textMuted,
                    height: 1.4,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              InkWell(
                key: const Key('import-backup-action'),
                onTap: _openImport,
                borderRadius: BorderRadius.circular(22),
                child: Container(
                  height: 52,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                      color: AppColors.borderMedium,
                      width: 1.5,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    'IMPORT BACKUP',
                    style: AppTypography.mono(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSummaryRow(String label, String value, {required bool isLast}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      decoration: BoxDecoration(
        border: isLast
            ? null
            : const Border(
                bottom: BorderSide(color: Color(0xFF2E2F2A), width: 1),
              ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: AppTypography.body(
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(
            value,
            style: AppTypography.mono(
              fontSize: 13,
              color: const Color(0xFFC9CAC1),
            ),
          ),
        ],
      ),
    );
  }
}
