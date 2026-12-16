import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/cv_document.dart';
import '../models/google_account_profile.dart';
import '../services/cv_docx_service.dart';
import '../services/cv_pdf_service.dart';
import '../services/local_storage_service.dart';

class CvExportResult {
  const CvExportResult({
    required this.directoryPath,
    required this.files,
  });

  final String directoryPath;
  final List<({CvLayoutStyle layout, String kind, String path, Uint8List bytes})>
      files;
}

/// Manages active [CvWorkspace], Role Views, Undo/Redo, debounced auto-save,
/// live PDF raster state, and offline Pure Dart PDF/DOCX exports.
class CvWorkspaceProvider extends ChangeNotifier {
  CvWorkspaceProvider({LocalStorageService? storage})
      : _storage = storage ?? LocalStorageService();

  final LocalStorageService _storage;

  CvWorkspace _workspace = CvWorkspace.starter();
  final List<CvWorkspace> _undoStack = [];
  final List<CvWorkspace> _redoStack = [];
  static const int _maxUndo = 30;

  bool _isReady = false;
  bool _importedLegacyOnInit = false;
  Timer? _saveDebounce;
  Timer? _previewDebounce;
  VoidCallback? _onEdited;

  // Cached PDF preview state
  Uint8List? _previewPdfBytes;
  int _previewPageCount = 1;
  bool _previewLoading = false;
  int _previewGenSeq = 0;

  CvWorkspace get workspace => _workspace;
  CvDocument get master => _workspace.master;
  CvDocument get resolvedDoc => _workspace.resolvedDocument;
  CvRoleView get activeRoleView => _workspace.activeRoleView;
  CvLayoutStyle get activeLayout => _workspace.activeLayout;
  CvDensity get density => _workspace.density;
  bool get isReady => _isReady;
  bool get importedLegacyOnInit => _importedLegacyOnInit;
  bool get canUndo => _undoStack.isNotEmpty;
  bool get canRedo => _redoStack.isNotEmpty;

  Uint8List? get previewPdfBytes => _previewPdfBytes;
  int get previewPageCount => _previewPageCount;
  bool get previewLoading => _previewLoading;

  void setOnEditedCallback(VoidCallback? cb) {
    _onEdited = cb;
  }

  Future<void> init() async {
    final loaded = await _storage.loadWorkspace();
    _workspace = loaded.workspace;
    _importedLegacyOnInit = loaded.importedFromLegacy;
    _isReady = true;
    notifyListeners();
    await refreshPreview();
  }

  void _commit(
    CvWorkspace next, {
    bool recordUndo = true,
    bool refreshPdf = true,
    bool notifyCloud = true,
    bool debouncePreview = true,
    bool? preservePristine,
  }) {
    if (recordUndo) {
      _undoStack.add(_workspace);
      if (_undoStack.length > _maxUndo) {
        _undoStack.removeAt(0);
      }
      _redoStack.clear();
    }
    _workspace = next.copyWith(
      updatedAt: DateTime.now(),
      isStarterPristine: preservePristine ?? false,
    );
    notifyListeners();

    _saveDebounce?.cancel();
    _saveDebounce = Timer(const Duration(milliseconds: 450), () async {
      await _storage.saveWorkspace(_workspace);
    });

    if (notifyCloud) {
      _onEdited?.call();
    }
    if (refreshPdf) {
      _previewDebounce?.cancel();
      if (debouncePreview) {
        _previewDebounce = Timer(const Duration(milliseconds: 220), () {
          unawaited(refreshPreview());
        });
      } else {
        unawaited(refreshPreview());
      }
    }
  }

  Future<void> flushSave() async {
    _saveDebounce?.cancel();
    await _storage.saveWorkspace(_workspace);
  }

  void undo() {
    if (_undoStack.isEmpty) return;
    _redoStack.add(_workspace);
    _workspace = _undoStack.removeLast();
    notifyListeners();
    unawaited(_storage.saveWorkspace(_workspace));
    unawaited(refreshPreview());
  }

  void redo() {
    if (_redoStack.isEmpty) return;
    _undoStack.add(_workspace);
    _workspace = _redoStack.removeLast();
    notifyListeners();
    unawaited(_storage.saveWorkspace(_workspace));
    unawaited(refreshPreview());
  }

