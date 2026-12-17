import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/cv_document.dart';
import '../providers/cv_workspace_provider.dart';
import '../theme/mono_tokens.dart';
import 'app_animations.dart';
import 'app_toast.dart';
import 'mono_surface.dart';

/// Opens the compact centered Export CV dialog (PDF & DOCX, CV1–CV4).
Future<void> showExportDialog(BuildContext context) {
  return showAppAnimatedDialog<void>(
    context: context,
    builder: (ctx) => const _ExportDialog(),
  );
}

class _ExportDialog extends StatefulWidget {
  const _ExportDialog();

  @override
  State<_ExportDialog> createState() => _ExportDialogState();
}

class _ExportDialogState extends State<_ExportDialog> {
  late final TextEditingController _nameController;
  String _folderPath = '';
  final Set<CvLayoutStyle> _selectedLayouts = {};
  bool _pdf = true;
  bool _docx = true;
  bool _exporting = false;
  CvExportResult? _result;

  @override
  void initState() {
    super.initState();
    final ws = context.read<CvWorkspaceProvider>();
    _nameController =
        TextEditingController(text: ws.workspace.defaultExportBaseName);
    _selectedLayouts.add(ws.activeLayout);
    ws.resolveDefaultExportDirectory().then((dir) {
      if (mounted) setState(() => _folderPath = dir);
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _pickFolder() async {
    try {
      final chosen = await FilePicker.getDirectoryPath(
        dialogTitle: 'Select CV Export Folder',
        initialDirectory: _folderPath.isEmpty ? null : _folderPath,
      );
      if (chosen != null && chosen.trim().isNotEmpty && mounted) {
        setState(() => _folderPath = chosen.trim());
      }
    } catch (_) {}
  }

  Future<void> _runExport() async {
    if (_selectedLayouts.isEmpty || (!_pdf && !_docx)) {
      showAppToast(context, 'Select at least 1 layout & 1 format.',
          type: AppToastType.error);
      return;
    }
    setState(() => _exporting = true);
    try {
      final ws = context.read<CvWorkspaceProvider>();
      final dir = _folderPath.isNotEmpty
          ? _folderPath
          : await ws.resolveDefaultExportDirectory();
      final res = await ws.exportFiles(
        baseFilename: _nameController.text,
        directoryPath: dir,
        layouts: Set<CvLayoutStyle>.from(_selectedLayouts),
        includePdf: _pdf,
        includeDocx: _docx,
      );
      if (!mounted) return;
      setState(() => _result = res);
      showAppToast(
        context,
        'Exported ${res.files.length} file${res.files.length == 1 ? '' : 's'}',
        type: AppToastType.success,
      );
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, 'Export failed: $e', type: AppToastType.error);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _openOutputFolder(String dir) async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.windows) {
      await Process.run('explorer', [dir]);
    }
  }

  Future<void> _shareExportedFiles(CvExportResult res) async {
    await SharePlus.instance.share(
      ShareParams(
        files: res.files.map((f) => XFile(f.path)).toList(),
        text: 'Exported CV files',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final m = context.mono;
    final isWindows =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Material(
          color: Colors.transparent,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: MonoSurface(
              borderRadius: AppRadius.lg,
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const SizedBox(width: 34),
                        const Expanded(
                          child: Text(
                            'Export CV',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        MonoCircleButton(
                          icon: Icons.close_rounded,
                          size: 34,
                          onTap: () => Navigator.of(context).pop(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Filename (without extension)',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: m.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _nameController,
                      style: const TextStyle(fontSize: 13.5),
                      decoration: const InputDecoration(
                        hintText: 'CVof_MD_NAIMUR_RASHID',
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (isWindows) ...[
                      Text(
                        'Destination Folder',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: m.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      InkWell(
                        onTap: _pickFolder,
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: m.bgSubtle,
                            borderRadius: BorderRadius.circular(AppRadius.sm),
                            border: Border.all(color: m.border),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.folder_outlined,
                                  size: 17, color: m.textSecondary),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _folderPath.isEmpty
                                      ? 'Documents/H-CVFlow'
                                      : _folderPath,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12.5),
                                ),
                              ),
                              Text(
                                'Change',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: m.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    MonoSurface(
                      subtle: true,
                      borderRadius: AppRadius.md,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'LAYOUTS',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.6,
                              color: m.textSecondary,
                            ),
                          ),
                          for (final style in CvLayoutStyle.values)
                            CheckboxListTile(
                              dense: true,
                              visualDensity: VisualDensity.compact,
                              contentPadding: EdgeInsets.zero,
                              controlAffinity: ListTileControlAffinity.leading,
                              title: Text(
                                '${style.shortCode} \u2014 ${style.title}',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                style.subtitle,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: m.textSecondary,
                                ),
                              ),
                              value: _selectedLayouts.contains(style),
                              onChanged: (v) => setState(() {
                                if (v == true) {
                                  _selectedLayouts.add(style);
                                } else {
                                  _selectedLayouts.remove(style);
                                }
                              }),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    MonoSurface(
                      subtle: true,
                      borderRadius: AppRadius.md,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'FORMATS (100% OFFLINE PURE DART)',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.6,
                              color: m.textSecondary,
                            ),
                          ),
                          Row(
                            children: [
                              Expanded(
                                child: CheckboxListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  controlAffinity:
                                      ListTileControlAffinity.leading,
                                  title: const Text('PDF',
                                      style: TextStyle(fontSize: 13)),
                                  value: _pdf,
                                  onChanged: (v) =>
                                      setState(() => _pdf = v ?? true),
                                ),
                              ),
                              Expanded(
                                child: CheckboxListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  controlAffinity:
                                      ListTileControlAffinity.leading,
                                  title: const Text('DOCX',
                                      style: TextStyle(fontSize: 13)),
                                  value: _docx,
                                  onChanged: (v) =>
                                      setState(() => _docx = v ?? true),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (_result != null) ...[
                      const SizedBox(height: 12),
                      MonoSurface(
                        borderRadius: AppRadius.md,
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Generated Files',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: m.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: _result!.files
                                  .map(
                                    (f) => Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: m.surfaceSubtle,
                                        borderRadius: BorderRadius.circular(
                                            AppRadius.pill),
                                        border: Border.all(color: m.border),
                                      ),
                                      child: Text(
                                        p.basename(f.path),
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  )
                                  .toList(),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                if (isWindows)
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: () => _openOutputFolder(
                                          _result!.directoryPath),
                                      icon: const Icon(
                                          Icons.folder_open_rounded,
                                          size: 16),
                                      label: const Text('Open Folder'),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: m.textPrimary,
                                        side: BorderSide(color: m.borderStrong),
                                        shape: const StadiumBorder(),
                                      ),
                                    ),
                                  ),
                                if (isWindows) const SizedBox(width: 8),
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: () =>
                                        _shareExportedFiles(_result!),
                                    icon: const Icon(Icons.share_rounded,
                                        size: 16),
                                    label: const Text('Share'),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: m.textPrimary,
                                      side: BorderSide(color: m.borderStrong),
                                      shape: const StadiumBorder(),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    ElevatedButton(
                      onPressed: _exporting ? null : _runExport,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: m.primary,
                        foregroundColor: m.onPrimary,
                        elevation: 0,
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      child: Text(
                        _exporting ? 'Generating...' : 'Generate & Export',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
