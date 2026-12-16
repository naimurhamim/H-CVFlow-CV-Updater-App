import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/cv_document.dart';

/// Local persistence for [CvWorkspace], portable JSON backup/import,
/// and strict sign-out cache hygiene.
class LocalStorageService {
  LocalStorageService({this.baseDirOverride});

  static const String workspaceFileName = 'workspace.json';
  final Directory? baseDirOverride;

  Future<Directory> _appDataDir() async {
    final base = baseDirOverride ?? await getApplicationSupportDirectory();
    final dir = Directory(p.join(base.path, 'cv_writer'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<File> _workspaceFile() async {
    final dir = await _appDataDir();
    return File(p.join(dir.path, workspaceFileName));
  }

  /// Loads saved [CvWorkspace], or creates a clean generic starter template.
  Future<({CvWorkspace workspace, bool importedFromLegacy})> loadWorkspace() async {
    final file = await _workspaceFile();
    if (await file.exists()) {
      try {
        final raw = await file.readAsString();
        return (
          workspace: CvWorkspace.fromJsonString(raw),
          importedFromLegacy: false,
        );
      } catch (_) {
        // Fall through to clean starter template.
      }
    }

    final starter = CvWorkspace.starter();
    await saveWorkspace(starter);
    return (workspace: starter, importedFromLegacy: false);
  }

  Future<void> saveWorkspace(CvWorkspace workspace) async {
    final file = await _workspaceFile();
    await file.writeAsString(workspace.toJsonString());
  }

  /// Parses legacy `cv_data.json` or v2 backup JSON and embeds matching images from [assetsDir].
  Future<CvDocument> parseLegacyJsonString(
    String rawJson, {
    Directory? assetsDir,
  }) async {
    final decoded = jsonDecode(rawJson) as Map<String, dynamic>;
    final CvDocument doc;
    if (decoded.containsKey('master') && decoded['master'] is Map) {
      doc = CvWorkspace.fromJson(decoded).master;
    } else {
      doc = CvDocument.fromLegacyJson(decoded);
    }

    var images = doc.images;
    if (assetsDir != null) {
      if (images.profileBase64.isEmpty && images.profileFileName.isNotEmpty) {
        final pf = File(p.join(assetsDir.path, images.profileFileName));
        if (await pf.exists()) {
          images = images.copyWith(
            profileBase64: base64Encode(await pf.readAsBytes()),
          );
        }
      }
      if (images.signatureBase64.isEmpty &&
          images.signatureFileName.isNotEmpty) {
        final sf = File(p.join(assetsDir.path, images.signatureFileName));
        if (await sf.exists()) {
          images = images.copyWith(
            signatureBase64: base64Encode(await sf.readAsBytes()),
          );
        }
      }
    }

    return doc.copyWith(images: images);
  }

  /// Clears all locally cached workspace files and temp backups on sign-out.
  Future<void> clearAllLocalData() async {
    try {
      final dir = await _appDataDir();
      if (await dir.exists()) {
        await for (final entity in dir.list(followLinks: false)) {
          await entity.delete(recursive: true);
        }
      }
    } catch (_) {}

    if (baseDirOverride != null) return;

    try {
      final tmp = await getTemporaryDirectory();
      for (final name in const ['h_cvflow_backup.json', 'cv_writer_backup.json']) {
        final f = File(p.join(tmp.path, name));
        if (await f.exists()) {
          await f.delete();
        }
      }
    } catch (_) {}
  }
}
