import 'dart:convert';
import 'dart:typed_data';

import 'package:uuid/uuid.dart';

import 'security_settings.dart';

const _uuid = Uuid();

String _genId([String prefix = 'id']) =>
    '${prefix}_${_uuid.v4().substring(0, 8)}';

/// Normalizes hyphen date ranges like `March 2026 - July 2026` or
/// `January 2026- May 2026` into clean en-dash `March 2026 – July 2026`.
String normalizeCvDateRange(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '';
  return trimmed.replaceAllMapped(
    RegExp(r'(\b\d{4})\s*-\s*([A-Za-z0-9])'),
    (m) => '${m[1]} \u2013 ${m[2]}',
  );
}

/// Normalizes external URLs (adds https:// if omitted for non-mailto links).
String normalizeCvUrl(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '';
  final lower = trimmed.toLowerCase();
  if (lower.startsWith('http://') ||
      lower.startsWith('https://') ||
      lower.startsWith('mailto:') ||
      lower.startsWith('tel:')) {
    return trimmed;
  }
  if (trimmed.contains('@') && !trimmed.contains('/')) {
    return 'mailto:$trimmed';
  }
  return 'https://$trimmed';
}

enum CvLayoutStyle {
  cv1Modern(
    'cv1',
    'CV1 · Modern',
    shortCode: 'CV1',
    title: 'Modern ATS',
    subtitle: 'Clean Sans-serif · Tech & Startup',
    tag: 'Sans ATS',
  ),
  cv2Classic(
    'cv2',
    'CV2 · Classic',
    shortCode: 'CV2',
    title: 'Classic Photo',
    subtitle: 'Photo & Signature · Local & Formal',
    tag: 'Photo + Sign',
  ),
  cv3IvyAts(
    'cv3',
    'CV3 · Ivy ATS',
    shortCode: 'CV3',
    title: 'Ivy / Jake ATS',
    subtitle: 'Harvard Serif · FAANG, AI & Global',
    tag: 'Serif ATS',
  ),
  cv4Executive(
    'cv4',
    'CV4 · Executive',
    shortCode: 'CV4',
    title: 'Executive Minimal',
    subtitle: 'Corporate Serif · Finance & MNC',
    tag: 'Corporate',
  );

  const CvLayoutStyle(
    this.wireName,
    this.label, {
    required this.shortCode,
    required this.title,
    required this.subtitle,
    required this.tag,
  });

  final String wireName;
  final String label;
  final String shortCode;
  final String title;
  final String subtitle;
  final String tag;

  static CvLayoutStyle fromWire(String? raw) {
    for (final v in values) {
      if (v.wireName == raw) return v;
    }
    return CvLayoutStyle.cv1Modern;
  }
}

enum CvDensity {
  compact('compact', 'Compact'),
  standard('standard', 'Standard'),
  relaxed('relaxed', 'Relaxed');

  const CvDensity(this.wireName, this.label);
  final String wireName;
  final String label;

  static CvDensity fromWire(String? raw) {
    for (final v in values) {
      if (v.wireName == raw) return v;
    }
    return CvDensity.standard;
  }
}

enum CvSectionType {
  text('text', 'Paragraph'),
  skills('skills', 'Skills'),
  entries('entries', 'Projects / Entries'),
  bulletList('bullet_list', 'Certifications / List'),
  education('education', 'Education'),
  inlineList('inline_list', 'Languages / Inline'),
  reference('reference', 'Reference');

  const CvSectionType(this.wireName, this.label);
  final String wireName;
  final String label;

  static CvSectionType fromWire(String? raw) {
    for (final t in values) {
      if (t.wireName == raw) return t;
    }
    return CvSectionType.text;
  }
}

class CvContactItem {
  CvContactItem({
    String? id,
    required this.text,
    this.link = '',
    this.style = '',
  }) : id = id ?? _genId('cnt');

  final String id;
  final String text;
  final String link;
  final String style;

  bool get isHyperlink => style == 'hyperlink';

  CvContactItem copyWith({
    String? id,
    String? text,
    String? link,
    String? style,
  }) {
    return CvContactItem(
      id: id ?? this.id,
      text: text ?? this.text,
      link: link ?? this.link,
      style: style ?? this.style,
    );
  }

