import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:xml/xml.dart';

import '../models/cv_document.dart';
import 'cv_pdf_service.dart' show deriveClassicContact;

/// Pure Dart OOXML `.docx` generator for CV1 (Modern ATS template-driven),
/// CV2 (Classic with Photo + Signature), CV3 (Ivy / Jake ATS), and CV4 (Executive Minimal).
/// All styles support real clickable hyperlinks with zero Python or MS Word dependency.
class CvDocxService {
  static const String _wNs =
      'http://schemas.openxmlformats.org/wordprocessingml/2006/main';
  static const String _rNs =
      'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  static const String _hyperlinkRelType =
      'http://schemas.openxmlformats.org/officeDocument/2006/relationships/hyperlink';
  static const String _imageRelType =
      'http://schemas.openxmlformats.org/officeDocument/2006/relationships/image';

  static Uint8List? _cachedTemplateBytes;

  static Future<Uint8List> _loadCv1TemplateBytes() async {
    if (_cachedTemplateBytes != null) return _cachedTemplateBytes!;
    final data = await rootBundle.load('assets/templates/cv1_template.docx');
    _cachedTemplateBytes = data.buffer.asUint8List();
    return _cachedTemplateBytes!;
  }

  /// Generates a `.docx` file for [doc] in the requested [layout].
  static Future<Uint8List> generateDocx(
    CvDocument doc, {
    required CvLayoutStyle layout,
    Uint8List? templateBytesOverride,
    Uint8List? profileBytes,
    Uint8List? signatureBytes,
  }) async {
    return switch (layout) {
      CvLayoutStyle.cv1Modern => () async {
          final tplBytes =
              templateBytesOverride ?? await _loadCv1TemplateBytes();
          return _buildCv1Docx(doc, tplBytes);
        }(),
      CvLayoutStyle.cv2Classic => Future.value(
          _buildCv2Docx(
            doc,
            profileBytes: profileBytes ?? doc.images.profileBytes,
            signatureBytes: signatureBytes ?? doc.images.signatureBytes,
          ),
        ),
      CvLayoutStyle.cv3IvyAts => Future.value(_buildCv3IvyDocx(doc)),
      CvLayoutStyle.cv4Executive => Future.value(_buildCv4ExecutiveDocx(doc)),
    };
  }

  // ==================== CV1: TEMPLATE-DRIVEN MODERN ATS ====================

  static Uint8List _buildCv1Docx(CvDocument doc, Uint8List templateBytes) {
    final inArchive = ZipDecoder().decodeBytes(templateBytes);
    final relsFile = inArchive.findFile('word/_rels/document.xml.rels');
    final docFile = inArchive.findFile('word/document.xml');
    if (relsFile == null || docFile == null) {
      throw StateError('Invalid CV1 DOCX template archive.');
    }

    final relsXml = XmlDocument.parse(utf8.decode(relsFile.content as List<int>));
    final relsRoot = relsXml.rootElement;
    var maxRid = 0;
    final toRemove = <XmlElement>[];
    for (final el in relsRoot.childElements) {
      final type = el.getAttribute('Type') ?? '';
      if (type == _hyperlinkRelType) {
        toRemove.add(el);
      } else {
        final id = el.getAttribute('Id') ?? '';
        final numPart = int.tryParse(id.replaceFirst('rId', ''));
        if (numPart != null && numPart > maxRid) maxRid = numPart;
      }
    }
    for (final el in toRemove) {
      relsRoot.children.remove(el);
    }

    String addHyperlinkRel(String url) {
      maxRid++;
      final rid = 'rId$maxRid';
      relsRoot.children.add(
        XmlElement(
          XmlName('Relationship'),
          [
            XmlAttribute(XmlName('Id'), rid),
            XmlAttribute(XmlName('Type'), _hyperlinkRelType),
            XmlAttribute(XmlName('Target'), url),
            XmlAttribute(XmlName('TargetMode'), 'External'),
          ],
        ),
      );
      return rid;
    }

    final docXmlStr = utf8.decode(docFile.content as List<int>);
    final docXml = XmlDocument.parse(docXmlStr);
    final bodyEl = docXml.rootElement
        .findElements('body', namespace: _wNs)
        .firstOrNull;
    if (bodyEl == null) {
      throw StateError('Template document.xml has no w:body.');
    }

    final sectPr = bodyEl.findElements('sectPr', namespace: _wNs).firstOrNull;
    final sectPrXml = sectPr?.toXmlString() ?? '';

    final paragraphs = <String>[];
    final h = doc.header;

    if (h.name.trim().isNotEmpty) {
      paragraphs.add(_pName(h.name.trim()));
    }
    if (h.tagline.trim().isNotEmpty) {
      paragraphs.add(_pTagline(h.tagline.trim()));
    }
    final contacts =
        h.contactItems.where((c) => c.text.trim().isNotEmpty).toList();
    if (contacts.isNotEmpty) {
      paragraphs.add(_pContact(contacts, addHyperlinkRel));
    }

    paragraphs.addAll(
      _buildSingleColumnSectionParagraphs(
        doc.sections,
        addHyperlinkRel: addHyperlinkRel,
        tabPosDxa: 10224,
        bulletNumId: '2',
        headingBuilder: _pHeading,
        italicSubtitles: false,
        monochromeLinks: false,
      ),
    );

    final bodyContent = '${paragraphs.join()}$sectPrXml';
    final newDocXmlStr = docXmlStr.replaceFirst(
      RegExp(r'<w:body>[\s\S]*</w:body>'),
      '<w:body>$bodyContent</w:body>',
    );

    final outArchive = Archive();
    for (final file in inArchive.files) {
      if (!file.isFile) continue;
      if (file.name == 'word/document.xml') {
        outArchive.addFile(ArchiveFile.string('word/document.xml', newDocXmlStr));
      } else if (file.name == 'word/_rels/document.xml.rels') {
        outArchive.addFile(
          ArchiveFile.string(
            'word/_rels/document.xml.rels',
            relsXml.toXmlString(),
          ),
        );
      } else {
        outArchive.addFile(
          ArchiveFile.bytes(file.name, file.content as List<int>),
        );
      }
    }

    return Uint8List.fromList(ZipEncoder().encode(outArchive));
  }

