import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

import '../models/cv_document.dart';
import '../providers/cv_workspace_provider.dart';
import '../services/cv_pdf_service.dart';
import '../theme/mono_tokens.dart';
import '../widgets/app_animations.dart';
import '../widgets/app_toast.dart';
import '../widgets/export_dialog.dart';
import '../widgets/mono_surface.dart';

/// Live interactive A4 Preview pane rendering genuine rasterized pages from the
/// Pure Dart PDF bytes (with clean widget paper fallback in headless tests).
class PreviewPane extends StatefulWidget {
  final double bottomPadding;

  const PreviewPane({
    super.key,
    this.bottomPadding = 24,
  });

  @override
  State<PreviewPane> createState() => _PreviewPaneState();
}

class _PreviewPaneState extends State<PreviewPane> {
  Uint8List? _lastPdfBytes;
  List<Uint8List>? _rasterPages;
  bool _rasterUnavailable = false;
  int _rasterSeq = 0;

  void _ensureRasterized(Uint8List? pdfBytes) {
    if (pdfBytes == null || identical(pdfBytes, _lastPdfBytes)) return;
    _lastPdfBytes = pdfBytes;
    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) {
      _rasterPages = null;
      _rasterUnavailable = true;
      return;
    }
    final seq = ++_rasterSeq;
    _rasterize(pdfBytes, seq);
  }

  Future<void> _rasterize(Uint8List bytes, int seq) async {
    try {
      final pngs = <Uint8List>[];
      await for (final page in Printing.raster(bytes, dpi: 140)) {
        pngs.add(await page.toPng());
      }
      if (!mounted || seq != _rasterSeq) return;
      setState(() {
        _rasterPages = pngs;
        _rasterUnavailable = false;
      });
    } catch (_) {
      if (!mounted || seq != _rasterSeq) return;
      setState(() {
        _rasterPages = null;
        _rasterUnavailable = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = context.mono;
    final ws = context.watch<CvWorkspaceProvider>();
    final pdfBytes = ws.previewPdfBytes;
    _ensureRasterized(pdfBytes);

    final pagesCount = ws.previewPageCount;
    final fitsOne = pagesCount <= 1;

    return Container(
      color: m.bgSubtle,
      child: Column(
        children: [
          // Single-Line Minimal Preview Toolbar
          Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            decoration: BoxDecoration(
              color: m.surface,
              border: Border(bottom: BorderSide(color: m.border)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: SlidingSegmentedPill(
                    items: const [
                      (label: 'CV1', icon: Icons.article_outlined),
                      (label: 'CV2', icon: Icons.badge_outlined),
                    ],
                    selectedIndex:
                        ws.activeLayout == CvLayoutStyle.cv1Modern ? 0 : 1,
                    onSelected: (i) {
                      ws.setLayout(i == 0
                          ? CvLayoutStyle.cv1Modern
                          : CvLayoutStyle.cv2Classic);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Tooltip(
                  message: 'Tap to cycle density (${ws.density.label})',
                  child: InkWell(
                    onTap: () {
                      final next = switch (ws.density) {
                        CvDensity.standard => CvDensity.compact,
                        CvDensity.compact => CvDensity.relaxed,
                        CvDensity.relaxed => CvDensity.standard,
                      };
                      ws.setDensity(next);
                      showAppToast(context, 'Density: ${next.label}');
                    },
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: fitsOne ? m.surfaceSubtle : m.primary,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        border: Border.all(color: m.borderStrong),
                      ),
                      child: Text(
                        '${switch (ws.density) {
                          CvDensity.compact => 'Cmp',
                          CvDensity.standard => 'Std',
                          CvDensity.relaxed => 'Rlx',
                        }} · ${pagesCount}p',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: fitsOne ? m.textPrimary : m.onPrimary,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                MonoCircleButton(
                  icon: Icons.print_outlined,
                  tooltip: 'Print CV',
                  size: 34,
                  onTap: pdfBytes == null
                      ? null
                      : () async {
                          try {
                            await Printing.layoutPdf(
                              onLayout: (_) async => pdfBytes,
                              name: ws.workspace.defaultExportBaseName,
                            );
                          } catch (e) {
                            if (context.mounted) {
                              showAppToast(
                                context,
                                'Print unavailable: $e',
                                type: AppToastType.error,
                              );
                            }
                          }
                        },
                ),
                const SizedBox(width: 6),
                MonoCircleButton(
                  icon: Icons.download_rounded,
                  tooltip: 'Export PDF / DOCX',
                  size: 34,
                  inverted: true,
                  onTap: () => showExportDialog(context),
                ),
              ],
            ),
          ),

          // Live A4 Paper Stage
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(16, 16, 16, widget.bottomPadding),
              children: [
                if (_rasterPages != null && _rasterPages!.isNotEmpty)
                  for (var i = 0; i < _rasterPages!.length; i++) ...[
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 680),
                        child: RepaintBoundary(
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              border: Border.all(color: m.borderStrong),
                              boxShadow: [
                                BoxShadow(
                                  color: m.glassShadow,
                                  blurRadius: 20,
                                  offset: const Offset(0, 8),
                                ),
                              ],
                            ),
                            child: Image.memory(
                              _rasterPages![i],
                              fit: BoxFit.contain,
                              gaplessPlayback: true,
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (i < _rasterPages!.length - 1) const SizedBox(height: 16),
                  ]
                else if (_rasterUnavailable || ws.previewLoading || pdfBytes == null)
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 680),
                      child: _FallbackPaperPreview(
                        doc: ws.resolvedDoc,
                        layout: ws.activeLayout,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Crisp pure-Flutter paper preview fallback used during initial frame or headless tests.
class _FallbackPaperPreview extends StatelessWidget {
  const _FallbackPaperPreview({
    required this.doc,
    required this.layout,
  });

  final CvDocument doc;
  final CvLayoutStyle layout;

  @override
  Widget build(BuildContext context) {
    final h = doc.header;
    final c = deriveClassicContact(h);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: const Color(0xFFD0D0D5)),
      ),
      child: DefaultTextStyle(
        style: const TextStyle(
          color: Color(0xFF111111),
          fontSize: 11.5,
          height: 1.35,
          fontFamily: 'Roboto',
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (layout == CvLayoutStyle.cv2Classic)
              const Text(
                'CURRICULUM VITAE',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
            Text(
              h.name,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            if (layout == CvLayoutStyle.cv1Modern) ...[
              if (h.tagline.isNotEmpty)
                Text(h.tagline, textAlign: TextAlign.center),
              const SizedBox(height: 3),
              Text(
                h.contactItems
                    .map((e) => e.text.trim())
                    .where((e) => e.isNotEmpty)
                    .join('  |  '),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 10.5),
              ),
            ] else ...[
              const SizedBox(height: 6),
              if (c.address.isNotEmpty || c.phone.isNotEmpty)
                Text('Address: ${c.address}   Mobile: ${c.phone}'),
              if (c.email.isNotEmpty) Text('E-Mail: ${c.email}'),
            ],
            for (final sec in doc.sections.where((s) => s.visible)) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.only(bottom: 2),
                decoration: const BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: Color(0xFF111111), width: 1),
                  ),
                ),
                child: Text(
                  sec.title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              if (sec.type == CvSectionType.text) Text(sec.body),
              if (sec.type == CvSectionType.skills)
                for (final r in sec.rows.where((x) => x.visible))
                  Text('${r.label}: ${r.content}'),
              if (sec.type == CvSectionType.entries)
                for (final e in sec.entries.where((x) => x.visible))
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                e.name,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700),
                              ),
                            ),
                            Text(e.duration, style: const TextStyle(fontSize: 10.5)),
                          ],
                        ),
                        if (e.subtitle.isNotEmpty) Text(e.subtitle),
                      ],
                    ),
                  ),
            ],
          ],
        ),
      ),
    );
  }
}
