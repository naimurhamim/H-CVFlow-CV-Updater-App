import 'dart:convert';
import 'dart:io';

import 'package:cv_writer/models/cv_document.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CvDocument & RoleView', () {
    test('normalizes date dashes and URLs cleanly', () {
      expect(
        normalizeCvDateRange('January 2026- May 2026'),
        'January 2026 \u2013 May 2026',
      );
      expect(
        normalizeCvDateRange('March 2026 - July 2026'),
        'March 2026 \u2013 July 2026',
      );
      expect(normalizeCvUrl('alexmorgan.dev'), 'https://alexmorgan.dev');
      expect(
        normalizeCvUrl('alex.morgan@example.com'),
        'mailto:alex.morgan@example.com',
      );
    });

    test('parses legacy single-reference shape and round-trips cleanly', () {
      final legacy = <String, dynamic>{
        'header': {
          'name': 'Test User',
          'tagline': 'AI & IoT',
          'contact_items': [
            {'text': '+880100000000'},
            {'text': 'LinkedIn', 'link': 'https://linkedin.com/in/x', 'style': 'hyperlink'},
          ],
        },
        'images': {'profile': 'p.jpg', 'signature': 's.jpg'},
        'sections': [
          {
            'type': 'reference',
            'title': 'REFERENCE',
            'name': 'Prof. A',
            'rest': ' — Dept Head',
            'details': 'Email: a@b.com',
          },
        ],
      };

      final doc = CvDocument.fromLegacyJson(legacy);
      expect(doc.sections.single.refItems.length, 1);
      expect(doc.sections.single.refItems.first.name, 'Prof. A');

      final rt = CvDocument.fromLegacyJson(doc.toLegacyJson());
      expect(rt.header.name, 'Test User');
      expect(rt.images.profileFileName, 'p.jpg');
      expect(rt.sections.single.refItems.first.details, 'Email: a@b.com');
    });

    test('imports actual legacy data/cv_data.json if present on disk', () {
      final f = File('data/cv_data.json');
      if (!f.existsSync()) return;
      final decoded = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
      final doc = CvDocument.fromLegacyJson(decoded);
      expect(doc.header.name, isNotEmpty);
      expect(doc.sections.length, greaterThanOrEqualTo(5));
    });

    test('resolveForView filters & reorders without mutating Master', () {
      final ws = CvWorkspace.starter();
      final projSec =
          ws.master.sections.firstWhere((s) => s.type == CvSectionType.entries);
      final firstProjId = projSec.entries.first.id;
      final lastSecId = ws.master.sections.last.id;

      final customView = CvRoleView(
        id: 'custom_ai',
        name: 'AI Only',
        taglineOverride: 'AI Specialist',
        hiddenItemIds: [firstProjId],
        hiddenSectionIds: [lastSecId],
        sectionOrder: [lastSecId, ws.master.sections.first.id],
      );

      final resolved = ws.master.resolveForView(customView);
      expect(resolved.header.tagline, 'AI Specialist');
      expect(resolved.sections.first.id, lastSecId);
      expect(resolved.sections.first.visible, isFalse);

      final resolvedProjSec =
          resolved.sections.firstWhere((s) => s.type == CvSectionType.entries);
      expect(
        resolvedProjSec.entries.firstWhere((e) => e.id == firstProjId).visible,
        isFalse,
      );

      // Master must remain untouched
      expect(projSec.entries.first.visible, isTrue);
      expect(ws.master.sections.last.visible, isTrue);
      expect(ws.master.header.tagline, isNot('AI Specialist'));
    });

    test('CvLayoutStyle.fromWire supports cv1-cv4 and falls back to cv1', () {
      expect(CvLayoutStyle.fromWire('cv1'), CvLayoutStyle.cv1Modern);
      expect(CvLayoutStyle.fromWire('cv2'), CvLayoutStyle.cv2Classic);
      expect(CvLayoutStyle.fromWire('cv3'), CvLayoutStyle.cv3IvyAts);
      expect(CvLayoutStyle.fromWire('cv4'), CvLayoutStyle.cv4Executive);
      expect(CvLayoutStyle.fromWire('unknown_legacy'), CvLayoutStyle.cv1Modern);
      expect(CvLayoutStyle.fromWire(null), CvLayoutStyle.cv1Modern);
    });
  });
}
