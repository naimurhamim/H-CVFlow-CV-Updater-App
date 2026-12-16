import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/cv_document.dart';
import '../providers/cv_workspace_provider.dart';
import '../screens/receipt_editor_screen.dart';
import '../theme/mono_tokens.dart';
import 'app_animations.dart';
import 'mono_surface.dart';

/// Opens Global Quick Search (`Search` / `Ctrl+K`) across all CV entities.
Future<void> showGlobalQuickSearch(
  BuildContext context, {
  Rect? originRect,
}) {
  return Navigator.of(context).push(
    BubbleRevealPageRoute<void>(
      originRect: originRect,
      originIcon: Icons.search_rounded,
      originIconEndTurns: 0.125,
      builder: (_) => const _GlobalQuickSearchPage(),
    ),
  );
}

class _SearchHit {
  const _SearchHit({
    required this.sectionTitle,
    required this.title,
    required this.subtitle,
    required this.onOpen,
  });

  final String sectionTitle;
  final String title;
  final String subtitle;
  final VoidCallback onOpen;
}

class _GlobalQuickSearchPage extends StatefulWidget {
  const _GlobalQuickSearchPage();

  @override
  State<_GlobalQuickSearchPage> createState() => _GlobalQuickSearchPageState();
}

class _GlobalQuickSearchPageState extends State<_GlobalQuickSearchPage> {
  final _queryCtrl = TextEditingController();

  @override
  void dispose() {
    _queryCtrl.dispose();
    super.dispose();
  }

  List<_SearchHit> _buildHits(BuildContext context, CvWorkspaceProvider ws) {
    final q = _queryCtrl.text.trim().toLowerCase();
    final hits = <_SearchHit>[];
    final doc = ws.master;

    if (q.isEmpty ||
        doc.header.name.toLowerCase().contains(q) ||
        doc.header.tagline.toLowerCase().contains(q)) {
      hits.add(
        _SearchHit(
          sectionTitle: 'HEADER',
          title: doc.header.name,
          subtitle: doc.header.tagline,
          onOpen: () => _openTarget(
            context,
            const ReceiptEditorTarget.header(),
          ),
        ),
      );
    }

    for (final sec in doc.sections) {
      switch (sec.type) {
        case CvSectionType.text:
          if (q.isEmpty ||
              sec.title.toLowerCase().contains(q) ||
              sec.body.toLowerCase().contains(q)) {
            hits.add(
              _SearchHit(
                sectionTitle: sec.title,
                title: sec.title,
                subtitle: sec.body,
                onOpen: () => _openTarget(
                  context,
                  ReceiptEditorTarget.textSection(sec.id),
                ),
              ),
            );
          }
        case CvSectionType.skills:
          for (final r in sec.rows) {
            if (q.isEmpty ||
                r.label.toLowerCase().contains(q) ||
                r.content.toLowerCase().contains(q)) {
              hits.add(
                _SearchHit(
                  sectionTitle: sec.title,
                  title: r.label,
                  subtitle: r.content,
                  onOpen: () => _openTarget(
                    context,
                    ReceiptEditorTarget.sectionItem(sec.id, itemId: r.id),
                  ),
                ),
              );
            }
          }
        case CvSectionType.entries:
          for (final e in sec.entries) {
            final blob =
                '${e.name} ${e.duration} ${e.subtitle} ${e.bullets.join(' ')}'
                    .toLowerCase();
            if (q.isEmpty || blob.contains(q)) {
              hits.add(
                _SearchHit(
                  sectionTitle: sec.title,
                  title: e.name,
                  subtitle: '${e.duration} · ${e.subtitle}',
                  onOpen: () => _openTarget(
                    context,
                    ReceiptEditorTarget.sectionItem(sec.id, itemId: e.id),
                  ),
                ),
              );
            }
          }
        case CvSectionType.bulletList:
          for (final c in sec.certItems) {
            if (q.isEmpty ||
                c.title.toLowerCase().contains(q) ||
                c.meta.toLowerCase().contains(q)) {
              hits.add(
                _SearchHit(
                  sectionTitle: sec.title,
                  title: c.title,
                  subtitle: c.meta,
                  onOpen: () => _openTarget(
                    context,
                    ReceiptEditorTarget.sectionItem(sec.id, itemId: c.id),
                  ),
                ),
              );
            }
          }
        case CvSectionType.education:
          for (final e in sec.eduEntries) {
            if (q.isEmpty ||
                e.name.toLowerCase().contains(q) ||
                e.subtitle.toLowerCase().contains(q)) {
              hits.add(
                _SearchHit(
                  sectionTitle: sec.title,
                  title: e.name,
                  subtitle: '${e.right} · ${e.rightSub}',
                  onOpen: () => _openTarget(
                    context,
                    ReceiptEditorTarget.sectionItem(sec.id, itemId: e.id),
                  ),
                ),
              );
            }
          }
        case CvSectionType.inlineList:
          for (final l in sec.inlineItems) {
            if (q.isEmpty ||
                l.bold.toLowerCase().contains(q) ||
                l.rest.toLowerCase().contains(q)) {
              hits.add(
                _SearchHit(
                  sectionTitle: sec.title,
                  title: l.bold,
                  subtitle: l.rest,
                  onOpen: () => _openTarget(
                    context,
                    ReceiptEditorTarget.sectionItem(sec.id, itemId: l.id),
                  ),
                ),
              );
            }
          }
        case CvSectionType.reference:
          for (final r in sec.refItems) {
            if (q.isEmpty ||
                r.name.toLowerCase().contains(q) ||
                r.details.toLowerCase().contains(q)) {
              hits.add(
                _SearchHit(
                  sectionTitle: sec.title,
                  title: r.name,
                  subtitle: r.rest,
                  onOpen: () => _openTarget(
                    context,
                    ReceiptEditorTarget.sectionItem(sec.id, itemId: r.id),
                  ),
                ),
              );
            }
          }
      }
    }
    return hits;
  }