  // ==================== CV2: SELF-CONTAINED CLASSIC DOCX ====================

  static Uint8List _buildCv2Docx(
    CvDocument doc, {
    Uint8List? profileBytes,
    Uint8List? signatureBytes,
  }) {
    final archive = Archive();
    final rels = <String>[
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>',
      '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/numbering" Target="numbering.xml"/>',
    ];
    var nextRid = 3;

    String addHyperlinkRel(String url) {
      final rid = 'rId${nextRid++}';
      rels.add(
        '<Relationship Id="$rid" Type="$_hyperlinkRelType" Target="${_xmlEsc(url)}" TargetMode="External"/>',
      );
      return rid;
    }

    ({String rid, int cx, int cy})? embedImage(
      Uint8List? bytes,
      String baseName,
      double widthInches,
    ) {
      if (bytes == null || bytes.isEmpty) return null;
      final info = _detectImageMeta(bytes);
      final target = 'media/$baseName.${info.ext}';
      archive.addFile(ArchiveFile.bytes('word/$target', bytes));
      final rid = 'rId${nextRid++}';
      rels.add(
        '<Relationship Id="$rid" Type="$_imageRelType" Target="$target"/>',
      );
      final cx = (widthInches * 914400).round();
      final cy = info.width > 0 && info.height > 0
          ? (cx * info.height / info.width).round()
          : (cx * 1.15).round();
      return (rid: rid, cx: cx, cy: cy);
    }

    final profileImg = embedImage(profileBytes, 'profile', 1.35);
    final sigImg = embedImage(signatureBytes, 'signature', 1.4);

    final bodyParts = <String>[];
    final h = doc.header;

    bodyParts.add(
      _pClassicCenter('CURRICULUM VITAE', sizePt: 16, bold: true, after: 40),
    );
    if (h.name.trim().isNotEmpty) {
      bodyParts.add(
        _pClassicCenter(h.name.trim(), sizePt: 14, bold: true, after: 140),
      );
    }

    // Contact + Photo 2-Column Borderless Table
    final c = deriveClassicContact(h);
    final leftParas = <String>[];
    if (c.address.isNotEmpty || c.phone.isNotEmpty) {
      final runs = <String>[];
      if (c.address.isNotEmpty) {
        runs.add(_wRun('Address: ', bold: true));
        runs.add(_wRun(c.address, preserveSpace: true));
      }
      if (c.phone.isNotEmpty) {
        if (c.address.isNotEmpty) {
          runs.add(_wRun('    ', preserveSpace: true));
        }
        runs.add(_wRun('Mobile No: ', bold: true));
        runs.add(_wRun(c.phone, preserveSpace: true));
      }
      leftParas.add(
        '<w:p><w:pPr><w:spacing w:after="40"/></w:pPr>${runs.join()}</w:p>',
      );
    }
    if (c.email.isNotEmpty) {
      final rid = addHyperlinkRel('mailto:${c.email}');
      leftParas.add(
        '<w:p><w:pPr><w:spacing w:after="40"/></w:pPr>${_wRun('E-Mail: ', bold: true)}${_wHyperlink(rid, [_wRun(c.email)])}</w:p>',
      );
    }
    if (c.linkedin.isNotEmpty) {
      final url = normalizeCvUrl(c.linkedin);
      final rid = addHyperlinkRel(url);
      leftParas.add(
        '<w:p><w:pPr><w:spacing w:after="40"/></w:pPr>${_wRun('LinkedIn: ', bold: true)}${_wHyperlink(rid, [_wRun(c.linkedin, color: '0563C1', underline: true)])}</w:p>',
      );
    }
    if (c.portfolio.isNotEmpty) {
      final url = normalizeCvUrl(c.portfolio);
      final rid = addHyperlinkRel(url);
      leftParas.add(
        '<w:p><w:pPr><w:spacing w:after="40"/></w:pPr>${_wRun('Portfolio: ', bold: true)}${_wHyperlink(rid, [_wRun(c.portfolio, color: '0563C1', underline: true)])}</w:p>',
      );
    }
    if (leftParas.isEmpty) {
      leftParas.add('<w:p/>');
    }

    final rightPara = profileImg != null
        ? '<w:p><w:pPr><w:jc w:val="right"/></w:pPr>${_wInlineImage(profileImg.rid, 1, 'ProfilePhoto', profileImg.cx, profileImg.cy)}</w:p>'
        : '<w:p/>';

    bodyParts.add('''
<w:tbl>
  <w:tblPr>
    <w:tblW w:w="10206" w:type="dxa"/>
    <w:tblBorders>
      <w:top w:val="nil"/><w:left w:val="nil"/><w:bottom w:val="nil"/>
      <w:right w:val="nil"/><w:insideH w:val="nil"/><w:insideV w:val="nil"/>
    </w:tblBorders>
  </w:tblPr>
  <w:tr>
    <w:tc><w:tcPr><w:tcW w:w="7654" w:type="dxa"/></w:tcPr>${leftParas.join()}</w:tc>
    <w:tc><w:tcPr><w:tcW w:w="2552" w:type="dxa"/></w:tcPr>$rightPara</w:tc>
  </w:tr>
</w:tbl>''');

    for (final sec in doc.sections) {
      if (!sec.visible) continue;
      var title = sec.title.trim();
      if (sec.type == CvSectionType.reference) {
        final cnt = sec.refItems.where((r) => r.visible).length;
        var base = title;
        while (base.endsWith(')') && base.contains('(')) {
          base = base.substring(0, base.lastIndexOf('(')).trim();
        }
        title = cnt > 0 ? '$base ($cnt)' : base;
      }
      if (title.isNotEmpty) {
        bodyParts.add(_pClassicHeading(title));
      }

      switch (sec.type) {
        case CvSectionType.text:
          if (sec.body.trim().isNotEmpty) {
            bodyParts.add(
              '<w:p><w:pPr><w:spacing w:after="120"/></w:pPr>${_wRun(sec.body.trim())}</w:p>',
            );
          }
        case CvSectionType.skills:
          for (final r in sec.rows.where((x) => x.visible)) {
            if (r.label.trim().isEmpty && r.content.trim().isEmpty) continue;
            bodyParts.add(
              _pClassicBullet(
                '${r.label.trim().isNotEmpty ? _wRun('${r.label.trim()}: ', bold: true) : ''}${_wRun(r.content.trim())}',
              ),
            );
          }
        case CvSectionType.entries:
          for (final ent in sec.entries.where((e) => e.visible)) {
            final link = normalizeCvUrl(ent.link);
            final label = ent.linkLabel.trim();
            final titleRuns = <String>[
              _wRun(ent.name.trim(), bold: true),
            ];
            if (link.isNotEmpty && label.isNotEmpty) {
              titleRuns.add(_wRun('  ', preserveSpace: true));
              final rid = addHyperlinkRel(link);
              titleRuns.add(
                _wHyperlink(rid, [
                  _wRun('[', color: '0563C1', underline: true),
                  _wRun(label, color: '0563C1', underline: true),
                  _wRun(']', color: '0563C1', underline: true),
                ]),
              );
            }
            bodyParts.add(_pClassicBullet(titleRuns.join(), before: 80));

            final meta = [
              if (ent.duration.trim().isNotEmpty)
                normalizeCvDateRange(ent.duration),
              if (ent.subtitle.trim().isNotEmpty) ent.subtitle.trim(),
            ].join(' | ');
            if (meta.isNotEmpty) {
              bodyParts.add(
                '<w:p><w:pPr><w:ind w:left="432"/><w:spacing w:after="40"/></w:pPr>${_wRun(meta, italic: true, sizePt: 10)}</w:p>',
              );
            }
            for (final b in ent.bullets) {
              if (b.trim().isNotEmpty) {
                bodyParts.add(_pClassicBullet(_wRun(b.trim()), level: 1));
              }
            }
          }
          final tlItems = sec.trailingLine.items
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .toList();
          if (tlItems.isNotEmpty) {
            bodyParts.add(
              _pClassicBullet(
                _wRun('${sec.trailingLine.label.trim()} Projects', bold: true),
                before: 100,
              ),
            );
            for (final it in tlItems) {
              bodyParts.add(_pClassicBullet(_wRun(it), level: 1));
            }
          }
        case CvSectionType.bulletList:
          for (final it in sec.certItems.where((i) => i.visible)) {
            if (it.title.trim().isEmpty) continue;
            final runs = <String>[
              _wRun(it.title.trim(), bold: true),
              if (it.meta.trim().isNotEmpty)
                _wRun(', ${it.meta.trim()}', preserveSpace: true),
            ];
            final link = normalizeCvUrl(it.link);
            if (link.isNotEmpty) {
              runs.add(_wRun('  ', preserveSpace: true));
              final rid = addHyperlinkRel(link);
              runs.add(
                _wHyperlink(rid, [
                  _wRun('(verify Link)', color: '0563C1', underline: true),
                ]),
              );
            }
            bodyParts.add(_pClassicBullet(runs.join()));
          }
        case CvSectionType.education:
          final vis = sec.eduEntries.where((e) => e.visible).toList();
          for (var i = 0; i < vis.length; i++) {
            final ent = vis[i];
            bodyParts.add(
              '<w:p><w:pPr><w:spacing w:before="80" w:after="40"/></w:pPr>${_wRun('${i + 1}. ${ent.name.trim()}', bold: true)}</w:p>',
            );
            void sub(String k, String v) {
              if (v.trim().isEmpty) return;
              bodyParts.add(
                '<w:p><w:pPr><w:ind w:left="432"/><w:spacing w:after="20"/></w:pPr>${_wRun('$k: ', bold: true)}${_wRun(v.trim())}</w:p>',
              );
            }

            sub('Institute', ent.subtitle);
            sub('Passing Year', ent.right);
            sub('Result', ent.rightSub);
          }
        case CvSectionType.inlineList:
          for (final it in sec.inlineItems.where((i) => i.visible)) {
            final cleanRest = it.rest
                .trim()
                .replaceAll('(', '')
                .replaceAll(')', '')
                .trim();
            bodyParts.add(
              _pClassicBullet(
                '${it.bold.trim().isNotEmpty ? _wRun(it.bold.trim(), bold: true) : ''}${cleanRest.isNotEmpty ? _wRun(' \u2013 $cleanRest', preserveSpace: true) : ''}',
              ),
            );
          }
        case CvSectionType.reference:
          final refs = sec.refItems.where((r) => r.visible).toList();
          for (var i = 0; i < refs.length; i++) {
            final r = refs[i];
            if (i > 0) bodyParts.add('<w:p><w:pPr><w:spacing w:after="40"/></w:pPr></w:p>');
            bodyParts.add(
              '<w:p><w:pPr><w:spacing w:after="0"/></w:pPr>${_wRun(r.name.trim(), bold: true)}</w:p>',
            );
            final restPieces = r.rest
                .trim()
                .replaceFirst(RegExp(r'^[\u2014\u2013\-]+'), '')
                .split(',')
                .map((s) => s.trim())
                .where((s) => s.isNotEmpty);
            for (final p in restPieces) {
              bodyParts.add(
                '<w:p><w:pPr><w:spacing w:after="0"/></w:pPr>${_wRun(p)}</w:p>',
              );
            }
            final detailPieces = r.details
                .split('|')
                .map((s) => s.trim())
                .where((s) => s.isNotEmpty);
            for (final p in detailPieces) {
              bodyParts.add(
                '<w:p><w:pPr><w:spacing w:after="0"/></w:pPr>${_wRun(p)}</w:p>',
              );
            }
          }
      }
    }

    // Declaration + Signature
    bodyParts.add(
      '<w:p><w:pPr><w:spacing w:before="280" w:after="320"/></w:pPr>${_wRun('I, the undersigned, declare that the information provided in this CV is true to the best of my belief and knowledge and correctly describes myself.')}</w:p>',
    );
    if (sigImg != null) {
      bodyParts.add(
        '<w:p><w:pPr><w:jc w:val="right"/><w:spacing w:after="0"/></w:pPr>${_wInlineImage(sigImg.rid, 2, 'SignatureImage', sigImg.cx, sigImg.cy)}</w:p>',
      );
    }
    if (h.name.trim().isNotEmpty) {
      bodyParts.add(
        '<w:p><w:pPr><w:jc w:val="right"/><w:spacing w:after="0"/></w:pPr>${_wRun(h.name.trim(), bold: true)}</w:p>',
      );
    }

    const sectPr = '''
<w:sectPr>
  <w:pgSz w:w="12240" w:h="15840"/>
  <w:pgMar w:top="792" w:right="1008" w:bottom="792" w:left="1008" w:header="720" w:footer="720" w:gutter="0"/>
</w:sectPr>''';

    return _packageSelfContainedDocx(
      archive: archive,
      rels: rels,
      bodyXml: '${bodyParts.join()}$sectPr',
      fontName: 'Calibri',
      defaultHalfPt: 22,
    );
  }

