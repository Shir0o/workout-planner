import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/services/data_import_service.dart';
import '../theme/app_theme.dart';

class ImportBackupSheet extends StatefulWidget {
  final Future<void> Function(ImportBundle bundle) onImport;

  const ImportBackupSheet({super.key, required this.onImport});

  static Future<void> show(
    BuildContext context, {
    required Future<void> Function(ImportBundle bundle) onImport,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => ImportBackupSheet(onImport: onImport),
    );
  }

  @override
  State<ImportBackupSheet> createState() => _ImportBackupSheetState();
}

class _ImportBackupSheetState extends State<ImportBackupSheet> {
  final _controller = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text == null || text.trim().isEmpty) {
      setState(() => _error = 'The clipboard is empty.');
      return;
    }
    setState(() {
      _controller.text = text;
      _error = null;
    });
  }

  Future<void> _import() async {
    final raw = _controller.text.trim();
    if (raw.isEmpty) {
      setState(() => _error = 'Paste a backup first.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final bundle = DataImportService.parse(raw);
      await widget.onImport(bundle);
      if (mounted) Navigator.of(context).pop();
    } on FormatException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = "Couldn't import this backup. Check the JSON.");
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface1,
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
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
            'IMPORT BACKUP',
            style: AppTypography.display(fontSize: 30, height: 1.0),
          ),
          const SizedBox(height: 8),
          Text(
            'Paste the JSON from Export data. Sessions merge by id. The backup\'s active plan becomes active and your current plan moves to Other plans.',
            style: AppTypography.body(
              fontSize: 13.5,
              color: AppColors.textMuted,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            key: const Key('import-backup-field'),
            controller: _controller,
            minLines: 6,
            maxLines: 10,
            style: AppTypography.mono(
              fontSize: 12,
              color: AppColors.textPrimary,
            ),
            decoration: InputDecoration(
              hintText: '{"app":"Workout Planner", ...}',
              hintStyle: AppTypography.mono(
                fontSize: 12,
                color: AppColors.textSubtle,
              ),
              filled: true,
              fillColor: AppColors.background,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(
                  color: _error == null
                      ? AppColors.borderMedium
                      : AppColors.dangerRed,
                ),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(
                  color: _error == null
                      ? AppColors.borderMedium
                      : AppColors.dangerRed,
                ),
              ),
            ),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              key: const Key('import-backup-error'),
              style: AppTypography.mono(
                fontSize: 11.5,
                color: AppColors.dangerRed,
                height: 1.35,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  key: const Key('import-backup-paste-btn'),
                  onTap: _busy ? null : _paste,
                  borderRadius: BorderRadius.circular(22),
                  child: Container(
                    height: 48,
                    decoration: BoxDecoration(
                      color: AppColors.surface2,
                      borderRadius: BorderRadius.circular(22),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      'PASTE',
                      style: AppTypography.mono(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: InkWell(
                  key: const Key('import-backup-submit-btn'),
                  onTap: _busy ? null : _import,
                  borderRadius: BorderRadius.circular(31),
                  child: Container(
                    height: 62,
                    decoration: BoxDecoration(
                      color: _busy ? AppColors.surface3 : AppColors.primaryLime,
                      borderRadius: BorderRadius.circular(31),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      _busy ? 'IMPORTING' : 'IMPORT',
                      style: AppTypography.display(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: _busy ? AppColors.textMuted : AppColors.textDark,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
