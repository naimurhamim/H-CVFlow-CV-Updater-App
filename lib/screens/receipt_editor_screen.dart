import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/cv_document.dart';
import '../providers/cv_workspace_provider.dart';
import '../theme/mono_tokens.dart';
import '../widgets/app_animations.dart';
import '../widgets/app_toast.dart';
import '../widgets/mono_surface.dart';
import '../widgets/receipt_form_widgets.dart';

enum ReceiptTargetKind { header, textSection, sectionItem }

/// Target descriptor specifying what [ReceiptEditorScreen] edits.
class ReceiptEditorTarget {
  const ReceiptEditorTarget._({
    required this.kind,
    this.sectionId,
    this.itemId,
  });

  const ReceiptEditorTarget.header() : this._(kind: ReceiptTargetKind.header);

  const ReceiptEditorTarget.textSection(String sectionId)
      : this._(kind: ReceiptTargetKind.textSection, sectionId: sectionId);

  const ReceiptEditorTarget.sectionItem(String sectionId, {String? itemId})
      : this._(
          kind: ReceiptTargetKind.sectionItem,
          sectionId: sectionId,
          itemId: itemId,
        );

  final ReceiptTargetKind kind;
  final String? sectionId;
  final String? itemId;
}

/// Digital Receipt Slip editor screen for Header, Paragraph, and all 6 item types.
class ReceiptEditorScreen extends StatefulWidget {
  final ReceiptEditorTarget target;

  const ReceiptEditorScreen({super.key, required this.target});

  @override
  State<ReceiptEditorScreen> createState() => _ReceiptEditorScreenState();
}

class _ReceiptEditorScreenState extends State<ReceiptEditorScreen> {
  final _heroPrimaryCtrl = TextEditingController();
  final _heroSecondaryCtrl = TextEditingController();
  final _meta1Ctrl = TextEditingController();
  final _meta2Ctrl = TextEditingController();
  final _meta3Ctrl = TextEditingController();

  // Header contact items
  List<CvContactItem> _contacts = [];
  // Project bullets
  List<TextEditingController> _bulletCtrls = [];
  // Trailing line for entries section
  final _trailingLabelCtrl = TextEditingController();
  final _trailingItemsCtrl = TextEditingController();

  CvSection? _section;
  bool _isNew = false;

  @override
  void initState() {
    super.initState();
    final ws = context.read<CvWorkspaceProvider>();
    final master = ws.master;

    if (widget.target.kind == ReceiptTargetKind.header) {
      _heroPrimaryCtrl.text = master.header.name;
      _heroSecondaryCtrl.text = master.header.tagline;
      _contacts = master.header.contactItems.map((c) => c.copyWith()).toList();
      return;
    }

    _section =
        master.sections.where((s) => s.id == widget.target.sectionId).firstOrNull;
    final sec = _section;
    if (sec == null) return;

    if (widget.target.kind == ReceiptTargetKind.textSection) {
      _heroPrimaryCtrl.text = sec.title;
      _meta1Ctrl.text = sec.body;
      return;
    }

    final itemId = widget.target.itemId;
    _isNew = itemId == null;

    switch (sec.type) {
      case CvSectionType.text:
        break;
      case CvSectionType.skills:
        final row = itemId == null
            ? null
            : sec.rows.where((r) => r.id == itemId).firstOrNull;
        _heroPrimaryCtrl.text = row?.label ?? '';
        _meta1Ctrl.text = row?.content ?? '';
      case CvSectionType.entries:
        final ent = itemId == null
            ? null
            : sec.entries.where((e) => e.id == itemId).firstOrNull;
        _heroPrimaryCtrl.text = ent?.name ?? '';
        _heroSecondaryCtrl.text = ent?.duration ?? '';
        _meta1Ctrl.text = ent?.subtitle ?? '';
        _meta2Ctrl.text = ent?.linkLabel ?? (ent == null ? 'github' : '');
        _meta3Ctrl.text = ent?.link ?? '';
        final bullets = ent?.bullets ?? const [''];
        _bulletCtrls = (bullets.isEmpty ? const [''] : bullets)
            .map((b) => TextEditingController(text: b))
            .toList();
        _trailingLabelCtrl.text = sec.trailingLine.label;
        _trailingItemsCtrl.text = sec.trailingLine.items.join('\n');
      case CvSectionType.bulletList:
        final cert = itemId == null
            ? null
            : sec.certItems.where((c) => c.id == itemId).firstOrNull;
        _heroPrimaryCtrl.text = cert?.title ?? '';
        _heroSecondaryCtrl.text = cert?.meta ?? '';
        _meta1Ctrl.text = cert?.link ?? '';
      case CvSectionType.education:
        final edu = itemId == null
            ? null
            : sec.eduEntries.where((e) => e.id == itemId).firstOrNull;
        _heroPrimaryCtrl.text = edu?.name ?? '';
        _heroSecondaryCtrl.text = edu?.right ?? '';
        _meta1Ctrl.text = edu?.subtitle ?? '';
        _meta2Ctrl.text = edu?.rightSub ?? '';
      case CvSectionType.inlineList:
        final it = itemId == null
            ? null
            : sec.inlineItems.where((i) => i.id == itemId).firstOrNull;
        _heroPrimaryCtrl.text = it?.bold ?? '';
        _heroSecondaryCtrl.text = it?.rest ?? ' (Fluent)';
      case CvSectionType.reference:
        final ref = itemId == null
            ? null
            : sec.refItems.where((r) => r.id == itemId).firstOrNull;
        _heroPrimaryCtrl.text = ref?.name ?? '';
        _heroSecondaryCtrl.text = ref?.rest ?? '';
        _meta1Ctrl.text = ref?.details ?? '';
    }
  }