  // ==================== CV3: IVY / JAKE ATS DOCX ====================

  static Uint8List _buildCv3IvyDocx(CvDocument doc) {
    final archive = Archive();
    final rels = <String>[
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>',
      '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/numbering" Target="numbering.xml"/>',
    ];
    var nextRid = 3;

    String addHyperlinkRel(String url) {
      final rid = 'rId${nextRid++}';
      rels.add(
        '<Relationship Id="$rid" Type="$_hyperlinkRelType" Target="${_xmlEsc(url)}" TargetMode="External"/>',
      );
      return rid;
    }

    final paragraphs = <String>[];
    final h = doc.header;

    if (h.name.trim().isNotEmpty) {
      paragraphs.add(
        '<w:p><w:pPr><w:spacing w:after="30"/><w:jc w:val="center"/></w:pPr>${_wRun(h.name.trim(), bold: true, sizePt: 18)}</w:p>',
      );
    }
    if (h.tagline.trim().isNotEmpty) {
      paragraphs.add(
        '<w:p><w:pPr><w:spacing w:after="40"/><w:jc w:val="center"/></w:pPr>${_wRun(h.tagline.trim(), italic: true, color: '222222', sizePt: 9.5)}</w:p>',
      );
    }
    final contacts =
        h.contactItems.where((c) => c.text.trim().isNotEmpty).toList();
    if (contacts.isNotEmpty) {
      paragraphs.add(
        _pContact(
          contacts,
          addHyperlinkRel,
          separator: '  \u2022  ',
          alignment: 'center',
          monochromeLinks: true,
        ),
      );
    }

    paragraphs.addAll(
      _buildSingleColumnSectionParagraphs(
        doc.sections,
        addHyperlinkRel: addHyperlinkRel,
        tabPosDxa: 10512,
        bulletNumId: '1',
        headingBuilder: (t) => _pIvyHeading(t.toUpperCase()),
        italicSubtitles: true,
        monochromeLinks: true,
      ),
    );

    const sectPr = '''
<w:sectPr>
  <w:pgSz w:w="12240" w:h="15840"/>
  <w:pgMar w:top="720" w:right="864" w:bottom="720" w:left="864" w:header="720" w:footer="720" w:gutter="0"/>
</w:sectPr>''';

    return _packageSelfContainedDocx(
      archive: archive,
      rels: rels,
      bodyXml: '${paragraphs.join()}$sectPr',
      fontName: 'Times New Roman',
      defaultHalfPt: 21,
    );
  }

