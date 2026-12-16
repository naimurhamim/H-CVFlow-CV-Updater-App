import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/cv_document.dart';

/// Pure Dart offline PDF generator for CV1 (Modern ATS) and CV2 (Classic).
/// Runs cleanly on Android, Windows, and headless tests with zero MS Word dependency.
class CvPdfService {
  static pw.Font? _regular;
  static pw.Font? _bold;
  static pw.Font? _italic;
  static pw.Font? _boldItalic;

  @visibleForTesting
  static void preloadFontsFromBytes({
    required Uint8List regular,
    required Uint8List bold,
    required Uint8List italic,
    required Uint8List boldItalic,
  }) {
    _regular = pw.Font.ttf(ByteData.sublistView(regular));
    _bold = pw.Font.ttf(ByteData.sublistView(bold));
    _italic = pw.Font.ttf(ByteData.sublistView(italic));
    _boldItalic = pw.Font.ttf(ByteData.sublistView(boldItalic));
  }

  static Future<void> _ensureFontsLoaded() async {
    if (_regular != null &&
        _bold != null &&
        _italic != null &&
        _boldItalic != null) {
      return;
    }
    try {
      final reg = await rootBundle.load('assets/fonts/roboto-regular.ttf');
      final bold = await rootBundle.load('assets/fonts/roboto-bold.ttf');
      final ital = await rootBundle.load('assets/fonts/roboto-italic.ttf');
      final boldItal =
          await rootBundle.load('assets/fonts/roboto-bolditalic.ttf');
      _regular = pw.Font.ttf(reg);
      _bold = pw.Font.ttf(bold);
      _italic = pw.Font.ttf(ital);
      _boldItalic = pw.Font.ttf(boldItal);
    } catch (_) {
      _regular ??= pw.Font.helvetica();
      _bold ??= pw.Font.helveticaBold();
      _italic ??= pw.Font.helveticaOblique();
      _boldItalic ??= pw.Font.helveticaBoldOblique();
    }
  }

