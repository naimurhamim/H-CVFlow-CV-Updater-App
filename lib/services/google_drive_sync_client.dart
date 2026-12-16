import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../models/cv_document.dart';

/// Thrown when Google Drive rejects an expired or revoked OAuth token (HTTP 401).
class DriveAuthExpiredException implements Exception {
  const DriveAuthExpiredException([
    this.message = 'Google Drive authorization expired.',
  ]);
  final String message;
  @override
  String toString() => message;
}

/// Domain error thrown for Google Drive REST v3 failures.
class DriveSyncException implements Exception {
  const DriveSyncException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;
  @override
  String toString() => message;
}

/// Pure REST v3 client storing the user's CV workspace inside their own
/// private Google Drive `appDataFolder` (zero third-party servers).
class GoogleDriveSyncClient {
  GoogleDriveSyncClient({
    http.Client? client,
    List<Duration>? retryDelays,
  })  : _client = client ?? http.Client(),
        _retryDelays = retryDelays ??
            const [
              Duration(milliseconds: 600),
              Duration(milliseconds: 1400),
            ];

  static const String appDataScope =
      'https://www.googleapis.com/auth/drive.appdata';
  static const String workspaceFileName = 'cv_writer_workspace_v2.json';

  static const Duration _timeout = Duration(seconds: 25);
  static const Set<int> _retryableCodes = {429, 500, 502, 503, 504};

  final http.Client _client;
  final List<Duration> _retryDelays;

  Future<List<String>> listBackupFileIds(
    Map<String, String> authHeaders,
  ) async {
    final uri = Uri.https('www.googleapis.com', '/drive/v3/files', {
      'spaces': 'appDataFolder',
      'q': "name='$workspaceFileName' and trashed=false",
      'fields': 'files(id,name,modifiedTime)',
      'orderBy': 'modifiedTime desc',
      'pageSize': '10',
    });

    final response =
        await _sendWithRetry(() => _client.get(uri, headers: authHeaders));
    _checkAuth(response.statusCode);
    if (response.statusCode != 200) {
      throw _buildException('Could not list Drive CV backups', response);
    }

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    final files = decoded['files'] as List<dynamic>? ?? const [];
    return files
        .whereType<Map>()
        .map((f) => f['id']?.toString() ?? '')
        .where((id) => id.isNotEmpty)
        .toList();
  }

  Future<({CvWorkspace? workspace, String? fileId})> downloadWorkspace(
    Map<String, String> authHeaders,
  ) async {
    final ids = await listBackupFileIds(authHeaders);
    if (ids.isEmpty) return (workspace: null, fileId: null);

    final primaryId = ids.first;
    final uri = Uri.https('www.googleapis.com', '/drive/v3/files/$primaryId', {
      'alt': 'media',
    });
    final response =
        await _sendWithRetry(() => _client.get(uri, headers: authHeaders));
    _checkAuth(response.statusCode);
    if (response.statusCode == 404) return (workspace: null, fileId: null);
    if (response.statusCode != 200) {
      throw _buildException('Could not download Drive CV backup', response);
    }

    final raw = utf8.decode(response.bodyBytes);
    final ws = CvWorkspace.fromJsonString(raw);
    if (ids.length > 1) {
      await _deleteDuplicates(authHeaders, ids.skip(1));
    }
    return (workspace: ws, fileId: primaryId);
  }

  Future<String> uploadWorkspace(
    Map<String, String> authHeaders,
    CvWorkspace workspace, {
    String? knownFileId,
  }) async {
    final bytes = utf8.encode(workspace.toJsonString());

    if (knownFileId != null && knownFileId.isNotEmpty) {
      final patched = await _patchMedia(authHeaders, knownFileId, bytes);
      if (patched) return knownFileId;
    }

    final existingIds = await listBackupFileIds(authHeaders);
    if (existingIds.isNotEmpty) {
      final targetId = existingIds.first;
      final patched = await _patchMedia(authHeaders, targetId, bytes);
      if (patched) {
        if (existingIds.length > 1) {
          await _deleteDuplicates(authHeaders, existingIds.skip(1));
        }
        return targetId;
      }
    }

    return _createMultipart(authHeaders, utf8.decode(bytes));
  }