  Future<void> refreshPreview() async {
    final seq = ++_previewGenSeq;
    _previewLoading = true;
    notifyListeners();
    try {
      final result = await CvPdfService.generatePdf(
        resolvedDoc,
        layout: activeLayout,
        density: density,
      );
      if (seq != _previewGenSeq) return;
      _previewPdfBytes = result.bytes;
      _previewPageCount = result.pageCount;
    } catch (_) {
      // Keep previous preview if transient error.
    } finally {
      if (seq == _previewGenSeq) {
        _previewLoading = false;
        notifyListeners();
      }
    }
  }

  // ==================== LAYOUT, DENSITY & ROLE VIEWS ====================

  void setLayout(CvLayoutStyle layout) {
    if (_workspace.activeLayout == layout) return;
    _commit(
      _workspace.copyWith(activeLayout: layout),
      debouncePreview: false,
    );
  }

  void setDensity(CvDensity density) {
    if (_workspace.density == density) return;
    _commit(
      _workspace.copyWith(density: density),
      debouncePreview: false,
    );
  }

  void setCustomFilename(String name) {
    _commit(_workspace.copyWith(customFilename: name.trim()), refreshPdf: false);
  }

  void switchRoleView(String roleId) {
    final target = _workspace.roleViews.where((v) => v.id == roleId).firstOrNull;
    if (target == null) return;
    _commit(
      _workspace.copyWith(
        activeRoleViewId: target.id,
        activeLayout: target.preferredLayout ?? _workspace.activeLayout,
      ),
      debouncePreview: false,
    );
  }