  // ==================== CV4: EXECUTIVE MINIMAL DOCX ====================

  static Uint8List _buildCv4ExecutiveDocx(CvDocument doc) {
    final archive = Archive();
    final rels = <String>[
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>',
      '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/numbering" Target="numbering.xml"/>',
    ];
    var nextRid = 3;

    String addHyperlinkRel(String url) {
      final rid = 'rId${nextRid++}';
      rels.add(
        '<Relationship Id="$rid" Type="$_hyperlinkRelType" Target="${_xmlEsc(url)}" TargetMode="External"/>',
      );
      return rid;
    }

    final paragraphs = <String>[];
    final h = doc.header;
    final contacts =
        h.contactItems.where((c) => c.text.trim().isNotEmpty).toList();
    final hasContacts = contacts.isNotEmpty;
    final hasTagline = h.tagline.trim().isNotEmpty;

    const doubleRuleBdr =
        '<w:pBdr><w:bottom w:val="double" w:sz="6" w:space="4" w:color="000000"/></w:pBdr>';

    if (h.name.trim().isNotEmpty) {
      final bdr = (!hasTagline && !hasContacts) ? doubleRuleBdr : '';
      paragraphs.add(
        '<w:p><w:pPr>$bdr<w:spacing w:after="30"/></w:pPr>${_wRun(h.name.trim(), bold: true, sizePt: 17)}</w:p>',
      );
    }
    if (hasTagline) {
      final bdr = !hasContacts ? doubleRuleBdr : '';
      paragraphs.add(
        '<w:p><w:pPr>$bdr<w:spacing w:after="40"/></w:pPr>${_wRun(h.tagline.trim(), color: '333333', sizePt: 10)}</w:p>',
      );
    }
    if (hasContacts) {
      paragraphs.add(
        _pContact(
          contacts,
          addHyperlinkRel,
          separator: '  |  ',
          alignment: 'left',
          monochromeLinks: true,
          bottomBorderXml: doubleRuleBdr,
        ),
      );
    }

    paragraphs.addAll(
      _buildSingleColumnSectionParagraphs(
        doc.sections,
        addHyperlinkRel: addHyperlinkRel,
        tabPosDxa: 10368,
        bulletNumId: '1',
        headingBuilder: (t) => _pExecutiveHeading(t.toUpperCase()),
        italicSubtitles: true,
        monochromeLinks: true,
      ),
    );

    const sectPr = '''
<w:sectPr>
  <w:pgSz w:w="12240" w:h="15840"/>
  <w:pgMar w:top="864" w:right="936" w:bottom="864" w:left="936" w:header="720" w:footer="720" w:gutter="0"/>
</w:sectPr>''';

    return _packageSelfContainedDocx(
      archive: archive,
      rels: rels,
      bodyXml: '${paragraphs.join()}$sectPr',
      fontName: 'Georgia',
      defaultHalfPt: 20,
    );
  }

