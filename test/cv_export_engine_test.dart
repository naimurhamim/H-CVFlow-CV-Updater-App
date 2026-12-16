import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:cv_writer/models/cv_document.dart';
import 'package:cv_writer/services/cv_docx_service.dart';
import 'package:cv_writer/services/cv_pdf_service.dart';
import 'package:flutter_test/flutter_test.dart';

// Valid 1x1 black PNG bytes
final Uint8List _samplePng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Pure Dart Offline PDF & DOCX Engines', () {
    test('generates valid CV1 and CV2 PDF bytes with accurate page count',
        () async {
      final doc = CvDocument.starter();

      final cv1Compact = await CvPdfService.generatePdf(
        doc,
        layout: CvLayoutStyle.cv1Modern,
        density: CvDensity.compact,
      );
      expect(utf8.decode(cv1Compact.bytes.take(5).toList()), '%PDF-');
      expect(cv1Compact.pageCount, greaterThanOrEqualTo(1));

      final cv1Relaxed = await CvPdfService.generatePdf(
        doc,
        layout: CvLayoutStyle.cv1Modern,
        density: CvDensity.relaxed,
      );
      expect(cv1Relaxed.pageCount, greaterThanOrEqualTo(cv1Compact.pageCount));

      final cv2 = await CvPdfService.generatePdf(
        doc,
        layout: CvLayoutStyle.cv2Classic,
        density: CvDensity.standard,
        profileBytes: _samplePng,
        signatureBytes: _samplePng,
      );
      expect(utf8.decode(cv2.bytes.take(5).toList()), '%PDF-');
      expect(cv2.pageCount, greaterThanOrEqualTo(1));
    });

    test('generates valid CV1 DOCX from template with hyperlinks & XML escaping',
        () async {
      final doc = CvDocument.starter();
      final tplBytes =
          await File('assets/templates/cv1_template.docx').readAsBytes();

      final docxBytes = await CvDocxService.generateDocx(
        doc,
        layout: CvLayoutStyle.cv1Modern,
        templateBytesOverride: tplBytes,
      );

      final zip = ZipDecoder().decodeBytes(docxBytes);
      final docEntry = zip.findFile('word/document.xml');
      final relsEntry = zip.findFile('word/_rels/document.xml.rels');
      expect(docEntry, isNotNull);
      expect(relsEntry, isNotNull);

      final docXml = utf8.decode(docEntry!.content as List<int>);
      final relsXml = utf8.decode(relsEntry!.content as List<int>);

      expect(docXml, contains('ALEX MORGAN'));
      expect(docXml, contains('Software &amp; AI Engineer'));
      expect(docXml, contains('github'));
      expect(docXml, contains('verify'));
      expect(relsXml, contains('https://www.linkedin.com/in/alex-morgan'));
      expect(relsXml, contains('https://alexmorgan.dev/'));
    });

    test('generates valid CV2 DOCX with embedded photo, signature, and links',
        () async {
      final doc = CvDocument.starter();
      final docxBytes = await CvDocxService.generateDocx(
        doc,
        layout: CvLayoutStyle.cv2Classic,
        profileBytes: _samplePng,
        signatureBytes: _samplePng,
      );

      final zip = ZipDecoder().decodeBytes(docxBytes);
      expect(zip.findFile('[Content_Types].xml'), isNotNull);
      expect(zip.findFile('word/document.xml'), isNotNull);
      expect(zip.findFile('word/_rels/document.xml.rels'), isNotNull);
      expect(zip.findFile('word/media/profile.png'), isNotNull);
      expect(zip.findFile('word/media/signature.png'), isNotNull);

      final docXml =
          utf8.decode(zip.findFile('word/document.xml')!.content as List<int>);
      final relsXml = utf8.decode(
          zip.findFile('word/_rels/document.xml.rels')!.content as List<int>);

      expect(docXml, contains('CURRICULUM VITAE'));
      expect(docXml, contains('REFERENCE (1)'));
      expect(docXml, contains('w:hyperlink'));
      expect(relsXml, contains('https://www.linkedin.com/in/alex-morgan'));
      expect(relsXml, contains('https://alexmorgan.dev/'));
    });
  });
}
