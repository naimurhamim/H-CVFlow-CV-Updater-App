import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/cv_document.dart';
import '../providers/cv_workspace_provider.dart';
import '../theme/mono_tokens.dart';
import '../widgets/app_animations.dart';
import '../widgets/app_toast.dart';
import '../widgets/mono_surface.dart';
import 'receipt_editor_screen.dart';

/// Compact collapsible CV Section Deck used by both Desktop Left Pane and Mobile Editor tab.
class EditorPane extends StatelessWidget {
  final double bottomPadding;
  final bool showToolbar;

  const EditorPane({
    super.key,
    this.bottomPadding = 24,
    this.showToolbar = false,
  });

  Future<void> _showAddSectionDialog(
    BuildContext context,
    CvWorkspaceProvider ws,
  ) async {
    final chosen = await showAppAnimatedDialog<CvSectionType>(
      context: context,
      builder: (ctx) {
        final m = ctx.mono;
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Material(
              color: Colors.transparent,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: MonoSurface(
                  borderRadius: AppRadius.lg,
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const SizedBox(width: 32),
                          const Expanded(
                            child: Text(
                              'Add CV Section',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          MonoCircleButton(
                            icon: Icons.close_rounded,
                            size: 32,
                            onTap: () => Navigator.of(ctx).pop(),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      for (final type in CvSectionType.values)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: InkWell(
                            onTap: () => Navigator.of(ctx).pop(type),
                            borderRadius: BorderRadius.circular(AppRadius.sm),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: m.surfaceSubtle,
                                borderRadius:
                                    BorderRadius.circular(AppRadius.sm),
                                border: Border.all(color: m.border),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      type.label,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 13.5,
                                      ),
                                    ),
                                  ),
                                  Icon(Icons.add_rounded,
                                      size: 18, color: m.textSecondary),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );

    if (chosen != null && context.mounted) {
      ws.addSection(chosen);
      showAppToast(context, 'Added ${chosen.label} section');
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = context.mono;
    final ws = context.watch<CvWorkspaceProvider>();
    final doc = ws.resolvedDoc;
    final view = ws.activeRoleView;

    return Column(
      children: [
        if (showToolbar)
          Container(
            padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
            decoration: BoxDecoration(
              color: m.surface,
              border: Border(bottom: BorderSide(color: m.border)),
            ),
            child: Row(
              children: [
                Text(
                  'CV Sections',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: m.textPrimary,
                  ),
                ),
                const Spacer(),
                MonoCircleButton(
                  icon: Icons.undo_rounded,
                  tooltip: 'Undo (Ctrl+Z)',
                  size: 32,
                  onTap: ws.canUndo ? ws.undo : null,
                ),
                const SizedBox(width: 6),
                MonoCircleButton(
                  icon: Icons.redo_rounded,
                  tooltip: 'Redo (Ctrl+Y)',
                  size: 32,
                  onTap: ws.canRedo ? ws.redo : null,
                ),
              ],
            ),
          ),
        Expanded(
          child: ListView(
            padding: EdgeInsets.fromLTRB(16, 12, 16, bottomPadding),
            children: [
        if (!view.isMaster) ...[
          MonoSurface(
            subtle: true,
            borderRadius: AppRadius.sm,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                Icon(Icons.layers_outlined, size: 16, color: m.textSecondary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Viewing "${view.name}" — eye toggles & section order apply only to this Role View.',
                    style: TextStyle(fontSize: 12, color: m.textSecondary),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],

        // Header Card
        MonoSurface(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: m.surfaceSubtle,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: m.border),
                          ),
                          child: Text(
                            'HEADER',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.6,
                              color: m.textSecondary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            doc.header.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      doc.header.tagline,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, color: m.textSecondary),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              BouncyTap(
                onTap: () {
                  Navigator.of(context).push(
                    SlidePageRoute<void>(
                      builder: (_) => const ReceiptEditorScreen(
                        target: ReceiptEditorTarget.header(),
                      ),
                    ),
                  );
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: m.surfaceSubtle,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    border: Border.all(color: m.border),
                  ),
                  child: const Text(
                    'Edit',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // Sections
        for (var i = 0; i < doc.sections.length; i++) ...[
          RepaintBoundary(
            child: _SectionCard(
              section: doc.sections[i],
              isFirst: i == 0,
              isLast: i == doc.sections.length - 1,
            ),
          ),
          const SizedBox(height: 10),
        ],

        OutlinedButton.icon(
          onPressed: () => _showAddSectionDialog(context, ws),
          icon: const Icon(Icons.add_rounded, size: 17),
          label: const Text('Add Section'),
          style: OutlinedButton.styleFrom(
            foregroundColor: m.textPrimary,
            side: BorderSide(color: m.borderStrong),
            shape: const StadiumBorder(),
            padding: const EdgeInsets.symmetric(vertical: 12),
          ),
        ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.section,
    required this.isFirst,
    required this.isLast,
  });

  final CvSection section;
  final bool isFirst;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final m = context.mono;
    final ws = context.read<CvWorkspaceProvider>();
    final masterSec =
        ws.master.sections.where((s) => s.id == section.id).firstOrNull;
    final isCollapsed = masterSec?.collapsed ?? section.collapsed;

    final countLabel = section.type == CvSectionType.text
        ? (section.body.trim().isEmpty ? 'Empty' : '1 block')
        : '${section.visibleItemCount}/${section.totalItemCount}';

    return AnimatedOpacity(
      opacity: section.visible ? 1.0 : 0.45,
      duration: const Duration(milliseconds: 180),
      child: MonoSurface(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () => ws.toggleSectionCollapsed(section.id),
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            Icon(
                              isCollapsed
                                  ? Icons.chevron_right_rounded
                                  : Icons.expand_more_rounded,
                              size: 19,
                              color: m.textSecondary,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                section.title.isEmpty
                                    ? section.type.label.toUpperCase()
                                    : section.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                  letterSpacing: 0.2,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: m.surfaceSubtle,
                                borderRadius:
                                    BorderRadius.circular(AppRadius.pill),
                              ),
                              child: Text(
                                countLabel,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: m.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  _SmallToolBtn(
                    icon: section.visible
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    tooltip: section.visible
                        ? 'Hide section in export'
                        : 'Show section in export',
                    onTap: () => ws.toggleSectionVisibility(section.id),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Section actions',
                    icon: Icon(
                      Icons.more_vert_rounded,
                      size: 18,
                      color: m.textSecondary,
                    ),
                    padding: EdgeInsets.zero,
                    color: m.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      side: BorderSide(color: m.border),
                    ),
                    onSelected: (action) {
                      if (action == 'up') {
                        ws.moveSection(section.id, -1);
                      } else if (action == 'down') {
                        ws.moveSection(section.id, 1);
                      } else if (action == 'delete') {
                        ws.removeSection(section.id);
                        showAppToast(context, 'Removed ${section.title}');
                      }
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: 'up',
                        enabled: !isFirst,
                        child: const Text('Move Up'),
                      ),
                      PopupMenuItem(
                        value: 'down',
                        enabled: !isLast,
                        child: const Text('Move Down'),
                      ),
                      const PopupMenuDivider(),
                      const PopupMenuItem(
                        value: 'delete',
                        child: Text('Delete Section'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (!isCollapsed) ...[
              Divider(height: 1, color: m.border),
              _buildSectionBody(context, ws),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSectionBody(BuildContext context, CvWorkspaceProvider ws) {
    final m = context.mono;
    if (section.type == CvSectionType.text) {
      return InkWell(
        onTap: () {
          Navigator.of(context).push(
            SlidePageRoute<void>(
              builder: (_) => ReceiptEditorScreen(
                target: ReceiptEditorTarget.textSection(section.id),
              ),
            ),
          );
        },
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                section.body.trim().isEmpty
                    ? 'Tap to write paragraph...'
                    : section.body.trim(),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, color: m.textPrimary),
              ),
              const SizedBox(height: 4),
              Text(
                'Tap to edit',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: m.textSecondary,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final rows = _extractRows();
    return Column(
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) Divider(height: 1, color: m.border),
          AnimatedOpacity(
            opacity: rows[i].visible ? 1.0 : 0.45,
            duration: const Duration(milliseconds: 160),
            child: InkWell(
              onTap: () {
                Navigator.of(context).push(
                  SlidePageRoute<void>(
                    builder: (_) => ReceiptEditorScreen(
                      target: ReceiptEditorTarget.sectionItem(
                        section.id,
                        itemId: rows[i].id,
                      ),
                    ),
                  ),
                );
              },
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            rows[i].title.isEmpty
                                ? '(Untitled)'
                                : rows[i].title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                          if (rows[i].subtitle.trim().isNotEmpty)
                            Text(
                              rows[i].subtitle.trim(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: m.textSecondary,
                              ),
                            ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        rows[i].visible
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        size: 17,
                        color: m.textSecondary,
                      ),
                      tooltip: rows[i].visible ? 'Hide item' : 'Show item',
                      onPressed: () =>
                          ws.toggleItemVisibility(section.id, rows[i].id),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
        if (rows.isNotEmpty) Divider(height: 1, color: m.border),
        SizedBox(
          width: double.infinity,
          child: TextButton.icon(
            onPressed: () {
              Navigator.of(context).push(
                SlidePageRoute<void>(
                  builder: (_) => ReceiptEditorScreen(
                    target: ReceiptEditorTarget.sectionItem(section.id),
                  ),
                ),
              );
            },
            icon: const Icon(Icons.add_rounded, size: 16),
            label: Text('Add to ${section.title}'),
            style: TextButton.styleFrom(
              foregroundColor: m.textSecondary,
              padding: const EdgeInsets.symmetric(vertical: 10),
            ),
          ),
        ),
      ],
    );
  }

  List<({String id, String title, String subtitle, bool visible})>
      _extractRows() {
    switch (section.type) {
      case CvSectionType.text:
        return const [];
      case CvSectionType.skills:
        return section.rows
            .map((r) => (
                  id: r.id,
                  title: r.label,
                  subtitle: r.content,
                  visible: r.visible,
                ))
            .toList();
      case CvSectionType.entries:
        return section.entries
            .map((e) => (
                  id: e.id,
                  title: e.name,
                  subtitle: e.duration.isNotEmpty ? e.duration : e.subtitle,
                  visible: e.visible,
                ))
            .toList();
      case CvSectionType.bulletList:
        return section.certItems
            .map((c) => (
                  id: c.id,
                  title: c.title,
                  subtitle: c.meta,
                  visible: c.visible,
                ))
            .toList();
      case CvSectionType.education:
        return section.eduEntries
            .map((e) => (
                  id: e.id,
                  title: e.name,
                  subtitle: '${e.right} · ${e.rightSub}',
                  visible: e.visible,
                ))
            .toList();
      case CvSectionType.inlineList:
        return section.inlineItems
            .map((i) => (
                  id: i.id,
                  title: i.bold,
                  subtitle: i.rest,
                  visible: i.visible,
                ))
            .toList();
      case CvSectionType.reference:
        return section.refItems
            .map((r) => (
                  id: r.id,
                  title: r.name,
                  subtitle: r.details,
                  visible: r.visible,
                ))
            .toList();
    }
  }
}

class _SmallToolBtn extends StatelessWidget {
  const _SmallToolBtn({
    required this.icon,
    required this.onTap,
    required this.tooltip,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    final m = context.mono;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: m.surfaceSubtle,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: m.border),
          ),
          child: Icon(
            icon,
            size: 16,
            color: m.textPrimary,
          ),
        ),
      ),
    );
  }
}