  static Uint8List _packageSelfContainedDocx({
    required Archive archive,
    required List<String> rels,
    required String bodyXml,
    required String fontName,
    required int defaultHalfPt,
  }) {
    final documentXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:document xmlns:w="$_wNs" xmlns:r="$_rNs" xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture">
  <w:body>$bodyXml</w:body>
</w:document>''';

    const contentTypesXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml" ContentType="application/xml"/>
  <Default Extension="png" ContentType="image/png"/>
  <Default Extension="jpg" ContentType="image/jpeg"/>
  <Default Extension="jpeg" ContentType="image/jpeg"/>
  <Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
  <Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>
  <Override PartName="/word/numbering.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.numbering+xml"/>
</Types>''';

    const rootRelsXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>
</Relationships>''';

    final docRelsXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">${rels.join()}</Relationships>''';

    final escFont = _xmlEsc(fontName);
    final stylesXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:styles xmlns:w="$_wNs">
  <w:docDefaults>
    <w:rPrDefault><w:rPr><w:rFonts w:ascii="$escFont" w:hAnsi="$escFont" w:cs="$escFont"/><w:sz w:val="$defaultHalfPt"/><w:szCs w:val="$defaultHalfPt"/></w:rPr></w:rPrDefault>
  </w:docDefaults>
  <w:style w:type="paragraph" w:default="1" w:styleId="Normal">
    <w:name w:val="Normal"/>
    <w:rPr><w:rFonts w:ascii="$escFont" w:hAnsi="$escFont" w:cs="$escFont"/><w:sz w:val="$defaultHalfPt"/><w:szCs w:val="$defaultHalfPt"/></w:rPr>
  </w:style>
  <w:style w:type="paragraph" w:styleId="ListParagraph">
    <w:name w:val="List Paragraph"/>
    <w:basedOn w:val="Normal"/>
  </w:style>
</w:styles>''';

    const numberingXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:numbering xmlns:w="$_wNs">
  <w:abstractNum w:abstractNumId="1">
    <w:lvl w:ilvl="0">
      <w:numFmt w:val="bullet"/><w:lvlText w:val="\u2022"/>
      <w:pPr><w:ind w:left="540" w:hanging="260"/></w:pPr>
    </w:lvl>
    <w:lvl w:ilvl="1">
      <w:numFmt w:val="bullet"/><w:lvlText w:val="\u25E6"/>
      <w:pPr><w:ind w:left="900" w:hanging="260"/></w:pPr>
    </w:lvl>
  </w:abstractNum>
  <w:num w:numId="1"><w:abstractNumId w:val="1"/></w:num>
</w:numbering>''';

    archive.addFile(ArchiveFile.string('[Content_Types].xml', contentTypesXml));
    archive.addFile(ArchiveFile.string('_rels/.rels', rootRelsXml));
    archive.addFile(ArchiveFile.string('word/document.xml', documentXml));
    archive.addFile(
        ArchiveFile.string('word/_rels/document.xml.rels', docRelsXml));
    archive.addFile(ArchiveFile.string('word/styles.xml', stylesXml));
    archive.addFile(ArchiveFile.string('word/numbering.xml', numberingXml));

    return Uint8List.fromList(ZipEncoder().encode(archive));
  }