  /// Generates A4 PDF bytes and exact page count for [doc].
  static Future<({Uint8List bytes, int pageCount})> generatePdf(
    CvDocument doc, {
    required CvLayoutStyle layout,
    required CvDensity density,
    Uint8List? profileBytes,
    Uint8List? signatureBytes,
  }) async {
    await _ensureFontsLoaded();

    final baseSize = switch (density) {
      CvDensity.compact => 9.0,
      CvDensity.standard => 9.8,
      CvDensity.relaxed => 10.6,
    };
    final marginH = switch (density) {
      CvDensity.compact => 32.0,
      CvDensity.standard => 40.0,
      CvDensity.relaxed => 48.0,
    };
    final marginV = switch (density) {
      CvDensity.compact => 26.0,
      CvDensity.standard => 34.0,
      CvDensity.relaxed => 42.0,
    };
    final sectionGap = switch (density) {
      CvDensity.compact => 7.0,
      CvDensity.standard => 10.0,
      CvDensity.relaxed => 13.0,
    };
    final itemGap = switch (density) {
      CvDensity.compact => 3.5,
      CvDensity.standard => 5.5,
      CvDensity.relaxed => 7.5,
    };

    final theme = pw.ThemeData.withFont(
      base: _regular!,
      bold: _bold!,
      italic: _italic!,
      boldItalic: _boldItalic!,
    );

    final pdfDoc = pw.Document(
      theme: theme,
      title: doc.header.name.isEmpty ? 'CV' : doc.header.name,
      author: doc.header.name,
      creator: 'H-CVFlow',
    );

    final effectiveProfile = profileBytes ?? doc.images.profileBytes;
    final effectiveSignature = signatureBytes ?? doc.images.signatureBytes;

    final widgets = layout == CvLayoutStyle.cv1Modern
        ? _buildCv1Widgets(
            doc,
            baseSize: baseSize,
            sectionGap: sectionGap,
            itemGap: itemGap,
          )
        : _buildCv2Widgets(
            doc,
            baseSize: baseSize,
            sectionGap: sectionGap,
            itemGap: itemGap,
            profileBytes: effectiveProfile,
            signatureBytes: effectiveSignature,
          );

    pdfDoc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: pw.EdgeInsets.symmetric(
          horizontal: marginH,
          vertical: marginV,
        ),
        build: (_) => widgets,
      ),
    );

    final bytes = await pdfDoc.save();
    final pageCount = pdfDoc.document.pdfPageList.pages.length;
    return (bytes: bytes, pageCount: pageCount);
  }

  static const PdfColor _black = PdfColors.black;
  static final PdfColor _linkBlue = PdfColor.fromHex('0563C1');
  static final PdfColor _bracketBlue = PdfColor.fromHex('0070C0');

  static pw.MemoryImage? _safeImage(Uint8List? bytes) {
    if (bytes == null || bytes.isEmpty) return null;
    try {
      return pw.MemoryImage(bytes);
    } catch (_) {
      return null;
    }
  }

  // ==================== CV1: MODERN ATS ====================

  static List<pw.Widget> _buildCv1Widgets(
    CvDocument doc, {
    required double baseSize,
    required double sectionGap,
    required double itemGap,
  }) {
    final out = <pw.Widget>[];
    final h = doc.header;

    if (h.name.trim().isNotEmpty) {
      out.add(
        pw.Center(
          child: pw.Text(
            h.name.trim(),
            style: pw.TextStyle(
              fontSize: baseSize + 6.0,
              fontWeight: pw.FontWeight.bold,
              color: _black,
            ),
          ),
        ),
      );
      out.add(pw.SizedBox(height: 2.5));
    }

    if (h.tagline.trim().isNotEmpty) {
      out.add(
        pw.Center(
          child: pw.Text(
            h.tagline.trim(),
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(fontSize: baseSize, color: _black),
          ),
        ),
      );
      out.add(pw.SizedBox(height: 3));
    }

    final validContacts =
        h.contactItems.where((c) => c.text.trim().isNotEmpty).toList();
    if (validContacts.isNotEmpty) {
      final contactSpans = <pw.Widget>[];
      for (var i = 0; i < validContacts.length; i++) {
        if (i > 0) {
          contactSpans.add(
            pw.Text(
              '  |  ',
              style: pw.TextStyle(fontSize: baseSize - 0.5, color: _black),
            ),
          );
        }
        final item = validContacts[i];
        final link = normalizeCvUrl(item.link);
        if (link.isNotEmpty) {
          contactSpans.add(
            pw.UrlLink(
              destination: link,
              child: pw.Text(
                item.text.trim(),
                style: item.isHyperlink
                    ? pw.TextStyle(
                        fontSize: baseSize - 0.5,
                        color: _linkBlue,
                        decoration: pw.TextDecoration.underline,
                      )
                    : pw.TextStyle(fontSize: baseSize - 0.5, color: _black),
              ),
            ),
          );
        } else {
          contactSpans.add(
            pw.Text(
              item.text.trim(),
              style: pw.TextStyle(fontSize: baseSize - 0.5, color: _black),
            ),
          );
        }
      }
      out.add(
        pw.Center(
          child: pw.Wrap(
            alignment: pw.WrapAlignment.center,
            crossAxisAlignment: pw.WrapCrossAlignment.center,
            children: contactSpans,
          ),
        ),
      );
    }

    for (final sec in doc.sections) {
      if (!sec.visible) continue;
      final title = sec.title.trim();
      if (title.isNotEmpty) {
        out.add(pw.SizedBox(height: sectionGap));
        out.add(_sectionHeading(title, baseSize + 1.0));
        out.add(pw.SizedBox(height: 4));
      }

      switch (sec.type) {
        case CvSectionType.text:
          if (sec.body.trim().isNotEmpty) {
            out.add(
              pw.Text(
                sec.body.trim(),
                style: pw.TextStyle(
                  fontSize: baseSize,
                  lineSpacing: 2.0,
                  color: _black,
                ),
              ),
            );
          }
        case CvSectionType.skills:
          for (final row in sec.rows.where((r) => r.visible)) {
            if (row.label.trim().isEmpty && row.content.trim().isEmpty) {
              continue;
            }
            out.add(
              pw.Padding(
                padding: pw.EdgeInsets.only(bottom: itemGap * 0.45),
                child: pw.RichText(
                  text: pw.TextSpan(
                    style: pw.TextStyle(fontSize: baseSize, color: _black),
                    children: [
                      if (row.label.trim().isNotEmpty)
                        pw.TextSpan(
                          text: '${row.label.trim()}:  ',
                          style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                        ),
                      pw.TextSpan(text: row.content.trim()),
                    ],
                  ),
                ),
              ),
            );
          }
        case CvSectionType.entries:
          for (final ent in sec.entries.where((e) => e.visible)) {
            out.add(pw.SizedBox(height: itemGap * 0.65));
            final link = normalizeCvUrl(ent.link);
            final linkLabel = ent.linkLabel.trim();
            final titleParts = <pw.Widget>[
              pw.Text(
                ent.name.trim(),
                style: pw.TextStyle(
                  fontSize: baseSize,
                  fontWeight: pw.FontWeight.bold,
                  color: _black,
                ),
              ),
            ];
            if (link.isNotEmpty && linkLabel.isNotEmpty) {
              titleParts.add(pw.SizedBox(width: 5));
              titleParts.add(_bracketUrlLink(link, linkLabel, baseSize));
            } else if (link.isNotEmpty) {
              titleParts[0] = pw.UrlLink(
                destination: link,
                child: pw.Text(
                  ent.name.trim(),
                  style: pw.TextStyle(
                    fontSize: baseSize,
                    fontWeight: pw.FontWeight.bold,
                    color: _linkBlue,
                    decoration: pw.TextDecoration.underline,
                  ),
                ),
              );
            }

            final duration = normalizeCvDateRange(ent.duration);
            out.add(
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Expanded(
                    child: pw.Wrap(
                      crossAxisAlignment: pw.WrapCrossAlignment.center,
                      children: titleParts,
                    ),
                  ),
                  if (duration.isNotEmpty)
                    pw.Padding(
                      padding: const pw.EdgeInsets.only(left: 10),
                      child: pw.Text(
                        duration,
                        style: pw.TextStyle(fontSize: baseSize, color: _black),
                      ),
                    ),
                ],
              ),
            );

            if (ent.subtitle.trim().isNotEmpty) {
              out.add(
                pw.Padding(
                  padding: const pw.EdgeInsets.only(top: 1, bottom: 2),
                  child: pw.Text(
                    ent.subtitle.trim(),
                    style: pw.TextStyle(fontSize: baseSize, color: _black),
                  ),
                ),
              );
            }

            for (final bullet in ent.bullets) {
              final txt = bullet.trim();
              if (txt.isEmpty) continue;
              out.add(_bulletLine(pw.Text(txt, style: pw.TextStyle(fontSize: baseSize, color: _black, lineSpacing: 1.4))));
            }
          }

          final tlItems = sec.trailingLine.items
              .map((e) => e.trim())
              .where((e) => e.isNotEmpty)
              .toList();
          if (tlItems.isNotEmpty) {
            out.add(pw.SizedBox(height: itemGap * 0.6));
            out.add(
              pw.RichText(
                text: pw.TextSpan(
                  style: pw.TextStyle(fontSize: baseSize, color: _black),
                  children: [
                    pw.TextSpan(
                      text: '${sec.trailingLine.label.trim()}:  ',
                      style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                    ),
                    pw.TextSpan(text: tlItems.join('  |  ')),
                  ],
                ),
              ),
            );
          }

        case CvSectionType.bulletList:
          for (final item in sec.certItems.where((i) => i.visible)) {
            if (item.title.trim().isEmpty) continue;
            final link = normalizeCvUrl(item.link);
            final rowChildren = <pw.Widget>[
              pw.RichText(
                text: pw.TextSpan(
                  style: pw.TextStyle(fontSize: baseSize, color: _black),
                  children: [
                    pw.TextSpan(
                      text: item.title.trim(),
                      style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                    ),
                    if (item.meta.trim().isNotEmpty)
                      pw.TextSpan(text: ' \u2014 ${item.meta.trim()}  '),
                  ],
                ),
              ),
              if (link.isNotEmpty) _bracketUrlLink(link, 'verify', baseSize),
            ];
            out.add(
              _bulletLine(
                pw.Wrap(
                  crossAxisAlignment: pw.WrapCrossAlignment.center,
                  children: rowChildren,
                ),
              ),
            );
          }

        case CvSectionType.education:
          final visibleEdu = sec.eduEntries.where((e) => e.visible).toList();
          for (var i = 0; i < visibleEdu.length; i++) {
            final ent = visibleEdu[i];
            out.add(
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(
                    child: pw.Text(
                      ent.name.trim(),
                      style: pw.TextStyle(
                        fontSize: baseSize,
                        fontWeight: pw.FontWeight.bold,
                        color: _black,
                      ),
                    ),
                  ),
                  if (ent.right.trim().isNotEmpty)
                    pw.Padding(
                      padding: const pw.EdgeInsets.only(left: 10),
                      child: pw.Text(
                        ent.right.trim(),
                        style: pw.TextStyle(fontSize: baseSize, color: _black),
                      ),
                    ),
                ],
              ),
            );
            if (ent.subtitle.trim().isNotEmpty ||
                ent.rightSub.trim().isNotEmpty) {
              out.add(
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Expanded(
                      child: pw.Text(
                        ent.subtitle.trim(),
                        style: pw.TextStyle(fontSize: baseSize, color: _black),
                      ),
                    ),
                    if (ent.rightSub.trim().isNotEmpty)
                      pw.Padding(
                        padding: const pw.EdgeInsets.only(left: 10),
                        child: pw.Text(
                          ent.rightSub.trim(),
                          style: pw.TextStyle(fontSize: baseSize, color: _black),
                        ),
                      ),
                  ],
                ),
              );
            }
            if (i < visibleEdu.length - 1) {
              out.add(pw.SizedBox(height: itemGap));
            }
          }

        case CvSectionType.inlineList:
          final items = sec.inlineItems.where((i) => i.visible).toList();
          if (items.isNotEmpty) {
            final spans = <pw.InlineSpan>[];
            for (var i = 0; i < items.length; i++) {
              if (i > 0) spans.add(const pw.TextSpan(text: '  |  '));
              final it = items[i];
              if (it.bold.trim().isNotEmpty) {
                spans.add(
                  pw.TextSpan(
                    text: it.bold.trim(),
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                  ),
                );
              }
              if (it.rest.isNotEmpty) {
                spans.add(pw.TextSpan(text: it.rest));
              }
            }
            out.add(
              pw.RichText(
                text: pw.TextSpan(
                  style: pw.TextStyle(fontSize: baseSize, color: _black),
                  children: spans,
                ),
              ),
            );
          }

        case CvSectionType.reference:
          final refs = sec.refItems.where((r) => r.visible).toList();
          for (var i = 0; i < refs.length; i++) {
            final r = refs[i];
            if (i > 0) out.add(pw.SizedBox(height: itemGap));
            out.add(
              pw.RichText(
                text: pw.TextSpan(
                  style: pw.TextStyle(fontSize: baseSize, color: _black),
                  children: [
                    if (r.name.trim().isNotEmpty)
                      pw.TextSpan(
                        text: r.name.trim(),
                        style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                      ),
                    if (r.rest.isNotEmpty) pw.TextSpan(text: r.rest),
                  ],
                ),
              ),
            );
            if (r.details.trim().isNotEmpty) {
              out.add(
                pw.Padding(
                  padding: const pw.EdgeInsets.only(top: 1.5),
                  child: pw.Text(
                    r.details.trim(),
                    style: pw.TextStyle(fontSize: baseSize, color: _black),
                  ),
                ),
              );
            }
          }
      }
    }

    return out;
  }

  // ==================== CV2: CLASSIC WITH PHOTO + SIGNATURE ====================

  static List<pw.Widget> _buildCv2Widgets(
    CvDocument doc, {
    required double baseSize,
    required double sectionGap,
    required double itemGap,
    Uint8List? profileBytes,
    Uint8List? signatureBytes,
  }) {
    final out = <pw.Widget>[];
    final h = doc.header;

    out.add(
      pw.Center(
        child: pw.Text(
          'CURRICULUM VITAE',
          style: pw.TextStyle(
            fontSize: baseSize + 6.0,
            fontWeight: pw.FontWeight.bold,
            color: _black,
          ),
        ),
      ),
    );
    if (h.name.trim().isNotEmpty) {
      out.add(pw.SizedBox(height: 2));
      out.add(
        pw.Center(
          child: pw.Text(
            h.name.trim(),
            style: pw.TextStyle(
              fontSize: baseSize + 4.0,
              fontWeight: pw.FontWeight.bold,
              color: _black,
            ),
          ),
        ),
      );
    }
    out.add(pw.SizedBox(height: 8));

    final contact = deriveClassicContact(h);
    final profileImg = _safeImage(profileBytes);

    out.add(
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                if (contact.address.isNotEmpty || contact.phone.isNotEmpty)
                  pw.Padding(
                    padding: const pw.EdgeInsets.only(bottom: 2.5),
                    child: pw.RichText(
                      text: pw.TextSpan(
                        style: pw.TextStyle(fontSize: baseSize, color: _black),
                        children: [
                          if (contact.address.isNotEmpty) ...[
                            pw.TextSpan(
                              text: 'Address: ',
                              style:
                                  pw.TextStyle(fontWeight: pw.FontWeight.bold),
                            ),
                            pw.TextSpan(text: contact.address),
                          ],
                          if (contact.phone.isNotEmpty) ...[
                            if (contact.address.isNotEmpty)
                              const pw.TextSpan(text: '    '),
                            pw.TextSpan(
                              text: 'Mobile No: ',
                              style:
                                  pw.TextStyle(fontWeight: pw.FontWeight.bold),
                            ),
                            pw.TextSpan(text: contact.phone),
                          ],
                        ],
                      ),
                    ),
                  ),
                if (contact.email.isNotEmpty)
                  _classicContactRow(
                    'E-Mail',
                    contact.email,
                    baseSize,
                    destination: 'mailto:${contact.email}',
                  ),
                if (contact.linkedin.isNotEmpty)
                  _classicContactRow(
                    'LinkedIn',
                    contact.linkedin,
                    baseSize,
                    destination: normalizeCvUrl(contact.linkedin),
                    asBlueLink: true,
                  ),
                if (contact.portfolio.isNotEmpty)
                  _classicContactRow(
                    'Portfolio',
                    contact.portfolio,
                    baseSize,
                    destination: normalizeCvUrl(contact.portfolio),
                    asBlueLink: true,
                  ),
              ],
            ),
          ),
          if (profileImg != null)
            pw.Container(
              width: 86,
              height: 100,
              margin: const pw.EdgeInsets.only(left: 12),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.grey400, width: 0.7),
              ),
              child: pw.Image(profileImg, fit: pw.BoxFit.cover),
            ),
        ],
      ),
    );

    for (final sec in doc.sections) {
      if (!sec.visible) continue;
      var title = sec.title.trim();
      if (sec.type == CvSectionType.reference) {
        final count = sec.refItems.where((r) => r.visible).length;
        var base = title;
        while (base.endsWith(')') && base.contains('(')) {
          base = base.substring(0, base.lastIndexOf('(')).trim();
        }
        title = count > 0 ? '$base ($count)' : base;
      }

      if (title.isNotEmpty) {
        out.add(pw.SizedBox(height: sectionGap));
        out.add(_sectionHeading(title, baseSize + 1.5));
        out.add(pw.SizedBox(height: 4));
      }

      switch (sec.type) {
        case CvSectionType.text:
          if (sec.body.trim().isNotEmpty) {
            out.add(
              pw.Text(
                sec.body.trim(),
                style: pw.TextStyle(fontSize: baseSize, color: _black),
              ),
            );
          }
        case CvSectionType.skills:
          for (final row in sec.rows.where((r) => r.visible)) {
            if (row.label.trim().isEmpty && row.content.trim().isEmpty) {
              continue;
            }
            out.add(
              _bulletLine(
                pw.RichText(
                  text: pw.TextSpan(
                    style: pw.TextStyle(fontSize: baseSize, color: _black),
                    children: [
                      if (row.label.trim().isNotEmpty)
                        pw.TextSpan(
                          text: '${row.label.trim()}: ',
                          style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                        ),
                      pw.TextSpan(text: row.content.trim()),
                    ],
                  ),
                ),
              ),
            );
          }
        case CvSectionType.entries:
          for (final ent in sec.entries.where((e) => e.visible)) {
            final link = normalizeCvUrl(ent.link);
            final label = ent.linkLabel.trim();
            out.add(
              _bulletLine(
                pw.Wrap(
                  crossAxisAlignment: pw.WrapCrossAlignment.center,
                  children: [
                    pw.Text(
                      ent.name.trim(),
                      style: pw.TextStyle(
                        fontSize: baseSize,
                        fontWeight: pw.FontWeight.bold,
                        color: _black,
                      ),
                    ),
                    if (link.isNotEmpty && label.isNotEmpty) ...[
                      pw.SizedBox(width: 5),
                      _bracketUrlLink(link, label, baseSize),
                    ],
                  ],
                ),
              ),
            );
            final metaParts = [
              if (ent.duration.trim().isNotEmpty)
                normalizeCvDateRange(ent.duration),
              if (ent.subtitle.trim().isNotEmpty) ent.subtitle.trim(),
            ];
            if (metaParts.isNotEmpty) {
              out.add(
                pw.Padding(
                  padding: const pw.EdgeInsets.only(left: 16, bottom: 2),
                  child: pw.Text(
                    metaParts.join(' | '),
                    style: pw.TextStyle(
                      fontSize: baseSize - 0.5,
                      fontStyle: pw.FontStyle.italic,
                      color: _black,
                    ),
                  ),
                ),
              );
            }
            for (final b in ent.bullets) {
              final txt = b.trim();
              if (txt.isEmpty) continue;
              out.add(
                pw.Padding(
                  padding: const pw.EdgeInsets.only(left: 14),
                  child: _bulletLine(
                    pw.Text(
                      txt,
                      style: pw.TextStyle(fontSize: baseSize, color: _black),
                    ),
                    bulletChar: '-',
                  ),
                ),
              );
            }
          }
          final tlItems = sec.trailingLine.items
              .map((e) => e.trim())
              .where((e) => e.isNotEmpty)
              .toList();
          if (tlItems.isNotEmpty) {
            out.add(
              _bulletLine(
                pw.Text(
                  '${sec.trailingLine.label.trim()} Projects',
                  style: pw.TextStyle(
                    fontSize: baseSize,
                    fontWeight: pw.FontWeight.bold,
                    color: _black,
                  ),
                ),
              ),
            );
            for (final it in tlItems) {
              out.add(
                pw.Padding(
                  padding: const pw.EdgeInsets.only(left: 14),
                  child: _bulletLine(
                    pw.Text(
                      it,
                      style: pw.TextStyle(fontSize: baseSize, color: _black),
                    ),
                    bulletChar: '-',
                  ),
                ),
              );
            }
          }
        case CvSectionType.bulletList:
          for (final it in sec.certItems.where((i) => i.visible)) {
            if (it.title.trim().isEmpty) continue;
            final link = normalizeCvUrl(it.link);
            out.add(
              _bulletLine(
                pw.Wrap(
                  crossAxisAlignment: pw.WrapCrossAlignment.center,
                  children: [
                    pw.RichText(
                      text: pw.TextSpan(
                        style: pw.TextStyle(fontSize: baseSize, color: _black),
                        children: [
                          pw.TextSpan(
                            text: it.title.trim(),
                            style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                          ),
                          if (it.meta.trim().isNotEmpty)
                            pw.TextSpan(text: ', ${it.meta.trim()}  '),
                        ],
                      ),
                    ),
                    if (link.isNotEmpty)
                      pw.UrlLink(
                        destination: link,
                        child: pw.Text(
                          '(verify Link)',
                          style: pw.TextStyle(
                            fontSize: baseSize,
                            color: _linkBlue,
                            decoration: pw.TextDecoration.underline,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          }
        case CvSectionType.education:
          final vis = sec.eduEntries.where((e) => e.visible).toList();
          for (var i = 0; i < vis.length; i++) {
            final ent = vis[i];
            out.add(
              pw.Padding(
                padding: const pw.EdgeInsets.only(top: 3, bottom: 1.5),
                child: pw.Text(
                  '${i + 1}. ${ent.name.trim()}',
                  style: pw.TextStyle(
                    fontSize: baseSize,
                    fontWeight: pw.FontWeight.bold,
                    color: _black,
                  ),
                ),
              ),
            );
            void subRow(String label, String val) {
              if (val.trim().isEmpty) return;
              out.add(
                pw.Padding(
                  padding: const pw.EdgeInsets.only(left: 18, bottom: 1),
                  child: pw.RichText(
                    text: pw.TextSpan(
                      style: pw.TextStyle(fontSize: baseSize, color: _black),
                      children: [
                        pw.TextSpan(
                          text: '$label: ',
                          style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                        ),
                        pw.TextSpan(text: val.trim()),
                      ],
                    ),
                  ),
                ),
              );
            }

            subRow('Institute', ent.subtitle);
            subRow('Passing Year', ent.right);
            subRow('Result', ent.rightSub);
          }
        case CvSectionType.inlineList:
          for (final it in sec.inlineItems.where((i) => i.visible)) {
            final cleanRest = it.rest
                .trim()
                .replaceAll('(', '')
                .replaceAll(')', '')
                .trim();
            out.add(
              _bulletLine(
                pw.RichText(
                  text: pw.TextSpan(
                    style: pw.TextStyle(fontSize: baseSize, color: _black),
                    children: [
                      if (it.bold.trim().isNotEmpty)
                        pw.TextSpan(
                          text: it.bold.trim(),
                          style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                        ),
                      if (cleanRest.isNotEmpty)
                        pw.TextSpan(text: ' \u2013 $cleanRest'),
                    ],
                  ),
                ),
              ),
            );
          }
        case CvSectionType.reference:
          final refs = sec.refItems.where((r) => r.visible).toList();
          for (var i = 0; i < refs.length; i++) {
            final r = refs[i];
            if (i > 0) out.add(pw.SizedBox(height: itemGap));
            out.add(
              pw.Text(
                r.name.trim(),
                style: pw.TextStyle(
                  fontSize: baseSize,
                  fontWeight: pw.FontWeight.bold,
                  color: _black,
                ),
              ),
            );
            final restPieces = r.rest
                .trim()
                .replaceFirst(RegExp(r'^[\u2014\u2013\-]+'), '')
                .split(',')
                .map((s) => s.trim())
                .where((s) => s.isNotEmpty);
            for (final piece in restPieces) {
              out.add(
                pw.Text(
                  piece,
                  style: pw.TextStyle(fontSize: baseSize, color: _black),
                ),
              );
            }
            final detailPieces = r.details
                .split('|')
                .map((s) => s.trim())
                .where((s) => s.isNotEmpty);
            for (final piece in detailPieces) {
              out.add(
                pw.Text(
                  piece,
                  style: pw.TextStyle(fontSize: baseSize, color: _black),
                ),
              );
            }
          }
      }
    }

    // Declaration + Signature Footer
    out.add(pw.SizedBox(height: 12));
    out.add(
      pw.Text(
        'I, the undersigned, declare that the information provided in this CV is true to the best of my belief and knowledge and correctly describes myself.',
        style: pw.TextStyle(fontSize: baseSize, color: _black),
      ),
    );
    out.add(pw.SizedBox(height: 14));
    final sigImg = _safeImage(signatureBytes);
    out.add(
      pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: [
            if (sigImg != null)
              pw.Container(
                width: 105,
                height: 36,
                margin: const pw.EdgeInsets.only(bottom: 3),
                child: pw.Image(sigImg, fit: pw.BoxFit.contain),
              ),
            if (h.name.trim().isNotEmpty)
              pw.Text(
                h.name.trim(),
                style: pw.TextStyle(
                  fontSize: baseSize,
                  fontWeight: pw.FontWeight.bold,
                  color: _black,
                ),
              ),
          ],
        ),
      ),
    );

    return out;
  }

  static pw.Widget _sectionHeading(String text, double fontSize) {
    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.only(bottom: 2),
      decoration: const pw.BoxDecoration(
        border: pw.Border(
          bottom: pw.BorderSide(color: _black, width: 0.9),
        ),
      ),
      child: pw.Text(
        text,
        style: pw.TextStyle(
          fontSize: fontSize,
          fontWeight: pw.FontWeight.bold,
          color: _black,
        ),
      ),
    );
  }

  static pw.Widget _bulletLine(pw.Widget child, {String bulletChar = '\u2022'}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(left: 8, top: 1, bottom: 1),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SizedBox(
            width: 11,
            child: pw.Text(
              bulletChar,
              style: const pw.TextStyle(fontSize: 10, color: _black),
            ),
          ),
          pw.Expanded(child: child),
        ],
      ),
    );
  }

  static pw.Widget _bracketUrlLink(
    String destination,
    String label,
    double baseSize,
  ) {
    return pw.UrlLink(
      destination: destination,
      child: pw.RichText(
        text: pw.TextSpan(
          style: pw.TextStyle(fontSize: baseSize, color: _black),
          children: [
            const pw.TextSpan(text: '['),
            pw.TextSpan(
              text: label,
              style: pw.TextStyle(color: _bracketBlue),
            ),
            const pw.TextSpan(text: ']'),
          ],
        ),
      ),
    );
  }

  static pw.Widget _classicContactRow(
    String label,
    String value,
    double baseSize, {
    String? destination,
    bool asBlueLink = false,
  }) {
    final valWidget = destination != null && destination.isNotEmpty
        ? pw.UrlLink(
            destination: destination,
            child: pw.Text(
              value,
              style: asBlueLink
                  ? pw.TextStyle(
                      fontSize: baseSize,
                      color: _linkBlue,
                      decoration: pw.TextDecoration.underline,
                    )
                  : pw.TextStyle(fontSize: baseSize, color: _black),
            ),
          )
        : pw.Text(
            value,
            style: pw.TextStyle(fontSize: baseSize, color: _black),
          );

    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 2),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            '$label: ',
            style: pw.TextStyle(
              fontSize: baseSize,
              fontWeight: pw.FontWeight.bold,
              color: _black,
            ),
          ),
          pw.Expanded(child: valWidget),
        ],
      ),
    );
  }
}