  factory CvContactItem.fromJson(Map<String, dynamic> json) {
    return CvContactItem(
      id: json['id']?.toString(),
      text: (json['text'] ?? '').toString(),
      link: (json['link'] ?? '').toString(),
      style: (json['style'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'text': text,
        if (link.isNotEmpty) 'link': link,
        if (style.isNotEmpty) 'style': style,
      };
}

class CvHeader {
  CvHeader({
    required this.name,
    required this.tagline,
    required List<CvContactItem> contactItems,
  }) : contactItems = List<CvContactItem>.from(contactItems);

  final String name;
  final String tagline;
  final List<CvContactItem> contactItems;

  CvHeader copyWith({
    String? name,
    String? tagline,
    List<CvContactItem>? contactItems,
  }) {
    return CvHeader(
      name: name ?? this.name,
      tagline: tagline ?? this.tagline,
      contactItems: contactItems ??
          this.contactItems.map((e) => e.copyWith()).toList(),
    );
  }

  factory CvHeader.fromJson(Map<String, dynamic> json) {
    final rawContacts = json['contact_items'] as List<dynamic>? ?? const [];
    return CvHeader(
      name: (json['name'] ?? '').toString(),
      tagline: (json['tagline'] ?? '').toString(),
      contactItems: rawContacts
          .whereType<Map>()
          .map((e) => CvContactItem.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'tagline': tagline,
        'contact_items': contactItems.map((e) => e.toJson()).toList(),
      };
}

class CvImages {
  const CvImages({
    this.profileFileName = '',
    this.signatureFileName = '',
    this.profileBase64 = '',
    this.signatureBase64 = '',
  });

  final String profileFileName;
  final String signatureFileName;
  final String profileBase64;
  final String signatureBase64;

  Uint8List? get profileBytes => _decode(profileBase64);
  Uint8List? get signatureBytes => _decode(signatureBase64);

  static Uint8List? _decode(String b64) {
    final trimmed = b64.trim();
    if (trimmed.isEmpty) return null;
    try {
      return base64Decode(trimmed);
    } catch (_) {
      return null;
    }
  }

  CvImages copyWith({
    String? profileFileName,
    String? signatureFileName,
    String? profileBase64,
    String? signatureBase64,
  }) {
    return CvImages(
      profileFileName: profileFileName ?? this.profileFileName,
      signatureFileName: signatureFileName ?? this.signatureFileName,
      profileBase64: profileBase64 ?? this.profileBase64,
      signatureBase64: signatureBase64 ?? this.signatureBase64,
    );
  }

  factory CvImages.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const CvImages();
    return CvImages(
      profileFileName: (json['profile'] ?? '').toString(),
      signatureFileName: (json['signature'] ?? '').toString(),
      profileBase64: (json['profile_base64'] ?? '').toString(),
      signatureBase64: (json['signature_base64'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson({bool includeBase64 = true}) => {
        'profile': profileFileName,
        'signature': signatureFileName,
        if (includeBase64 && profileBase64.isNotEmpty)
          'profile_base64': profileBase64,
        if (includeBase64 && signatureBase64.isNotEmpty)
          'signature_base64': signatureBase64,
      };
}

class CvSkillRow {
  CvSkillRow({
    String? id,
    required this.label,
    required this.content,
    this.visible = true,
  }) : id = id ?? _genId('sk');

  final String id;
  final String label;
  final String content;
  final bool visible;

  CvSkillRow copyWith({
    String? id,
    String? label,
    String? content,
    bool? visible,
  }) {
    return CvSkillRow(
      id: id ?? this.id,
      label: label ?? this.label,
      content: content ?? this.content,
      visible: visible ?? this.visible,
    );
  }

  factory CvSkillRow.fromJson(Map<String, dynamic> json) {
    return CvSkillRow(
      id: json['id']?.toString(),
      label: (json['label'] ?? '').toString(),
      content: (json['content'] ?? '').toString(),
      visible: json['visible'] != false,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'content': content,
        if (!visible) 'visible': false,
      };
}

class CvEntry {
  CvEntry({
    String? id,
    required this.name,
    this.duration = '',
    this.subtitle = '',
    this.link = '',
    this.linkLabel = '',
    List<String>? bullets,
    this.visible = true,
  })  : id = id ?? _genId('ent'),
        bullets = List<String>.from(bullets ?? const []);

  final String id;
  final String name;
  final String duration;
  final String subtitle;
  final String link;
  final String linkLabel;
  final List<String> bullets;
  final bool visible;

  CvEntry copyWith({
    String? id,
    String? name,
    String? duration,
    String? subtitle,
    String? link,
    String? linkLabel,
    List<String>? bullets,
    bool? visible,
  }) {
    return CvEntry(
      id: id ?? this.id,
      name: name ?? this.name,
      duration: duration ?? this.duration,
      subtitle: subtitle ?? this.subtitle,
      link: link ?? this.link,
      linkLabel: linkLabel ?? this.linkLabel,
      bullets: bullets ?? List<String>.from(this.bullets),
      visible: visible ?? this.visible,
    );
  }

  factory CvEntry.fromJson(Map<String, dynamic> json) {
    final rawBullets = json['bullets'] as List<dynamic>? ?? const [];
    return CvEntry(
      id: json['id']?.toString(),
      name: (json['name'] ?? '').toString(),
      duration: (json['duration'] ?? '').toString(),
      subtitle: (json['subtitle'] ?? '').toString(),
      link: (json['link'] ?? '').toString(),
      linkLabel: (json['link_label'] ?? '').toString(),
      bullets: rawBullets.map((e) => e.toString()).toList(),
      visible: json['visible'] != false,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'duration': duration,
        'subtitle': subtitle,
        'link': link,
        'link_label': linkLabel,
        'bullets': bullets,
        if (!visible) 'visible': false,
      };
}

class CvTrailingLine {
  CvTrailingLine({
    this.label = 'Other',
    List<String>? items,
  }) : items = List<String>.from(items ?? const []);

  final String label;
  final List<String> items;

  CvTrailingLine copyWith({String? label, List<String>? items}) {
    return CvTrailingLine(
      label: label ?? this.label,
      items: items ?? List<String>.from(this.items),
    );
  }

  factory CvTrailingLine.fromJson(Map<String, dynamic>? json) {
    if (json == null) return CvTrailingLine();
    final raw = json['items'] as List<dynamic>? ?? const [];
    return CvTrailingLine(
      label: (json['label'] ?? 'Other').toString(),
      items: raw.map((e) => e.toString()).toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'label': label,
        'items': items,
      };
}

class CvCertItem {
  CvCertItem({
    String? id,
    required this.title,
    this.meta = '',
    this.link = '',
    this.visible = true,
  }) : id = id ?? _genId('ct');

  final String id;
  final String title;
  final String meta;
  final String link;
  final bool visible;

  CvCertItem copyWith({
    String? id,
    String? title,
    String? meta,
    String? link,
    bool? visible,
  }) {
    return CvCertItem(
      id: id ?? this.id,
      title: title ?? this.title,
      meta: meta ?? this.meta,
      link: link ?? this.link,
      visible: visible ?? this.visible,
    );
  }

  factory CvCertItem.fromJson(Map<String, dynamic> json) {
    return CvCertItem(
      id: json['id']?.toString(),
      title: (json['title'] ?? '').toString(),
      meta: (json['meta'] ?? '').toString(),
      link: (json['link'] ?? '').toString(),
      visible: json['visible'] != false,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'meta': meta,
        'link': link,
        if (!visible) 'visible': false,
      };
}

class CvEducationEntry {
  CvEducationEntry({
    String? id,
    required this.name,
    this.right = '',
    this.subtitle = '',
    this.rightSub = '',
    this.link = '',
    this.visible = true,
  }) : id = id ?? _genId('ed');

  final String id;
  final String name;
  final String right;
  final String subtitle;
  final String rightSub;
  final String link;
  final bool visible;

  CvEducationEntry copyWith({
    String? id,
    String? name,
    String? right,
    String? subtitle,
    String? rightSub,
    String? link,
    bool? visible,
  }) {
    return CvEducationEntry(
      id: id ?? this.id,
      name: name ?? this.name,
      right: right ?? this.right,
      subtitle: subtitle ?? this.subtitle,
      rightSub: rightSub ?? this.rightSub,
      link: link ?? this.link,
      visible: visible ?? this.visible,
    );
  }

  factory CvEducationEntry.fromJson(Map<String, dynamic> json) {
    return CvEducationEntry(
      id: json['id']?.toString(),
      name: (json['name'] ?? '').toString(),
      right: (json['right'] ?? '').toString(),
      subtitle: (json['subtitle'] ?? '').toString(),
      rightSub: (json['right_sub'] ?? '').toString(),
      link: (json['link'] ?? '').toString(),
      visible: json['visible'] != false,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'right': right,
        'subtitle': subtitle,
        'right_sub': rightSub,
        'link': link,
        if (!visible) 'visible': false,
      };
}

class CvInlineItem {
  CvInlineItem({
    String? id,
    required this.bold,
    this.rest = '',
    this.visible = true,
  }) : id = id ?? _genId('in');

  final String id;
  final String bold;
  final String rest;
  final bool visible;

  CvInlineItem copyWith({
    String? id,
    String? bold,
    String? rest,
    bool? visible,
  }) {
    return CvInlineItem(
      id: id ?? this.id,
      bold: bold ?? this.bold,
      rest: rest ?? this.rest,
      visible: visible ?? this.visible,
    );
  }

  factory CvInlineItem.fromJson(Map<String, dynamic> json) {
    return CvInlineItem(
      id: json['id']?.toString(),
      bold: (json['bold'] ?? '').toString(),
      rest: (json['rest'] ?? '').toString(),
      visible: json['visible'] != false,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'bold': bold,
        'rest': rest,
        if (!visible) 'visible': false,
      };
}

class CvReferenceItem {
  CvReferenceItem({
    String? id,
    required this.name,
    this.rest = '',
    this.details = '',
    this.visible = true,
  }) : id = id ?? _genId('rf');

  final String id;
  final String name;
  final String rest;
  final String details;
  final bool visible;

  CvReferenceItem copyWith({
    String? id,
    String? name,
    String? rest,
    String? details,
    bool? visible,
  }) {
    return CvReferenceItem(
      id: id ?? this.id,
      name: name ?? this.name,
      rest: rest ?? this.rest,
      details: details ?? this.details,
      visible: visible ?? this.visible,
    );
  }

  factory CvReferenceItem.fromJson(Map<String, dynamic> json) {
    return CvReferenceItem(
      id: json['id']?.toString(),
      name: (json['name'] ?? '').toString(),
      rest: (json['rest'] ?? '').toString(),
      details: (json['details'] ?? '').toString(),
      visible: json['visible'] != false,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'rest': rest,
        'details': details,
        if (!visible) 'visible': false,
      };
}

class CvSection {
  CvSection({
    String? id,
    required this.type,
    required this.title,
    this.visible = true,
    this.collapsed = false,
    this.body = '',
    List<CvSkillRow>? rows,
    List<CvEntry>? entries,
    CvTrailingLine? trailingLine,
    List<CvCertItem>? certItems,
    List<CvEducationEntry>? eduEntries,
    List<CvInlineItem>? inlineItems,
    List<CvReferenceItem>? refItems,
  })  : id = id ?? _genId('sec'),
        rows = List<CvSkillRow>.from(rows ?? const []),
        entries = List<CvEntry>.from(entries ?? const []),
        trailingLine = trailingLine ?? CvTrailingLine(),
        certItems = List<CvCertItem>.from(certItems ?? const []),
        eduEntries = List<CvEducationEntry>.from(eduEntries ?? const []),
        inlineItems = List<CvInlineItem>.from(inlineItems ?? const []),
        refItems = List<CvReferenceItem>.from(refItems ?? const []);

  final String id;
  final CvSectionType type;
  final String title;
  final bool visible;
  final bool collapsed;
  final String body;
  final List<CvSkillRow> rows;
  final List<CvEntry> entries;
  final CvTrailingLine trailingLine;
  final List<CvCertItem> certItems;
  final List<CvEducationEntry> eduEntries;
  final List<CvInlineItem> inlineItems;
  final List<CvReferenceItem> refItems;

  int get totalItemCount {
    switch (type) {
      case CvSectionType.text:
        return body.trim().isEmpty ? 0 : 1;
      case CvSectionType.skills:
        return rows.length;
      case CvSectionType.entries:
        return entries.length;
      case CvSectionType.bulletList:
        return certItems.length;
      case CvSectionType.education:
        return eduEntries.length;
      case CvSectionType.inlineList:
        return inlineItems.length;
      case CvSectionType.reference:
        return refItems.length;
    }
  }

  int get visibleItemCount {
    switch (type) {
      case CvSectionType.text:
        return body.trim().isEmpty ? 0 : 1;
      case CvSectionType.skills:
        return rows.where((r) => r.visible).length;
      case CvSectionType.entries:
        return entries.where((e) => e.visible).length;
      case CvSectionType.bulletList:
        return certItems.where((i) => i.visible).length;
      case CvSectionType.education:
        return eduEntries.where((e) => e.visible).length;
      case CvSectionType.inlineList:
        return inlineItems.where((i) => i.visible).length;
      case CvSectionType.reference:
        return refItems.where((r) => r.visible).length;
    }
  }

  CvSection copyWith({
    String? id,
    CvSectionType? type,
    String? title,
    bool? visible,
    bool? collapsed,
    String? body,
    List<CvSkillRow>? rows,
    List<CvEntry>? entries,
    CvTrailingLine? trailingLine,
    List<CvCertItem>? certItems,
    List<CvEducationEntry>? eduEntries,
    List<CvInlineItem>? inlineItems,
    List<CvReferenceItem>? refItems,
  }) {
    return CvSection(
      id: id ?? this.id,
      type: type ?? this.type,
      title: title ?? this.title,
      visible: visible ?? this.visible,
      collapsed: collapsed ?? this.collapsed,
      body: body ?? this.body,
      rows: rows ?? this.rows.map((e) => e.copyWith()).toList(),
      entries: entries ?? this.entries.map((e) => e.copyWith()).toList(),
      trailingLine: trailingLine ?? this.trailingLine.copyWith(),
      certItems: certItems ?? this.certItems.map((e) => e.copyWith()).toList(),
      eduEntries:
          eduEntries ?? this.eduEntries.map((e) => e.copyWith()).toList(),
      inlineItems:
          inlineItems ?? this.inlineItems.map((e) => e.copyWith()).toList(),
      refItems: refItems ?? this.refItems.map((e) => e.copyWith()).toList(),
    );
  }

  factory CvSection.emptyForType(CvSectionType type) {
    switch (type) {
      case CvSectionType.text:
        return CvSection(type: type, title: 'NEW SECTION', body: '');
      case CvSectionType.skills:
        return CvSection(type: type, title: 'TECHNICAL SKILLS');
      case CvSectionType.entries:
        return CvSection(type: type, title: 'EXPERIENCE / PROJECTS');
      case CvSectionType.bulletList:
        return CvSection(type: type, title: 'CERTIFICATIONS');
      case CvSectionType.education:
        return CvSection(type: type, title: 'EDUCATION');
      case CvSectionType.inlineList:
        return CvSection(type: type, title: 'LANGUAGES');
      case CvSectionType.reference:
        return CvSection(type: type, title: 'REFERENCE');
    }
  }

  factory CvSection.fromJson(Map<String, dynamic> json) {
    final type = CvSectionType.fromWire(json['type']?.toString());
    final rawRows = json['rows'] as List<dynamic>? ?? const [];
    final rawEntries = json['entries'] as List<dynamic>? ?? const [];
    final rawItems = json['items'] as List<dynamic>? ?? const [];

    var refItems = <CvReferenceItem>[];
    if (type == CvSectionType.reference) {
      if (rawItems.isNotEmpty) {
        refItems = rawItems
            .whereType<Map>()
            .map((e) => CvReferenceItem.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      } else {
        final legacyName = (json['name'] ?? '').toString();
        final legacyRest = (json['rest'] ?? '').toString();
        final legacyDetails = (json['details'] ?? '').toString();
        if (legacyName.isNotEmpty ||
            legacyRest.isNotEmpty ||
            legacyDetails.isNotEmpty) {
          refItems = [
            CvReferenceItem(
              name: legacyName,
              rest: legacyRest,
              details: legacyDetails,
            ),
          ];
        }
      }
    }

    return CvSection(
      id: json['id']?.toString(),
      type: type,
      title: (json['title'] ?? '').toString(),
      visible: json['visible'] != false,
      collapsed: json['collapsed'] == true,
      body: (json['body'] ?? '').toString(),
      rows: type == CvSectionType.skills
          ? rawRows
              .whereType<Map>()
              .map((e) => CvSkillRow.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : const [],
      entries: type == CvSectionType.entries
          ? rawEntries
              .whereType<Map>()
              .map((e) => CvEntry.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : const [],
      trailingLine: type == CvSectionType.entries
          ? CvTrailingLine.fromJson(json['trailing_line'] is Map
              ? Map<String, dynamic>.from(json['trailing_line'] as Map)
              : null)
          : null,
      certItems: type == CvSectionType.bulletList
          ? rawItems
              .whereType<Map>()
              .map((e) => CvCertItem.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : const [],
      eduEntries: type == CvSectionType.education
          ? rawEntries
              .whereType<Map>()
              .map((e) =>
                  CvEducationEntry.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : const [],
      inlineItems: type == CvSectionType.inlineList
          ? rawItems
              .whereType<Map>()
              .map((e) => CvInlineItem.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : const [],
      refItems: refItems,
    );
  }

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{
      'id': id,
      'type': type.wireName,
      'title': title,
      if (!visible) 'visible': false,
      if (collapsed) 'collapsed': true,
    };

    switch (type) {
      case CvSectionType.text:
        map['body'] = body;
      case CvSectionType.skills:
        map['rows'] = rows.map((e) => e.toJson()).toList();
      case CvSectionType.entries:
        map['entries'] = entries.map((e) => e.toJson()).toList();
        map['trailing_line'] = trailingLine.toJson();
      case CvSectionType.bulletList:
        map['items'] = certItems.map((e) => e.toJson()).toList();
      case CvSectionType.education:
        map['entries'] = eduEntries.map((e) => e.toJson()).toList();
      case CvSectionType.inlineList:
        map['items'] = inlineItems.map((e) => e.toJson()).toList();
      case CvSectionType.reference:
        map['items'] = refItems.map((e) => e.toJson()).toList();
    }
    return map;
  }
}

class CvDocument {
  CvDocument({
    required this.header,
    required List<CvSection> sections,
    this.images = const CvImages(),
  }) : sections = List<CvSection>.from(sections);

  final CvHeader header;
  final List<CvSection> sections;
  final CvImages images;

  CvDocument copyWith({
    CvHeader? header,
    List<CvSection>? sections,
    CvImages? images,
  }) {
    return CvDocument(
      header: header ?? this.header.copyWith(),
      sections: sections ?? this.sections.map((s) => s.copyWith()).toList(),
      images: images ?? this.images,
    );
  }

  /// Resolves a view-specific [CvDocument] from Master without duplicating data.
  CvDocument resolveForView(CvRoleView view) {
    if (view.isMaster) return copyWith();

    final ordered = <CvSection>[];
    final byId = {for (final s in sections) s.id: s};
    final added = <String>{};

    for (final secId in view.sectionOrder) {
      final sec = byId[secId];
      if (sec != null) {
        ordered.add(sec);
        added.add(secId);
      }
    }
    for (final sec in sections) {
      if (!added.contains(sec.id)) {
        ordered.add(sec);
      }
    }

    final hiddenSec = view.hiddenSectionIds.toSet();
    final hiddenItem = view.hiddenItemIds.toSet();

    final resolvedSections = ordered.map((sec) {
      final secVisible = sec.visible && !hiddenSec.contains(sec.id);
      return sec.copyWith(
        visible: secVisible,
        rows: sec.rows
            .map((r) => r.copyWith(
                visible: r.visible && !hiddenItem.contains(r.id)))
            .toList(),
        entries: sec.entries
            .map((e) => e.copyWith(
                visible: e.visible && !hiddenItem.contains(e.id)))
            .toList(),
        certItems: sec.certItems
            .map((i) => i.copyWith(
                visible: i.visible && !hiddenItem.contains(i.id)))
            .toList(),
        eduEntries: sec.eduEntries
            .map((e) => e.copyWith(
                visible: e.visible && !hiddenItem.contains(e.id)))
            .toList(),
        inlineItems: sec.inlineItems
            .map((i) => i.copyWith(
                visible: i.visible && !hiddenItem.contains(i.id)))
            .toList(),
        refItems: sec.refItems
            .map((r) => r.copyWith(
                visible: r.visible && !hiddenItem.contains(r.id)))
            .toList(),
      );
    }).toList();

    final resolvedTagline = view.taglineOverride.trim().isNotEmpty
        ? view.taglineOverride.trim()
        : header.tagline;

    return CvDocument(
      header: header.copyWith(tagline: resolvedTagline),
      sections: resolvedSections,
      images: images,
    );
  }

  factory CvDocument.fromLegacyJson(Map<String, dynamic> json) {
    final headerMap = json['header'] is Map
        ? Map<String, dynamic>.from(json['header'] as Map)
        : <String, dynamic>{};
    final rawSections = json['sections'] as List<dynamic>? ?? const [];
    final imagesMap = json['images'] is Map
        ? Map<String, dynamic>.from(json['images'] as Map)
        : null;

    return CvDocument(
      header: CvHeader.fromJson(headerMap),
      sections: rawSections
          .whereType<Map>()
          .map((s) => CvSection.fromJson(Map<String, dynamic>.from(s)))
          .toList(),
      images: CvImages.fromJson(imagesMap),
    );
  }

  Map<String, dynamic> toLegacyJson({bool includeImageBase64 = true}) => {
        'header': header.toJson(),
        'images': images.toJson(includeBase64: includeImageBase64),
        'sections': sections.map((s) => s.toJson()).toList(),
      };

  /// Default clean generic starter CV (zero personal data).
  factory CvDocument.starter() {
    return CvDocument(
      header: CvHeader(
        name: 'ALEX MORGAN',
        tagline:
            'Software & AI Engineer | Full-Stack \u2022 Machine Learning \u2022 Cloud Systems',
        contactItems: [
          CvContactItem(id: 'cnt_phone', text: '+1 (555) 014-8920'),
          CvContactItem(
            id: 'cnt_email',
            text: 'alex.morgan@example.com',
            link: 'mailto:alex.morgan@example.com',
          ),
          CvContactItem(
            id: 'cnt_linkedin',
            text: 'LinkedIn',
            link: 'https://www.linkedin.com/in/alex-morgan',
            style: 'hyperlink',
          ),
          CvContactItem(
            id: 'cnt_portfolio',
            text: 'Portfolio',
            link: 'https://alexmorgan.dev/',
            style: 'hyperlink',
          ),
          CvContactItem(id: 'cnt_addr', text: 'San Francisco, CA'),
        ],
      ),
      sections: [
        CvSection(
          id: 'sec_summary',
          type: CvSectionType.text,
          title: 'SUMMARY',
          body:
              'Software & AI Engineer with hands-on experience designing production machine learning pipelines, cross-platform Flutter applications, and resilient cloud backends. Focused on clean architecture, low-latency inference, and reliable developer tooling.',
        ),
        CvSection(
          id: 'sec_skills',
          type: CvSectionType.skills,
          title: 'TECHNICAL SKILLS',
          rows: [
            CvSkillRow(
              id: 'sk_lang',
              label: 'Languages',
              content: 'Python, Dart, TypeScript, C++, SQL',
            ),
            CvSkillRow(
              id: 'sk_ai',
              label: 'AI & Data',
              content: 'PyTorch, OpenCV, TensorFlow, NLP, FastAPI',
            ),
            CvSkillRow(
              id: 'sk_app',
              label: 'Mobile & Web',
              content: 'Flutter, React, Node.js, REST APIs, Docker',
            ),
            CvSkillRow(
              id: 'sk_tools',
              label: 'Tools',
              content: 'Git, GitHub Actions, Linux, PostgreSQL',
            ),
          ],
        ),
        CvSection(
          id: 'sec_projects',
          type: CvSectionType.entries,
          title: 'PROJECTS',
          entries: [
            CvEntry(
              id: 'pr_pulsetrack',
              name: 'PulseTrack \u2013 Real-Time Analytics Engine',
              duration: 'Jan 2025 \u2013 Present',
              subtitle: 'Cloud & Distributed Systems Lab',
              link: 'https://github.com/example/pulsetrack',
              linkLabel: 'github',
              bullets: [
                'Engineered an event-streaming analytics pipeline handling 25k+ telemetry events per minute with sub-50ms p95 aggregation latency.',
                'Built cross-platform dashboard views and automated anomaly alerts with zero-downtime deployment.',
              ],
            ),
            CvEntry(
              id: 'pr_edgevision',
              name: 'EdgeVision \u2013 Smart Object Detector',
              duration: 'Jun 2024 \u2013 Dec 2024',
              subtitle: 'Embedded AI Research Group',
              link: 'https://github.com/example/edgevision',
              linkLabel: 'github',
              bullets: [
                'Quantized compact vision models for embedded ARM hardware, cutting inference memory footprint by 48%.',
                'Implemented offline-first evaluation harnesses and automated ONNX regression benchmarks.',
              ],
            ),
          ],
          trailingLine: CvTrailingLine(
            label: 'Other',
            items: [
              'Smart Home Automation Hub',
              'CLI Markdown Resume Generator',
            ],
          ),
        ),
        CvSection(
          id: 'sec_certs',
          type: CvSectionType.bulletList,
          title: 'CERTIFICATIONS',
          collapsed: true,
          certItems: [
            CvCertItem(
              id: 'ct_cloud',
              title: 'Cloud Practitioner Certification',
              meta: 'Cloud Academy, 2025',
              link: 'https://example.com/cert/cloud',
            ),
            CvCertItem(
              id: 'ct_ml',
              title: 'Applied Machine Learning Specialization',
              meta: 'Online Institute, 2024',
              link: 'https://example.com/cert/ml',
            ),
          ],
        ),
        CvSection(
          id: 'sec_edu',
          type: CvSectionType.education,
          title: 'EDUCATION',
          collapsed: true,
          eduEntries: [
            CvEducationEntry(
              id: 'ed_bsc',
              name: 'B.Sc. in Computer Science & Engineering',
              right: '2021 \u2013 2025',
              subtitle: 'State University of Technology',
              rightSub: 'CGPA: 3.80 / 4.00',
            ),
          ],
        ),
        CvSection(
          id: 'sec_lang',
          type: CvSectionType.inlineList,
          title: 'LANGUAGES',
          collapsed: true,
          inlineItems: [
            CvInlineItem(id: 'lg_en', bold: 'English', rest: ' (Fluent)'),
            CvInlineItem(id: 'lg_es', bold: 'Spanish', rest: ' (Conversational)'),
          ],
        ),
        CvSection(
          id: 'sec_ref',
          type: CvSectionType.reference,
          title: 'REFERENCE',
          collapsed: true,
          refItems: [
            CvReferenceItem(
              id: 'rf_1',
              name: 'Dr. Jordan Taylor',
              rest: ' \u2014 Associate Professor, Department of Computer Science',
              details:
                  'Email: j.taylor@university.example  |  Relation: Academic Advisor',
            ),
          ],
        ),
      ],
    );
  }
}

class CvRoleView {
  CvRoleView({
    required this.id,
    required this.name,
    this.isMaster = false,
    this.taglineOverride = '',
    this.preferredLayout,
    List<String>? hiddenSectionIds,
    List<String>? hiddenItemIds,
    List<String>? sectionOrder,
  })  : hiddenSectionIds = List<String>.from(hiddenSectionIds ?? const []),
        hiddenItemIds = List<String>.from(hiddenItemIds ?? const []),
        sectionOrder = List<String>.from(sectionOrder ?? const []);

  final String id;
  final String name;
  final bool isMaster;
  final String taglineOverride;
  final CvLayoutStyle? preferredLayout;
  final List<String> hiddenSectionIds;
  final List<String> hiddenItemIds;
  final List<String> sectionOrder;

  CvRoleView copyWith({
    String? id,
    String? name,
    bool? isMaster,
    String? taglineOverride,
    CvLayoutStyle? preferredLayout,
    bool clearPreferredLayout = false,
    List<String>? hiddenSectionIds,
    List<String>? hiddenItemIds,
    List<String>? sectionOrder,
  }) {
    return CvRoleView(
      id: id ?? this.id,
      name: name ?? this.name,
      isMaster: isMaster ?? this.isMaster,
      taglineOverride: taglineOverride ?? this.taglineOverride,
      preferredLayout:
          clearPreferredLayout ? null : (preferredLayout ?? this.preferredLayout),
      hiddenSectionIds:
          hiddenSectionIds ?? List<String>.from(this.hiddenSectionIds),
      hiddenItemIds: hiddenItemIds ?? List<String>.from(this.hiddenItemIds),
      sectionOrder: sectionOrder ?? List<String>.from(this.sectionOrder),
    );
  }

  factory CvRoleView.fromJson(Map<String, dynamic> json) {
    final layoutRaw = json['preferred_layout']?.toString();
    return CvRoleView(
      id: (json['id'] ?? _genId('view')).toString(),
      name: (json['name'] ?? 'Custom View').toString(),
      isMaster: json['is_master'] == true,
      taglineOverride: (json['tagline_override'] ?? '').toString(),
      preferredLayout:
          layoutRaw != null && layoutRaw.isNotEmpty
              ? CvLayoutStyle.fromWire(layoutRaw)
              : null,
      hiddenSectionIds:
          (json['hidden_section_ids'] as List<dynamic>? ?? const [])
              .map((e) => e.toString())
              .toList(),
      hiddenItemIds: (json['hidden_item_ids'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      sectionOrder: (json['section_order'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        if (isMaster) 'is_master': true,
        if (taglineOverride.isNotEmpty) 'tagline_override': taglineOverride,
        if (preferredLayout != null)
          'preferred_layout': preferredLayout!.wireName,
        if (hiddenSectionIds.isNotEmpty) 'hidden_section_ids': hiddenSectionIds,
        if (hiddenItemIds.isNotEmpty) 'hidden_item_ids': hiddenItemIds,
        if (sectionOrder.isNotEmpty) 'section_order': sectionOrder,
      };
}

class CvWorkspace {
  CvWorkspace({
    this.schemaVersion = 2,
    required this.updatedAt,
    required this.master,
    required List<CvRoleView> roleViews,
    required this.activeRoleViewId,
    this.activeLayout = CvLayoutStyle.cv1Modern,
    this.density = CvDensity.standard,
    this.customFilename = '',
    this.isStarterPristine = false,
    this.security,
  }) : roleViews = List<CvRoleView>.from(roleViews);

  final int schemaVersion;
  final DateTime updatedAt;
  final CvDocument master;
  final List<CvRoleView> roleViews;
  final String activeRoleViewId;
  final CvLayoutStyle activeLayout;
  final CvDensity density;
  final String customFilename;
  final bool isStarterPristine;
  final SecuritySettings? security;

  CvRoleView get activeRoleView {
    for (final v in roleViews) {
      if (v.id == activeRoleViewId) return v;
    }
    return roleViews.isNotEmpty
        ? roleViews.first
        : CvRoleView(id: 'master', name: 'Master (All)', isMaster: true);
  }

  CvDocument get resolvedDocument => master.resolveForView(activeRoleView);

  String get defaultExportBaseName {
    if (customFilename.trim().isNotEmpty) return customFilename.trim();
    final safe = master.header.name
        .trim()
        .replaceAll(RegExp(r'\s+'), '_')
        .replaceAll(RegExp(r'[^A-Za-z0-9_\-]'), '');
    return 'CVof_${safe.isEmpty ? 'User' : safe}';
  }

  CvWorkspace copyWith({
    int? schemaVersion,
    DateTime? updatedAt,
    CvDocument? master,
    List<CvRoleView>? roleViews,
    String? activeRoleViewId,
    CvLayoutStyle? activeLayout,
    CvDensity? density,
    String? customFilename,
    bool? isStarterPristine,
    SecuritySettings? security,
    bool clearSecurity = false,
  }) {
    return CvWorkspace(
      schemaVersion: schemaVersion ?? this.schemaVersion,
      updatedAt: updatedAt ?? this.updatedAt,
      master: master ?? this.master.copyWith(),
      roleViews: roleViews ?? this.roleViews.map((e) => e.copyWith()).toList(),
      activeRoleViewId: activeRoleViewId ?? this.activeRoleViewId,
      activeLayout: activeLayout ?? this.activeLayout,
      density: density ?? this.density,
      customFilename: customFilename ?? this.customFilename,
      isStarterPristine: isStarterPristine ?? this.isStarterPristine,
      security: clearSecurity ? null : (security ?? this.security),
    );
  }

  factory CvWorkspace.starter({CvDocument? masterDoc}) {
    return CvWorkspace(
      schemaVersion: 2,
      updatedAt: DateTime.now(),
      master: masterDoc ?? CvDocument.starter(),
      roleViews: [
        CvRoleView(id: 'master', name: 'Master (All)', isMaster: true),
        CvRoleView(
          id: 'ai_ml',
          name: 'AI & ML',
          taglineOverride:
              'AI & Machine Learning Engineer | Deep Learning \u2022 Computer Vision \u2022 MLOps',
          preferredLayout: CvLayoutStyle.cv3IvyAts,
        ),
        CvRoleView(
          id: 'formal_classic',
          name: 'Formal Classic',
          preferredLayout: CvLayoutStyle.cv2Classic,
        ),
      ],
      activeRoleViewId: 'master',
      activeLayout: CvLayoutStyle.cv1Modern,
      density: CvDensity.standard,
      isStarterPristine: masterDoc == null,
    );
  }

  factory CvWorkspace.fromJson(Map<String, dynamic> json) {
    final masterRaw = json['master'] is Map
        ? Map<String, dynamic>.from(json['master'] as Map)
        : <String, dynamic>{};
    final viewsRaw = json['role_views'] as List<dynamic>? ?? const [];
    final views = viewsRaw
        .whereType<Map>()
        .map((e) => CvRoleView.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    if (!views.any((v) => v.isMaster)) {
      views.insert(
        0,
        CvRoleView(id: 'master', name: 'Master (All)', isMaster: true),
      );
    }

    final secRaw = json['security'];
    final security = secRaw is Map
        ? SecuritySettings.fromMap(Map<String, dynamic>.from(secRaw))
        : null;

    return CvWorkspace(
      schemaVersion: (json['schema_version'] as num?)?.toInt() ?? 2,
      updatedAt: DateTime.tryParse((json['updated_at'] ?? '').toString()) ??
          DateTime.now(),
      master: CvDocument.fromLegacyJson(masterRaw),
      roleViews: views,
      activeRoleViewId:
          (json['active_role_view_id'] ?? views.first.id).toString(),
      activeLayout: CvLayoutStyle.fromWire(json['active_layout']?.toString()),
      density: CvDensity.fromWire(json['density']?.toString()),
      customFilename: (json['custom_filename'] ?? '').toString(),
      isStarterPristine: json['is_starter_pristine'] == true,
      security: security,
    );
  }

  factory CvWorkspace.fromJsonString(String raw) {
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    return CvWorkspace.fromJson(decoded);
  }

  Map<String, dynamic> toJson({bool includeImageBase64 = true}) => {
        'schema_version': schemaVersion,
        'updated_at': updatedAt.toUtc().toIso8601String(),
        'active_role_view_id': activeRoleViewId,
        'active_layout': activeLayout.wireName,
        'density': density.wireName,
        if (customFilename.isNotEmpty) 'custom_filename': customFilename,
        if (isStarterPristine) 'is_starter_pristine': true,
        if (security != null) 'security': security!.toMap(),
        'role_views': roleViews.map((v) => v.toJson()).toList(),
        'master': master.toLegacyJson(includeImageBase64: includeImageBase64),
      };

  String toJsonString({bool includeImageBase64 = true}) =>
      const JsonEncoder.withIndent('  ')
          .convert(toJson(includeImageBase64: includeImageBase64));
}