  void _openTarget(BuildContext context, ReceiptEditorTarget target) {
    Navigator.of(context).pushReplacement(
      SlidePageRoute<void>(
        builder: (_) => ReceiptEditorScreen(target: target),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final m = context.mono;
    final ws = context.watch<CvWorkspaceProvider>();
    final hits = _buildHits(context, ws);
    final bottomPad = AppLayout.bottomSystemInset(context);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
              child: Container(
                color: m.bg.withValues(alpha: m.isDark ? 0.84 : 0.88),
              ),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _queryCtrl,
                          autofocus: true,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            hintText:
                                'Search projects, skills, certs, education...',
                            prefixIcon: Icon(Icons.search_rounded,
                                size: 19, color: m.textSecondary),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      MonoCircleButton(
                        icon: Icons.close_rounded,
                        onTap: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: hits.isEmpty
                      ? Center(
                          child: Text(
                            'No matching CV items',
                            style: TextStyle(color: m.textSecondary),
                          ),
                        )
                      : ListView.separated(
                          padding: EdgeInsets.fromLTRB(
                            16,
                            4,
                            16,
                            24 + bottomPad,
                          ),
                          itemCount: hits.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 8),
                          itemBuilder: (_, idx) {
                            final hit = hits[idx];
                            return BouncyTap(
                              onTap: hit.onOpen,
                              child: MonoSurface(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            hit.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 13.5,
                                            ),
                                          ),
                                          if (hit.subtitle.trim().isNotEmpty)
                                            Padding(
                                              padding:
                                                  const EdgeInsets.only(top: 2),
                                              child: Text(
                                                hit.subtitle,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: m.textSecondary,
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: m.surfaceSubtle,
                                        borderRadius: BorderRadius.circular(
                                            AppRadius.pill),
                                        border: Border.all(color: m.border),
                                      ),
                                      child: Text(
                                        hit.sectionTitle,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: m.textSecondary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
        ],
      ),
    );
  }
}