/// Shared contact extractor used by both PDF and DOCX CV2 Classic renderers.
({
  String phone,
  String email,
  String linkedin,
  String portfolio,
  String address,
}) deriveClassicContact(CvHeader header) {
  var phone = '';
  var email = '';
  var linkedin = '';
  var portfolio = '';
  var address = '';

  for (final item in header.contactItems) {
    final text = item.text.trim();
    final link = item.link.trim();
    if (text.isEmpty && link.isEmpty) continue;
    if (phone.isEmpty && text.startsWith('+')) {
      phone = text;
      continue;
    }
    if (email.isEmpty &&
        (text.contains('@') || link.toLowerCase().startsWith('mailto:'))) {
      email = text.isNotEmpty ? text : link.replaceFirst('mailto:', '');
      continue;
    }
    if (linkedin.isEmpty &&
        (text.toLowerCase().contains('linkedin') ||
            link.toLowerCase().contains('linkedin'))) {
      linkedin = link.isNotEmpty ? link : text;
      continue;
    }
    if (portfolio.isEmpty &&
        (text.toLowerCase().contains('portfolio') ||
            (link.isNotEmpty &&
                !link.toLowerCase().contains('linkedin') &&
                link.toLowerCase().startsWith('http')))) {
      portfolio = link.isNotEmpty ? link : text;
      continue;
    }
    if (address.isEmpty && link.isEmpty) {
      address = text;
    }
  }

  return (
    phone: phone,
    email: email,
    linkedin: linkedin,
    portfolio: portfolio,
    address: address,
  );
}