  static List<String> _buildSingleColumnSectionParagraphs(
    List<CvSection> sections, {
    required String Function(String url) addHyperlinkRel,
    required int tabPosDxa,
    required String bulletNumId,
    required String Function(String title) headingBuilder,
    required bool italicSubtitles,
    required bool monochromeLinks,
  }) {
    final paragraphs = <String>[];
    for (final sec in sections) {
      if (!sec.visible) continue;
      final title = sec.title.trim();
      if (title.isNotEmpty) {
        paragraphs.add(headingBuilder(title));
      }

      switch (sec.type) {
        case CvSectionType.text:
          if (sec.body.trim().isNotEmpty) {
            paragraphs.add(_pBody(sec.body.trim()));
          }
        case CvSectionType.skills:
          for (final r in sec.rows.where((x) => x.visible)) {
            if (r.label.trim().isEmpty && r.content.trim().isEmpty) continue;
            paragraphs.add(_pSkill(r.label.trim(), r.content.trim()));
          }
        case CvSectionType.entries:
          for (final ent in sec.entries.where((e) => e.visible)) {
            final link = normalizeCvUrl(ent.link);
            paragraphs.add(
              _pEntryTitle(
                ent.name.trim(),
                normalizeCvDateRange(ent.duration),
                link: link.isEmpty ? null : link,
                linkLabel: ent.linkLabel.trim(),
                addRel: addHyperlinkRel,
                tabPosDxa: tabPosDxa,
                italicRight: italicSubtitles,
                monochromeLinks: monochromeLinks,
              ),
            );
            if (ent.subtitle.trim().isNotEmpty) {
              paragraphs.add(
                _pEntrySub(
                  ent.subtitle.trim(),
                  tabPosDxa: tabPosDxa,
                  italic: italicSubtitles,
                ),
              );
            }
            for (final b in ent.bullets) {
              if (b.trim().isNotEmpty) {
                paragraphs.add(_pBullet(b.trim(), numId: bulletNumId));
              }
            }
          }
          final tlItems = sec.trailingLine.items
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .toList();
          if (tlItems.isNotEmpty) {
            paragraphs.add(
              _pOtherLine(
                sec.trailingLine.label.trim(),
                tlItems,
                tabPosDxa: tabPosDxa,
              ),
            );
          }
        case CvSectionType.bulletList:
          for (final it in sec.certItems.where((i) => i.visible)) {
            if (it.title.trim().isEmpty) continue;
            final link = normalizeCvUrl(it.link);
            paragraphs.add(
              _pCert(
                it.title.trim(),
                it.meta.trim(),
                link.isEmpty ? null : link,
                addHyperlinkRel,
                numId: bulletNumId,
                monochromeLinks: monochromeLinks,
              ),
            );
          }
        case CvSectionType.education:
          final visibleEdu = sec.eduEntries.where((e) => e.visible).toList();
          for (var i = 0; i < visibleEdu.length; i++) {
            final ent = visibleEdu[i];
            final link = normalizeCvUrl(ent.link);
            paragraphs.add(
              _pEntryTitle(
                ent.name.trim(),
                ent.right.trim(),
                link: link.isEmpty ? null : link,
                addRel: addHyperlinkRel,
                tabPosDxa: tabPosDxa,
                italicRight: italicSubtitles,
                monochromeLinks: monochromeLinks,
              ),
            );
            if (ent.subtitle.trim().isNotEmpty ||
                ent.rightSub.trim().isNotEmpty) {
              paragraphs.add(
                _pEntrySub(
                  ent.subtitle.trim(),
                  right: ent.rightSub.trim(),
                  tabPosDxa: tabPosDxa,
                  italic: italicSubtitles,
                ),
              );
            }
            if (i < visibleEdu.length - 1) {
              paragraphs.add(_pBlank());
            }
          }
        case CvSectionType.inlineList:
          final items = sec.inlineItems.where((i) => i.visible).toList();
          if (items.isNotEmpty) {
            paragraphs.add(_pInlineList(items));
          }
        case CvSectionType.reference:
          final refs = sec.refItems.where((r) => r.visible).toList();
          for (var i = 0; i < refs.length; i++) {
            final ref = refs[i];
            paragraphs.add(
              _pReferenceName(ref.name.trim(), ref.rest, first: i == 0),
            );
            if (ref.details.trim().isNotEmpty) {
              paragraphs.add(_pReferenceDetails(ref.details.trim()));
            }
          }
      }
    }
    return paragraphs;
  }

  // ==================== SHARED XML HELPERS ====================