  @override
  void dispose() {
    _heroPrimaryCtrl.dispose();
    _heroSecondaryCtrl.dispose();
    _meta1Ctrl.dispose();
    _meta2Ctrl.dispose();
    _meta3Ctrl.dispose();
    _trailingLabelCtrl.dispose();
    _trailingItemsCtrl.dispose();
    for (final c in _bulletCtrls) {
      c.dispose();
    }
    super.dispose();
  }

  String _headerTitle() {
    if (widget.target.kind == ReceiptTargetKind.header) return 'Edit Header';
    final sec = _section;
    if (sec == null) return 'Edit Item';
    if (widget.target.kind == ReceiptTargetKind.textSection) {
      return 'Edit ${sec.title}';
    }
    final verb = _isNew ? 'New' : 'Edit';
    return switch (sec.type) {
      CvSectionType.text => '$verb Paragraph',
      CvSectionType.skills => '$verb Skill Row',
      CvSectionType.entries => '$verb Entry',
      CvSectionType.bulletList => '$verb Certification',
      CvSectionType.education => '$verb Education',
      CvSectionType.inlineList => '$verb Language',
      CvSectionType.reference => '$verb Reference',
    };
  }

  Future<void> _confirmDelete() async {
    final sec = _section;
    final itemId = widget.target.itemId;
    if (sec == null || itemId == null) return;

    final confirmed = await showAppAnimatedDialog<bool>(
      context: context,
      builder: (ctx) {
        final m = ctx.mono;
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Material(
              color: Colors.transparent,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: MonoSurface(
                  borderRadius: AppRadius.lg,
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'Delete Item?',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'This will remove the entry from Master CV.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, color: m.textSecondary),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => Navigator.of(ctx).pop(false),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: m.textPrimary,
                                side: BorderSide(color: m.borderStrong),
                                shape: const StadiumBorder(),
                              ),
                              child: const Text('Cancel'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: ElevatedButton(
                              onPressed: () => Navigator.of(ctx).pop(true),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: m.primary,
                                foregroundColor: m.onPrimary,
                                elevation: 0,
                                shape: const StadiumBorder(),
                              ),
                              child: const Text('Delete'),
                            ),
                          ),
                        ],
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

    if (confirmed != true || !mounted) return;
    final ws = context.read<CvWorkspaceProvider>();
    final updated = switch (sec.type) {
      CvSectionType.skills => sec.copyWith(
          rows: sec.rows.where((r) => r.id != itemId).toList(),
        ),
      CvSectionType.entries => sec.copyWith(
          entries: sec.entries.where((e) => e.id != itemId).toList(),
        ),
      CvSectionType.bulletList => sec.copyWith(
          certItems: sec.certItems.where((c) => c.id != itemId).toList(),
        ),
      CvSectionType.education => sec.copyWith(
          eduEntries: sec.eduEntries.where((e) => e.id != itemId).toList(),
        ),
      CvSectionType.inlineList => sec.copyWith(
          inlineItems: sec.inlineItems.where((i) => i.id != itemId).toList(),
        ),
      CvSectionType.reference => sec.copyWith(
          refItems: sec.refItems.where((r) => r.id != itemId).toList(),
        ),
      CvSectionType.text => sec,
    };
    ws.updateSection(updated);
    Navigator.of(context).pop();
    showAppToast(context, 'Entry deleted');
  }

  void _save() {
    final ws = context.read<CvWorkspaceProvider>();

    if (widget.target.kind == ReceiptTargetKind.header) {
      ws.updateHeader(
        CvHeader(
          name: _heroPrimaryCtrl.text.trim(),
          tagline: _heroSecondaryCtrl.text.trim(),
          contactItems: _contacts
              .where((c) => c.text.trim().isNotEmpty || c.link.trim().isNotEmpty)
              .toList(),
        ),
      );
      Navigator.of(context).pop();
      showAppToast(context, 'Header saved', type: AppToastType.success);
      return;
    }

    final sec = _section;
    if (sec == null) return;

    if (widget.target.kind == ReceiptTargetKind.textSection) {
      ws.updateSection(
        sec.copyWith(
          title: _heroPrimaryCtrl.text.trim().isEmpty
              ? sec.title
              : _heroPrimaryCtrl.text.trim(),
          body: _meta1Ctrl.text.trim(),
        ),
      );
      Navigator.of(context).pop();
      showAppToast(context, 'Summary saved', type: AppToastType.success);
      return;
    }

    final itemId = widget.target.itemId;
    late CvSection nextSec;

    switch (sec.type) {
      case CvSectionType.text:
        nextSec = sec;
      case CvSectionType.skills:
        final item = CvSkillRow(
          id: itemId,
          label: _heroPrimaryCtrl.text.trim(),
          content: _meta1Ctrl.text.trim(),
        );
        final rows = _isNew
            ? [...sec.rows, item]
            : sec.rows.map((r) => r.id == itemId ? item : r).toList();
        nextSec = sec.copyWith(rows: rows);

      case CvSectionType.entries:
        final entry = CvEntry(
          id: itemId,
          name: _heroPrimaryCtrl.text.trim().isEmpty
              ? 'Untitled Entry'
              : _heroPrimaryCtrl.text.trim(),
          duration: normalizeCvDateRange(_heroSecondaryCtrl.text),
          subtitle: _meta1Ctrl.text.trim(),
          linkLabel: _meta2Ctrl.text.trim(),
          link: _meta3Ctrl.text.trim(),
          bullets: _bulletCtrls
              .map((c) => c.text.trim())
              .where((s) => s.isNotEmpty)
              .toList(),
        );
        final entries = _isNew
            ? [entry, ...sec.entries]
            : sec.entries.map((e) => e.id == itemId ? entry : e).toList();
        final tlItems = _trailingItemsCtrl.text
            .split('\n')
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toList();
        nextSec = sec.copyWith(
          entries: entries,
          trailingLine: CvTrailingLine(
            label: _trailingLabelCtrl.text.trim().isEmpty
                ? 'Other'
                : _trailingLabelCtrl.text.trim(),
            items: tlItems,
          ),
        );

      case CvSectionType.bulletList:
        final cert = CvCertItem(
          id: itemId,
          title: _heroPrimaryCtrl.text.trim(),
          meta: _heroSecondaryCtrl.text.trim(),
          link: _meta1Ctrl.text.trim(),
        );
        final items = _isNew
            ? [...sec.certItems, cert]
            : sec.certItems.map((c) => c.id == itemId ? cert : c).toList();
        nextSec = sec.copyWith(certItems: items);

      case CvSectionType.education:
        final edu = CvEducationEntry(
          id: itemId,
          name: _heroPrimaryCtrl.text.trim(),
          right: _heroSecondaryCtrl.text.trim(),
          subtitle: _meta1Ctrl.text.trim(),
          rightSub: _meta2Ctrl.text.trim(),
        );
        final entries = _isNew
            ? [...sec.eduEntries, edu]
            : sec.eduEntries.map((e) => e.id == itemId ? edu : e).toList();
        nextSec = sec.copyWith(eduEntries: entries);

      case CvSectionType.inlineList:
        final it = CvInlineItem(
          id: itemId,
          bold: _heroPrimaryCtrl.text.trim(),
          rest: _heroSecondaryCtrl.text,
        );
        final items = _isNew
            ? [...sec.inlineItems, it]
            : sec.inlineItems.map((i) => i.id == itemId ? it : i).toList();
        nextSec = sec.copyWith(inlineItems: items);

      case CvSectionType.reference:
        final ref = CvReferenceItem(
          id: itemId,
          name: _heroPrimaryCtrl.text.trim(),
          rest: _heroSecondaryCtrl.text,
          details: _meta1Ctrl.text.trim(),
        );
        final items = _isNew
            ? [...sec.refItems, ref]
            : sec.refItems.map((r) => r.id == itemId ? ref : r).toList();
        nextSec = sec.copyWith(refItems: items);
    }

    ws.updateSection(nextSec);
    Navigator.of(context).pop();
    showAppToast(
      context,
      _isNew ? 'Added to CV' : 'Changes saved',
      type: AppToastType.success,
    );
  }

  @override
  Widget build(BuildContext context) {
    final m = context.mono;
    final canDelete =
        widget.target.kind == ReceiptTargetKind.sectionItem && !_isNew;

    return Scaffold(
      backgroundColor: m.bg,
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              children: [
                ReceiptHeaderBar(
                  title: _headerTitle(),
                  subtitle: 'Master Bank · Auto-syncs across Role Views',
                  trailing: canDelete
                      ? MonoCircleButton(
                          icon: Icons.delete_outline_rounded,
                          tooltip: 'Delete entry',
                          size: 38,
                          onTap: _confirmDelete,
                        )
                      : null,
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                    child: ReceiptSlipCard(
                      child: _buildSlipBody(m),
                    ),
                  ),
                ),
                ReceiptPrimaryButton(
                  label: _isNew ? 'Add to CV' : 'Save Changes',
                  icon: Icons.check_rounded,
                  onPressed: _save,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSlipBody(MonoTokens m) {
    if (widget.target.kind == ReceiptTargetKind.header) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _HeroFields(
            primaryCtrl: _heroPrimaryCtrl,
            primaryHint: 'FULL NAME',
            secondaryCtrl: _heroSecondaryCtrl,
            secondaryHint: 'Role & expertise tagline',
          ),
          const DashedReceiptDivider(),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'CONTACT ITEMS',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                  color: m.textSecondary,
                ),
              ),
              TextButton.icon(
                onPressed: () {
                  setState(() {
                    _contacts.add(CvContactItem(text: ''));
                  });
                },
                icon: const Icon(Icons.add_rounded, size: 16),
                label: const Text('Add Contact'),
                style: TextButton.styleFrom(foregroundColor: m.textPrimary),
              ),
            ],
          ),
          const SizedBox(height: 6),
          for (var i = 0; i < _contacts.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: MonoSurface(
                subtle: true,
                borderRadius: AppRadius.sm,
                padding: const EdgeInsets.all(10),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            initialValue: _contacts[i].text,
                            decoration: receiptBorderlessDecoration(
                              hintText: 'Display text (Phone, Email, LinkedIn)',
                            ),
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                            onChanged: (v) =>
                                _contacts[i] = _contacts[i].copyWith(text: v),
                          ),
                        ),
                        IconButton(
                          icon: Icon(Icons.close_rounded,
                              size: 16, color: m.textSecondary),
                          onPressed: () =>
                              setState(() => _contacts.removeAt(i)),
                        ),
                      ],
                    ),
                    const DashedReceiptDivider(verticalPadding: 6),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            initialValue: _contacts[i].link,
                            decoration: receiptBorderlessDecoration(
                              hintText: 'Optional URL (https:// or mailto:)',
                            ),
                            style: TextStyle(
                              fontSize: 12.5,
                              color: m.textSecondary,
                            ),
                            onChanged: (v) =>
                                _contacts[i] = _contacts[i].copyWith(link: v),
                          ),
                        ),
                        FilterChip(
                          label: const Text('Blue Link',
                              style: TextStyle(fontSize: 11.5)),
                          selected: _contacts[i].isHyperlink,
                          onSelected: (sel) => setState(() {
                            _contacts[i] = _contacts[i].copyWith(
                              style: sel ? 'hyperlink' : '',
                            );
                          }),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      );
    }

    final sec = _section;
    if (sec == null) return const SizedBox.shrink();

    if (widget.target.kind == ReceiptTargetKind.textSection) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _HeroFields(
            primaryCtrl: _heroPrimaryCtrl,
            primaryHint: 'SECTION HEADING',
          ),
          const DashedReceiptDivider(),
          Text(
            'PARAGRAPH BODY',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
              color: m.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _meta1Ctrl,
            maxLines: 7,
            style: const TextStyle(fontSize: 13.5, height: 1.45),
            decoration: receiptBorderlessDecoration(
              hintText: 'Write a concise career summary...',
            ),
          ),
        ],
      );
    }

    switch (sec.type) {
      case CvSectionType.text:
        return const SizedBox.shrink();
      case CvSectionType.skills:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _HeroFields(
              primaryCtrl: _heroPrimaryCtrl,
              primaryHint: 'Category (e.g. Languages)',
            ),
            const DashedReceiptDivider(),
            Text(
              'SKILLS LIST',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
                color: m.textSecondary,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _meta1Ctrl,
              maxLines: 4,
              style: const TextStyle(fontSize: 13.5, height: 1.45),
              decoration: receiptBorderlessDecoration(
                hintText: 'Python, C, C++, Flutter, Dart...',
              ),
            ),
          ],
        );

      case CvSectionType.entries:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _HeroFields(
              primaryCtrl: _heroPrimaryCtrl,
              primaryHint: 'Project or Role Title',
              secondaryCtrl: _heroSecondaryCtrl,
              secondaryHint: 'April 2025 – April 2026',
            ),
            const DashedReceiptDivider(),
            ReceiptKeyValueRow(
              label: 'Subtitle',
              value: TextField(
                controller: _meta1Ctrl,
                textAlign: TextAlign.right,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                decoration: receiptBorderlessDecoration(
                  hintText: 'University / Organization',
                ),
              ),
            ),
            ReceiptKeyValueRow(
              label: 'Link Label',
              value: TextField(
                controller: _meta2Ctrl,
                textAlign: TextAlign.right,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                decoration: receiptBorderlessDecoration(
                  hintText: 'github / demo',
                ),
              ),
            ),
            ReceiptKeyValueRow(
              label: 'Link URL',
              showBottomBorder: false,
              value: TextField(
                controller: _meta3Ctrl,
                textAlign: TextAlign.right,
                style: TextStyle(fontSize: 12.5, color: m.textSecondary),
                decoration: receiptBorderlessDecoration(
                  hintText: 'https://github.com/...',
                ),
              ),
            ),
            const DashedReceiptDivider(),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'BULLET POINTS',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                    color: m.textSecondary,
                  ),
                ),
                TextButton.icon(
                  onPressed: () {
                    setState(() {
                      _bulletCtrls.add(TextEditingController());
                    });
                  },
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: const Text('Add Bullet'),
                  style: TextButton.styleFrom(foregroundColor: m.textPrimary),
                ),
              ],
            ),
            for (var i = 0; i < _bulletCtrls.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: MonoSurface(
                  subtle: true,
                  borderRadius: AppRadius.sm,
                  padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 3, right: 8),
                        child: Text(
                          '•',
                          style: TextStyle(
                            fontSize: 14,
                            color: m.textSecondary,
                          ),
                        ),
                      ),
                      Expanded(
                        child: TextField(
                          controller: _bulletCtrls[i],
                          maxLines: null,
                          style: const TextStyle(fontSize: 13, height: 1.38),
                          decoration: receiptBorderlessDecoration(
                            hintText: 'Action verb + impact + tech...',
                          ),
                        ),
                      ),
                      IconButton(
                        icon: Icon(Icons.close_rounded,
                            size: 16, color: m.textSecondary),
                        onPressed: () {
                          setState(() {
                            _bulletCtrls[i].dispose();
                            _bulletCtrls.removeAt(i);
                          });
                        },
                      ),
                    ],
                  ),
                ),
              ),
            const DashedReceiptDivider(),
            Text(
              'TRAILING "OTHER" LINE (SECTION FOOTER)',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
                color: m.textSecondary,
              ),
            ),
            const SizedBox(height: 6),
            ReceiptKeyValueRow(
              label: 'Label',
              value: TextField(
                controller: _trailingLabelCtrl,
                textAlign: TextAlign.right,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                decoration: receiptBorderlessDecoration(hintText: 'Other'),
              ),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _trailingItemsCtrl,
              maxLines: 3,
              style: TextStyle(fontSize: 12.5, color: m.textSecondary),
              decoration: receiptBorderlessDecoration(
                hintText: 'One compact item per line',
              ),
            ),
          ],
        );

      case CvSectionType.bulletList:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _HeroFields(
              primaryCtrl: _heroPrimaryCtrl,
              primaryHint: 'Certification Title',
              secondaryCtrl: _heroSecondaryCtrl,
              secondaryHint: 'Issuer, Month Year',
            ),
            const DashedReceiptDivider(),
            ReceiptKeyValueRow(
              label: 'Verify URL',
              showBottomBorder: false,
              value: TextField(
                controller: _meta1Ctrl,
                textAlign: TextAlign.right,
                style: TextStyle(fontSize: 12.5, color: m.textSecondary),
                decoration: receiptBorderlessDecoration(
                  hintText: 'https://www.credly.com/...',
                ),
              ),
            ),
          ],
        );

      case CvSectionType.education:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _HeroFields(
              primaryCtrl: _heroPrimaryCtrl,
              primaryHint: 'Degree / Certificate Name',
              secondaryCtrl: _heroSecondaryCtrl,
              secondaryHint: 'Passing Year / Running',
            ),
            const DashedReceiptDivider(),
            ReceiptKeyValueRow(
              label: 'Institute',
              value: TextField(
                controller: _meta1Ctrl,
                textAlign: TextAlign.right,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                decoration: receiptBorderlessDecoration(
                  hintText: 'University / College',
                ),
              ),
            ),
            ReceiptKeyValueRow(
              label: 'Result',
              showBottomBorder: false,
              value: TextField(
                controller: _meta2Ctrl,
                textAlign: TextAlign.right,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                decoration: receiptBorderlessDecoration(
                  hintText: 'CGPA: 3.15 / 4.00',
                ),
              ),
            ),
          ],
        );

      case CvSectionType.inlineList:
        return _HeroFields(
          primaryCtrl: _heroPrimaryCtrl,
          primaryHint: 'Language (e.g. Bengali)',
          secondaryCtrl: _heroSecondaryCtrl,
          secondaryHint: ' (Native)',
        );

      case CvSectionType.reference:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _HeroFields(
              primaryCtrl: _heroPrimaryCtrl,
              primaryHint: 'Referee Name',
              secondaryCtrl: _heroSecondaryCtrl,
              secondaryHint: ' — Designation, University',
            ),
            const DashedReceiptDivider(),
            Text(
              'CONTACT DETAILS',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
                color: m.textSecondary,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _meta1Ctrl,
              maxLines: 2,
              style: const TextStyle(fontSize: 13),
              decoration: receiptBorderlessDecoration(
                hintText: 'Cell: +880...  |  Email: ...  |  Relation: ...',
              ),
            ),
          ],
        );
    }
  }
}

class _HeroFields extends StatelessWidget {
  const _HeroFields({
    required this.primaryCtrl,
    required this.primaryHint,
    this.secondaryCtrl,
    this.secondaryHint,
  });

  final TextEditingController primaryCtrl;
  final String primaryHint;
  final TextEditingController? secondaryCtrl;
  final String? secondaryHint;

  @override
  Widget build(BuildContext context) {
    final m = context.mono;
    return Column(
      children: [
        TextField(
          controller: primaryCtrl,
          textAlign: TextAlign.center,
          maxLines: null,
          style: const TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
          ),
          decoration: receiptBorderlessDecoration(
            hintText: primaryHint,
            hintStyle: TextStyle(
              color: m.textSecondary.withValues(alpha: 0.6),
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (secondaryCtrl != null) ...[
          const SizedBox(height: 6),
          TextField(
            controller: secondaryCtrl,
            textAlign: TextAlign.center,
            maxLines: null,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
              color: m.textSecondary,
            ),
            decoration: receiptBorderlessDecoration(
              hintText: secondaryHint ?? '',
              hintStyle: TextStyle(
                color: m.textSecondary.withValues(alpha: 0.55),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