  void createRoleView({
    required String name,
    String taglineOverride = '',
    CvLayoutStyle? preferredLayout,
  }) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    final id = 'view_${DateTime.now().millisecondsSinceEpoch}';
    final view = CvRoleView(
      id: id,
      name: trimmed,
      taglineOverride: taglineOverride.trim(),
      preferredLayout: preferredLayout,
      sectionOrder: _workspace.master.sections.map((s) => s.id).toList(),
    );
    final updatedViews = [..._workspace.roleViews, view];
    _commit(
      _workspace.copyWith(
        roleViews: updatedViews,
        activeRoleViewId: id,
        activeLayout: preferredLayout ?? _workspace.activeLayout,
      ),
    );
  }

  void deleteRoleView(String roleId) {
    final target = _workspace.roleViews.where((v) => v.id == roleId).firstOrNull;
    if (target == null || target.isMaster) return;
    final remaining =
        _workspace.roleViews.where((v) => v.id != roleId).toList();
    final nextActive = _workspace.activeRoleViewId == roleId
        ? remaining.first.id
        : _workspace.activeRoleViewId;
    _commit(
      _workspace.copyWith(
        roleViews: remaining,
        activeRoleViewId: nextActive,
      ),
    );
  }

  // ==================== HEADER & IMAGES ====================

  void updateHeader(CvHeader header) {
    _commit(_workspace.copyWith(master: master.copyWith(header: header)));
  }

  void setProfileImage(Uint8List bytes, {String filename = 'profile.jpg'}) {
    final b64 = base64Encode(bytes);
    final imgs = master.images.copyWith(
      profileFileName: filename,
      profileBase64: b64,
    );
    _commit(_workspace.copyWith(master: master.copyWith(images: imgs)));
  }

  void setSignatureImage(Uint8List bytes, {String filename = 'signature.png'}) {
    final b64 = base64Encode(bytes);
    final imgs = master.images.copyWith(
      signatureFileName: filename,
      signatureBase64: b64,
    );
    _commit(_workspace.copyWith(master: master.copyWith(images: imgs)));
  }

  void clearProfileImage() {
    final imgs = master.images.copyWith(profileFileName: '', profileBase64: '');
    _commit(_workspace.copyWith(master: master.copyWith(images: imgs)));
  }

  void clearSignatureImage() {
    final imgs =
        master.images.copyWith(signatureFileName: '', signatureBase64: '');
    _commit(_workspace.copyWith(master: master.copyWith(images: imgs)));
  }

  // ==================== SECTIONS & VISIBILITY ====================

  void toggleSectionCollapsed(String sectionId) {
    final updated = master.sections.map((s) {
      return s.id == sectionId ? s.copyWith(collapsed: !s.collapsed) : s;
    }).toList();
    _commit(
      _workspace.copyWith(master: master.copyWith(sections: updated)),
      recordUndo: false,
      refreshPdf: false,
      notifyCloud: false,
    );
  }

  void toggleSectionVisibility(String sectionId) {
    final view = activeRoleView;
    if (view.isMaster) {
      final updated = master.sections
          .map((s) => s.id == sectionId ? s.copyWith(visible: !s.visible) : s)
          .toList();
      _commit(_workspace.copyWith(master: master.copyWith(sections: updated)));
      return;
    }
    final hidden = List<String>.from(view.hiddenSectionIds);
    if (hidden.contains(sectionId)) {
      hidden.remove(sectionId);
    } else {
      hidden.add(sectionId);
    }
    final updatedViews = _workspace.roleViews
        .map((v) =>
            v.id == view.id ? v.copyWith(hiddenSectionIds: hidden) : v)
        .toList();
    _commit(_workspace.copyWith(roleViews: updatedViews));
  }

  void toggleItemVisibility(String sectionId, String itemId) {
    final view = activeRoleView;
    if (view.isMaster) {
      final updatedSections = master.sections.map((s) {
        if (s.id != sectionId) return s;
        return s.copyWith(
          rows: s.rows
              .map((r) => r.id == itemId ? r.copyWith(visible: !r.visible) : r)
              .toList(),
          entries: s.entries
              .map((e) => e.id == itemId ? e.copyWith(visible: !e.visible) : e)
              .toList(),
          certItems: s.certItems
              .map((c) => c.id == itemId ? c.copyWith(visible: !c.visible) : c)
              .toList(),
          eduEntries: s.eduEntries
              .map((e) => e.id == itemId ? e.copyWith(visible: !e.visible) : e)
              .toList(),
          inlineItems: s.inlineItems
              .map((i) => i.id == itemId ? i.copyWith(visible: !i.visible) : i)
              .toList(),
          refItems: s.refItems
              .map((r) => r.id == itemId ? r.copyWith(visible: !r.visible) : r)
              .toList(),
        );
      }).toList();
      _commit(
        _workspace.copyWith(master: master.copyWith(sections: updatedSections)),
      );
      return;
    }

    final hidden = List<String>.from(view.hiddenItemIds);
    if (hidden.contains(itemId)) {
      hidden.remove(itemId);
    } else {
      hidden.add(itemId);
    }
    final updatedViews = _workspace.roleViews
        .map((v) => v.id == view.id ? v.copyWith(hiddenItemIds: hidden) : v)
        .toList();
    _commit(_workspace.copyWith(roleViews: updatedViews));
  }

  void moveSection(String sectionId, int delta) {
    final view = activeRoleView;
    if (view.isMaster) {
      final list = List<CvSection>.from(master.sections);
      final idx = list.indexWhere((s) => s.id == sectionId);
      final target = idx + delta;
      if (idx < 0 || target < 0 || target >= list.length) return;
      final item = list.removeAt(idx);
      list.insert(target, item);
      _commit(_workspace.copyWith(master: master.copyWith(sections: list)));
      return;
    }

    final currentOrder = resolvedDoc.sections.map((s) => s.id).toList();
    final idx = currentOrder.indexOf(sectionId);
    final target = idx + delta;
    if (idx < 0 || target < 0 || target >= currentOrder.length) return;
    final id = currentOrder.removeAt(idx);
    currentOrder.insert(target, id);
    final updatedViews = _workspace.roleViews
        .map((v) =>
            v.id == view.id ? v.copyWith(sectionOrder: currentOrder) : v)
        .toList();
    _commit(_workspace.copyWith(roleViews: updatedViews));
  }

  void addSection(CvSectionType type) {
    final created = CvSection.emptyForType(type);
    final updated = [...master.sections, created];
    _commit(_workspace.copyWith(master: master.copyWith(sections: updated)));
  }

  void removeSection(String sectionId) {
    final updated = master.sections.where((s) => s.id != sectionId).toList();
    _commit(_workspace.copyWith(master: master.copyWith(sections: updated)));
  }

  void updateSection(CvSection updatedSection) {
    final updated = master.sections
        .map((s) => s.id == updatedSection.id ? updatedSection : s)
        .toList();
    _commit(_workspace.copyWith(master: master.copyWith(sections: updated)));
  }

  // ==================== IMPORT / RESET / CLOUD APPLY ====================

  Future<void> importLegacyJson(String raw, {Directory? assetsDir}) async {
    final doc = await _storage.parseLegacyJsonString(raw, assetsDir: assetsDir);
    _commit(_workspace.copyWith(master: doc));
  }

  Future<void> importWorkspaceJson(String raw) async {
    final ws = CvWorkspace.fromJsonString(raw);
    _commit(ws, recordUndo: true, notifyCloud: true);
  }

  void applyCloudWorkspace(CvWorkspace cloud) {
    _commit(
      cloud,
      recordUndo: false,
      notifyCloud: false,
      debouncePreview: false,
      preservePristine: cloud.isStarterPristine,
    );
    unawaited(_storage.saveWorkspace(_workspace));
  }

  void mergeCloudAsRoleView(CvWorkspace cloud, GoogleAccountProfile? acc) {
    final viewName = acc != null
        ? 'Cloud (${acc.email.split('@').first})'
        : 'Cloud Copy';
    final hiddenIds = <String>[];
    final cloudDoc = cloud.resolvedDocument;
    for (final s in cloudDoc.sections) {
      if (!s.visible) hiddenIds.add(s.id);
    }
    final newView = CvRoleView(
      id: 'cloud_${DateTime.now().millisecondsSinceEpoch}',
      name: viewName,
      taglineOverride: cloudDoc.header.tagline,
      preferredLayout: cloud.activeLayout,
      hiddenSectionIds: hiddenIds,
    );
    _commit(
      _workspace.copyWith(
        roleViews: [..._workspace.roleViews, newView],
      ),
    );
  }

  Future<void> resetToStarter() async {
    _saveDebounce?.cancel();
    _previewDebounce?.cancel();
    _commit(
      CvWorkspace.starter(),
      debouncePreview: false,
      preservePristine: true,
    );
  }

  Future<void> wipeForSignOut() async {
    _saveDebounce?.cancel();
    _previewDebounce?.cancel();
    _undoStack.clear();
    _redoStack.clear();
    _previewPdfBytes = null;
    _previewPageCount = 1;
    await _storage.clearAllLocalData();
    _workspace = CvWorkspace.starter();
    notifyListeners();
    await refreshPreview();
  }

  // ==================== EXPORT (PDF + DOCX) ====================

  Future<String> resolveDefaultExportDirectory() async {
    try {
      final docs = await getApplicationDocumentsDirectory();
      final outDir = Directory(p.join(docs.path, 'H-CVFlow'));
      if (!await outDir.exists()) await outDir.create(recursive: true);
      return outDir.path;
    } catch (_) {
      final tmp = await getTemporaryDirectory();
      return tmp.path;
    }
  }

  Future<CvExportResult> exportFiles({
    required String baseFilename,
    required String directoryPath,
    required bool includeCv1,
    required bool includeCv2,
    required bool includePdf,
    required bool includeDocx,
  }) async {
    final cleanBase = baseFilename
        .trim()
        .replaceAll(RegExp(r'\.(pdf|docx)$', caseSensitive: false), '');
    final base =
        cleanBase.isEmpty ? _workspace.defaultExportBaseName : cleanBase;

    final dir = Directory(directoryPath);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }

    final doc = resolvedDoc;
    final generated =
        <({CvLayoutStyle layout, String kind, String path, Uint8List bytes})>[];

    Future<void> produce(CvLayoutStyle style, String suffix) async {
      final stem = '$base$suffix';
      if (includePdf) {
        final pdfRes = await CvPdfService.generatePdf(
          doc,
          layout: style,
          density: density,
        );
        final outFile = File(p.join(dir.path, '$stem.pdf'));
        await outFile.writeAsBytes(pdfRes.bytes, flush: true);
        generated.add((
          layout: style,
          kind: 'pdf',
          path: outFile.path,
          bytes: pdfRes.bytes,
        ));
      }
      if (includeDocx) {
        final docxBytes = await CvDocxService.generateDocx(
          doc,
          layout: style,
        );
        final outFile = File(p.join(dir.path, '$stem.docx'));
        await outFile.writeAsBytes(docxBytes, flush: true);
        generated.add((
          layout: style,
          kind: 'docx',
          path: outFile.path,
          bytes: docxBytes,
        ));
      }
    }

    final bothLayouts = includeCv1 && includeCv2;
    if (includeCv1) {
      await produce(CvLayoutStyle.cv1Modern, bothLayouts ? '_cv1' : '');
    }
    if (includeCv2) {
      await produce(CvLayoutStyle.cv2Classic, bothLayouts ? '_cv2' : '');
    }

    return CvExportResult(directoryPath: dir.path, files: generated);
  }

  @override
  void dispose() {
    _saveDebounce?.cancel();
    _previewDebounce?.cancel();
    super.dispose();
  }
}