  /// Optional helper to upload a generated PDF/DOCX into user's Drive when requested.
  Future<String> uploadExportedFile(
    Map<String, String> authHeaders,
    String filename,
    Uint8List fileBytes,
    String mimeType,
  ) async {
    const boundary = 'cv_writer_export_upload_v1';
    final metaJson = jsonEncode({
      'name': filename,
      'mimeType': mimeType,
    });
    final headerPart = utf8.encode(
      '--$boundary\r\n'
      'Content-Type: application/json; charset=UTF-8\r\n\r\n'
      '$metaJson\r\n'
      '--$boundary\r\n'
      'Content-Type: $mimeType\r\n\r\n',
    );
    final footerPart = utf8.encode('\r\n--$boundary--\r\n');
    final body = BytesBuilder(copy: false)
      ..add(headerPart)
      ..add(fileBytes)
      ..add(footerPart);

    final uri = Uri.https(
      'www.googleapis.com',
      '/upload/drive/v3/files',
      {'uploadType': 'multipart', 'fields': 'id,webViewLink'},
    );
    final headers = <String, String>{
      ...authHeaders,
      'Content-Type': 'multipart/related; boundary=$boundary',
    };
    final response = await _sendWithRetry(
      () => _client.post(uri, headers: headers, body: body.toBytes()),
    );
    _checkAuth(response.statusCode);
    if (response.statusCode != 200 && response.statusCode != 201) {
      throw _buildException('Could not upload exported file to Drive', response);
    }
    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    return (decoded['webViewLink'] ?? decoded['id'] ?? '').toString();
  }

  Future<bool> _patchMedia(
    Map<String, String> authHeaders,
    String fileId,
    List<int> bodyBytes,
  ) async {
    final uri = Uri.https(
      'www.googleapis.com',
      '/upload/drive/v3/files/$fileId',
      {'uploadType': 'media', 'fields': 'id'},
    );
    final headers = <String, String>{
      ...authHeaders,
      'Content-Type': 'application/json; charset=UTF-8',
    };
    final response = await _sendWithRetry(
      () => _client.patch(uri, headers: headers, body: bodyBytes),
    );
    _checkAuth(response.statusCode);
    if (response.statusCode == 404) return false;
    if (response.statusCode != 200) {
      throw _buildException('Could not update Drive CV backup', response);
    }
    return true;
  }

  Future<String> _createMultipart(
    Map<String, String> authHeaders,
    String contentJson,
  ) async {
    const boundary = 'cv_writer_drive_sync_v2';
    final metaJson = jsonEncode({
      'name': workspaceFileName,
      'parents': ['appDataFolder'],
      'mimeType': 'application/json',
    });
    final body = '--$boundary\r\n'
        'Content-Type: application/json; charset=UTF-8\r\n\r\n'
        '$metaJson\r\n'
        '--$boundary\r\n'
        'Content-Type: application/json; charset=UTF-8\r\n\r\n'
        '$contentJson\r\n'
        '--$boundary--\r\n';
    final uri = Uri.https(
      'www.googleapis.com',
      '/upload/drive/v3/files',
      {'uploadType': 'multipart', 'fields': 'id'},
    );
    final headers = <String, String>{
      ...authHeaders,
      'Content-Type': 'multipart/related; boundary=$boundary',
    };
    final response = await _sendWithRetry(
      () => _client.post(uri, headers: headers, body: utf8.encode(body)),
    );
    _checkAuth(response.statusCode);
    if (response.statusCode != 200 && response.statusCode != 201) {
      throw _buildException('Could not create Drive CV backup', response);
    }
    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    final id = decoded['id']?.toString() ?? '';
    if (id.isEmpty) {
      throw const DriveSyncException('Drive did not return a file ID.');
    }
    return id;
  }

  Future<http.Response> _sendWithRetry(
    Future<http.Response> Function() send,
  ) async {
    for (var attempt = 0; attempt <= _retryDelays.length; attempt++) {
      try {
        final response = await send().timeout(_timeout);
        if (_retryableCodes.contains(response.statusCode) &&
            attempt < _retryDelays.length) {
          await Future<void>.delayed(_retryDelays[attempt]);
          continue;
        }
        return response;
      } on TimeoutException {
        if (attempt >= _retryDelays.length) rethrow;
      } on SocketException {
        if (attempt >= _retryDelays.length) rethrow;
      } on http.ClientException {
        if (attempt >= _retryDelays.length) rethrow;
      }
      await Future<void>.delayed(_retryDelays[attempt]);
    }
    throw const DriveSyncException(
      'Google Drive request failed after multiple attempts.',
    );
  }

  static DriveSyncException _buildException(
    String action,
    http.Response response,
  ) {
    String? msg;
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map && decoded['error'] is Map) {
        msg = (decoded['error'] as Map)['message']?.toString().trim();
      }
    } catch (_) {}
    if (msg != null && msg.isNotEmpty) {
      return DriveSyncException(
        '$action (HTTP ${response.statusCode}): $msg',
        statusCode: response.statusCode,
      );
    }
    return DriveSyncException(
      '$action (HTTP ${response.statusCode}).',
      statusCode: response.statusCode,
    );
  }

  Future<void> _deleteDuplicates(
    Map<String, String> authHeaders,
    Iterable<String> fileIds,
  ) async {
    for (final id in fileIds) {
      try {
        final uri = Uri.https('www.googleapis.com', '/drive/v3/files/$id');
        await _client.delete(uri, headers: authHeaders).timeout(_timeout);
      } catch (_) {}
    }
  }

  static void _checkAuth(int statusCode) {
    if (statusCode == 401) {
      throw const DriveAuthExpiredException();
    }
  }
}