  static String _xmlEsc(String s) {
    final clean = s.replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '');
    return clean
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }

  static String _wRun(
    String text, {
    bool bold = false,
    bool italic = false,
    String? color = '000000',
    double? sizePt,
    bool preserveSpace = false,
    bool underline = false,
  }) {
    final rpr = StringBuffer();
    if (bold) rpr.write('<w:b/><w:bCs/>');
    if (italic) rpr.write('<w:i/><w:iCs/>');
    if (color != null) rpr.write('<w:color w:val="$color"/>');
    if (sizePt != null) {
      final half = (sizePt * 2).round();
      rpr.write('<w:sz w:val="$half"/><w:szCs w:val="$half"/>');
    }
    if (underline) rpr.write('<w:u w:val="single"/>');
    final rprXml = rpr.isEmpty ? '' : '<w:rPr>$rpr</w:rPr>';
    final spaceAttr = preserveSpace ? ' xml:space="preserve"' : '';
    return '<w:r>$rprXml<w:t$spaceAttr>${_xmlEsc(text)}</w:t></w:r>';
  }

  static String _wHyperlink(String rid, List<String> runs) {
    return '<w:hyperlink r:id="$rid" w:history="1">${runs.join()}</w:hyperlink>';
  }

  static String _pName(String text) =>
      '<w:p><w:pPr><w:spacing w:after="40"/><w:jc w:val="center"/></w:pPr>${_wRun(text, bold: true, sizePt: 16)}</w:p>';

  static String _pTagline(String text) =>
      '<w:p><w:pPr><w:spacing w:after="50"/><w:jc w:val="center"/></w:pPr>${_wRun(text)}</w:p>';

  static String _pContact(
    List<CvContactItem> items,
    String Function(String url) addRel, {
    String separator = '  |  ',
    String alignment = 'center',
    bool monochromeLinks = false,
    String bottomBorderXml = '',
  }) {
    final runs = <String>[];
    final linkColor = monochromeLinks ? '222222' : '0563C1';
    for (var i = 0; i < items.length; i++) {
      final it = items[i];
      if (i > 0) {
        runs.add(_wRun(separator, color: '000000', sizePt: 10, preserveSpace: true));
      }
      final url = normalizeCvUrl(it.link);
      if (url.isNotEmpty) {
        final rid = addRel(url);
        if (it.isHyperlink) {
          runs.add(_wHyperlink(
              rid, [_wRun(it.text.trim(), color: linkColor, underline: true, sizePt: 10)]));
        } else {
          runs.add(_wHyperlink(
              rid, [_wRun(it.text.trim(), color: null, sizePt: 10)]));
        }
      } else {
        runs.add(_wRun(it.text.trim(), color: '000000', sizePt: 10));
      }
    }
    return '<w:p><w:pPr>$bottomBorderXml<w:spacing w:after="60"/><w:jc w:val="$alignment"/></w:pPr>${runs.join()}</w:p>';
  }

  static String _pHeading(String text) =>
      '<w:p><w:pPr><w:pBdr><w:bottom w:val="single" w:sz="6" w:space="2" w:color="000000"/></w:pBdr><w:spacing w:before="180" w:after="60"/></w:pPr>${_wRun(text, bold: true, sizePt: 11)}</w:p>';

  static String _pIvyHeading(String text) =>
      '<w:p><w:pPr><w:pBdr><w:bottom w:val="single" w:sz="6" w:space="1" w:color="000000"/></w:pBdr><w:spacing w:before="160" w:after="50"/></w:pPr>${_wRun(text, bold: true, sizePt: 11)}</w:p>';

  static String _pExecutiveHeading(String text) =>
      '<w:p><w:pPr><w:pBdr><w:top w:val="single" w:sz="4" w:space="3" w:color="222222"/><w:bottom w:val="single" w:sz="4" w:space="3" w:color="222222"/></w:pBdr><w:shd w:val="clear" w:color="auto" w:fill="F2F2F4"/><w:spacing w:before="180" w:after="70"/></w:pPr>${_wRun(text, bold: true, sizePt: 10.5)}</w:p>';

  static String _pBody(String text) =>
      '<w:p><w:pPr><w:spacing w:before="60" w:line="280" w:lineRule="auto"/></w:pPr>${_wRun(text)}</w:p>';

  static String _pSkill(String label, String content) {
    final runs = <String>[
      if (label.isNotEmpty) _wRun('$label:', bold: true),
      if (content.isNotEmpty) _wRun('  $content', preserveSpace: true),
    ];
    return '<w:p><w:pPr><w:spacing w:before="60" w:after="30"/></w:pPr>${runs.join()}</w:p>';
  }

  static String _pEntryTitle(
    String name,
    String right, {
    String? link,
    String linkLabel = '',
    required String Function(String url) addRel,
    int tabPosDxa = 10224,
    bool italicRight = false,
    bool monochromeLinks = false,
  }) {
    final runs = <String>[];
    final linkColor = monochromeLinks ? '222222' : '0563C1';
    final bracketColor = monochromeLinks ? '222222' : '0070C0';
    if (link != null && link.isNotEmpty && linkLabel.isNotEmpty) {
      runs.add(_wRun(name, bold: true));
      runs.add(_wRun('  ', preserveSpace: true));
      final rid = addRel(link);
      runs.add(_wHyperlink(rid, [
        _wRun('[', color: null),
        _wRun(linkLabel, color: bracketColor, underline: monochromeLinks),
        _wRun(']', color: null),
      ]));
    } else if (link != null && link.isNotEmpty) {
      final rid = addRel(link);
      runs.add(_wHyperlink(
          rid, [_wRun(name, bold: true, color: linkColor, underline: true)]));
    } else {
      runs.add(_wRun(name, bold: true));
    }
    runs.add('<w:r><w:tab/></w:r>');
    if (right.isNotEmpty) runs.add(_wRun(right, italic: italicRight));
    return '<w:p><w:pPr><w:tabs><w:tab w:val="right" w:pos="$tabPosDxa"/></w:tabs><w:spacing w:before="140" w:after="30"/></w:pPr>${runs.join()}</w:p>';
  }

  static String _pEntrySub(
    String left, {
    String right = '',
    int tabPosDxa = 10224,
    bool italic = false,
  }) {
    final runs = <String>[
      if (left.isNotEmpty)
        _wRun(left, italic: italic, color: italic ? '222222' : '000000'),
      if (right.isNotEmpty) '<w:r><w:tab/></w:r>${_wRun(right)}',
    ];
    return '<w:p><w:pPr><w:tabs><w:tab w:val="right" w:pos="$tabPosDxa"/></w:tabs><w:spacing w:after="40"/></w:pPr>${runs.join()}</w:p>';
  }

  static String _pBullet(String text, {String numId = '2'}) =>
      '<w:p><w:pPr><w:pStyle w:val="ListParagraph"/><w:numPr><w:ilvl w:val="0"/><w:numId w:val="$numId"/></w:numPr><w:spacing w:before="30" w:after="30" w:line="268" w:lineRule="auto"/></w:pPr>${_wRun(text)}</w:p>';

  static String _pOtherLine(
    String label,
    List<String> items, {
    int tabPosDxa = 10224,
  }) =>
      '<w:p><w:pPr><w:tabs><w:tab w:val="right" w:pos="$tabPosDxa"/></w:tabs><w:spacing w:after="40"/></w:pPr>${_wRun('$label:  ', bold: true, preserveSpace: true)}${_wRun(items.join('  |  '), preserveSpace: true)}</w:p>';

  static String _pCert(
    String title,
    String meta,
    String? link,
    String Function(String url) addRel, {
    String numId = '2',
    bool monochromeLinks = false,
  }) {
    final bracketColor = monochromeLinks ? '222222' : '0070C0';
    final runs = <String>[
      _wRun(title, bold: true),
      if (meta.isNotEmpty) _wRun(' \u2014 $meta  ', preserveSpace: true),
    ];
    if (link != null && link.isNotEmpty) {
      final rid = addRel(link);
      runs.add(_wHyperlink(rid, [
        _wRun('[', color: null),
        _wRun('verify', color: bracketColor, underline: monochromeLinks),
        _wRun(']', color: null),
      ]));
    }
    return '<w:p><w:pPr><w:pStyle w:val="ListParagraph"/><w:numPr><w:ilvl w:val="0"/><w:numId w:val="$numId"/></w:numPr><w:spacing w:before="30" w:after="30" w:line="268" w:lineRule="auto"/></w:pPr>${runs.join()}</w:p>';
  }

  static String _pInlineList(List<CvInlineItem> items) {
    final runs = <String>[];
    for (var i = 0; i < items.length; i++) {
      final it = items[i];
      if (it.bold.trim().isEmpty && it.rest.isEmpty) continue;
      if (i > 0) runs.add(_wRun('  |  ', preserveSpace: true));
      if (it.bold.trim().isNotEmpty) runs.add(_wRun(it.bold.trim(), bold: true));
      if (it.rest.isNotEmpty) runs.add(_wRun(it.rest, preserveSpace: true));
    }
    return '<w:p><w:pPr><w:spacing w:before="60"/></w:pPr>${runs.join()}</w:p>';
  }

  static String _pReferenceName(String name, String rest, {bool first = true}) {
    final before = first ? '60' : '160';
    final runs = <String>[
      if (name.isNotEmpty) _wRun(name, bold: true),
      if (rest.isNotEmpty) _wRun(rest, preserveSpace: true),
    ];
    return '<w:p><w:pPr><w:spacing w:before="$before" w:after="20"/></w:pPr>${runs.join()}</w:p>';
  }

  static String _pReferenceDetails(String text) =>
      '<w:p><w:pPr><w:spacing w:line="276" w:lineRule="auto"/></w:pPr>${_wRun(text)}</w:p>';

  static String _pBlank() => '<w:p><w:pPr><w:spacing w:after="60"/></w:pPr></w:p>';

  static String _pClassicCenter(
    String text, {
    required double sizePt,
    bool bold = false,
    int after = 40,
  }) =>
      '<w:p><w:pPr><w:jc w:val="center"/><w:spacing w:after="$after"/></w:pPr>${_wRun(text, bold: bold, sizePt: sizePt)}</w:p>';

  static String _pClassicHeading(String text) =>
      '<w:p><w:pPr><w:pBdr><w:bottom w:val="single" w:sz="6" w:space="1" w:color="000000"/></w:pBdr><w:spacing w:before="200" w:after="80"/></w:pPr>${_wRun(text, bold: true, sizePt: 12)}</w:p>';

  static String _pClassicBullet(
    String runsXml, {
    int level = 0,
    int before = 0,
  }) =>
      '<w:p><w:pPr><w:pStyle w:val="ListParagraph"/><w:numPr><w:ilvl w:val="$level"/><w:numId w:val="1"/></w:numPr><w:spacing w:before="$before" w:after="0"/></w:pPr>$runsXml</w:p>';

  static String _wInlineImage(
    String rid,
    int docPrId,
    String name,
    int cx,
    int cy,
  ) {
    return '''
<w:r>
  <w:drawing>
    <wp:inline distT="0" distB="0" distL="0" distR="0">
      <wp:extent cx="$cx" cy="$cy"/>
      <wp:docPr id="$docPrId" name="${_xmlEsc(name)}"/>
      <a:graphic>
        <a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture">
          <pic:pic>
            <pic:nvPicPr>
              <pic:cNvPr id="$docPrId" name="${_xmlEsc(name)}"/>
              <pic:cNvPicPr/>
            </pic:nvPicPr>
            <pic:blipFill>
              <a:blip r:embed="$rid"/>
              <a:stretch><a:fillRect/></a:stretch>
            </pic:blipFill>
            <pic:spPr>
              <a:xfrm><a:off x="0" y="0"/><a:ext cx="$cx" cy="$cy"/></a:xfrm>
              <a:prstGeom prst="rect"><a:avLst/></a:prstGeom>
            </pic:spPr>
          </pic:pic>
        </a:graphicData>
      </a:graphic>
    </wp:inline>
  </w:drawing>
</w:r>''';
  }

  static ({String ext, int width, int height}) _detectImageMeta(
    Uint8List bytes,
  ) {
    // PNG magic: 89 50 4E 47
    if (bytes.length >= 24 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      final w = (bytes[16] << 24) |
          (bytes[17] << 16) |
          (bytes[18] << 8) |
          bytes[19];
      final h = (bytes[20] << 24) |
          (bytes[21] << 16) |
          (bytes[22] << 8) |
          bytes[23];
      return (ext: 'png', width: w, height: h);
    }
    // JPEG SOF0/SOF2 marker scan
    if (bytes.length >= 4 && bytes[0] == 0xFF && bytes[1] == 0xD8) {
      var i = 2;
      while (i + 8 < bytes.length) {
        if (bytes[i] != 0xFF) {
          i++;
          continue;
        }
        final marker = bytes[i + 1];
        if (marker == 0xC0 || marker == 0xC1 || marker == 0xC2) {
          final h = (bytes[i + 5] << 8) | bytes[i + 6];
          final w = (bytes[i + 7] << 8) | bytes[i + 8];
          return (ext: 'jpg', width: w, height: h);
        }
        if (marker == 0xD8 || marker == 0xD9 || marker == 0x01) {
          i += 2;
          continue;
        }
        final segLen = (bytes[i + 2] << 8) | bytes[i + 3];
        if (segLen < 2) break;
        i += 2 + segLen;
      }
      return (ext: 'jpg', width: 400, height: 480);
    }
    return (ext: 'png', width: 400, height: 400);
  }
}
