import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/cv_document.dart';
import '../models/google_account_profile.dart';
import '../services/auth_service.dart';
import '../services/cloud_sync_service.dart';
import 'cv_workspace_provider.dart';

enum SyncStatus {
  offline,
  syncing,
  synced,
  conflict,
  error,
}

class SyncConflict {
  const SyncConflict({
    required this.local,
    required this.cloud,
  });

  final CvWorkspace local;
  final CvWorkspace cloud;
}

/// Coordinates Own-Gmail Google Drive `appDataFolder` sync, silent startup
/// reconciliation, conflict detection, debounced auto-sync, and logout hygiene.
class CloudSyncProvider extends ChangeNotifier {
  CloudSyncProvider({
    required CloudSyncService syncService,
    required CvWorkspaceProvider workspaceProvider,
    AuthService? authService,
  })  : _syncService = syncService,
        _workspaceProvider = workspaceProvider,
        _authService = authService;

  static const _prefLastSyncIso = 'cv_cloud_last_sync_iso';
  static const _prefDriveFileId = 'cv_cloud_drive_file_id';

  final CloudSyncService _syncService;
  final CvWorkspaceProvider _workspaceProvider;
  final AuthService? _authService;

  SyncStatus _status = SyncStatus.offline;
  GoogleAccountProfile? _profile;
  DateTime? _lastSyncedAt;
  String? _knownFileId;
  String? _lastError;
  SyncConflict? _pendingConflict;
  Timer? _autoSyncTimer;

  SyncStatus get status => _status;
  GoogleAccountProfile? get profile => _profile;
  DateTime? get lastSyncedAt => _lastSyncedAt;
  String? get lastError => _lastError;
  SyncConflict? get pendingConflict => _pendingConflict;
  bool get isSignedIn => _profile != null;
  bool get isAvailable => _syncService.isAvailable;
  bool get isWindows => _syncService.isWindowsPlatform;
  String get desktopClientId => _syncService.effectiveDesktopClientId;
  String get desktopClientSecret => _syncService.effectiveDesktopClientSecret;
  String get webClientId => _syncService.effectiveWebClientId;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _knownFileId = prefs.getString(_prefDriveFileId);
    final rawSync = prefs.getString(_prefLastSyncIso);
    _lastSyncedAt = rawSync != null ? DateTime.tryParse(rawSync) : null;

    _workspaceProvider.setOnEditedCallback(scheduleAutoSync);
    _authService?.setOnSecurityChanged(scheduleAutoSync);

    final restored = await _syncService.restoreSilentSession();
    if (restored != null) {
      _profile = restored;
      _status = SyncStatus.synced;
      notifyListeners();
      await syncNow(silent: true);
    } else {
      _status = SyncStatus.offline;
      notifyListeners();
    }
  }

  Future<void> saveOAuthConfig({
    String? webClientId,
    String? desktopClientId,
    String? desktopClientSecret,
  }) async {
    await _syncService.saveOAuthConfig(
      webClientId: webClientId,
      desktopClientId: desktopClientId,
      desktopClientSecret: desktopClientSecret,
    );
    notifyListeners();
  }

  void scheduleAutoSync() {
    if (!isSignedIn || _pendingConflict != null) return;
    _autoSyncTimer?.cancel();
    _autoSyncTimer = Timer(const Duration(seconds: 2), () {
      unawaited(syncNow(silent: true));
    });
  }

  Future<bool> signIn() async {
    _lastError = null;
    _status = SyncStatus.syncing;
    notifyListeners();

    try {
      final acc = await _syncService.signInWithGoogle();
      if (acc == null) {
        _status = _profile != null ? SyncStatus.synced : SyncStatus.offline;
        notifyListeners();
        return false;
      }
      _profile = acc;
      await syncNow(promptIfNecessary: true);
      return true;
    } catch (e) {
      _lastError = e.toString();
      _status = SyncStatus.error;
      notifyListeners();
      return false;
    }
  }

  Future<void> syncNow({
    bool silent = false,
    bool promptIfNecessary = false,
  }) async {
    if (!isSignedIn) return;
    _lastError = null;
    _status = SyncStatus.syncing;
    notifyListeners();

    try {
      final remote = await _syncService.fetchDriveWorkspace(
        promptIfNecessary: promptIfNecessary,
      );
      if (remote.fileId != null) {
        _knownFileId = remote.fileId;
      }
      final cloudWs = remote.workspace;
      final localWs = _workspaceProvider.workspace;

      if (cloudWs == null) {
        await _uploadLocal(localWs, promptIfNecessary: promptIfNecessary);
        return;
      }

      // Pristine device / freshly signed-in starter auto-restores cloud CV cleanly.
      if (localWs.isStarterPristine && !_workspaceProvider.canUndo) {
        _workspaceProvider.applyCloudWorkspace(cloudWs);
        await _authService?.applySyncedSecuritySettings(cloudWs.security);
        await _markSynced();
        return;
      }

      final lastSync = _lastSyncedAt;
      final localChangedSinceSync =
          lastSync == null || localWs.updatedAt.isAfter(lastSync);
      final cloudChangedSinceSync =
          lastSync == null || cloudWs.updatedAt.isAfter(lastSync);

      if (lastSync == null &&
          cloudWs.updatedAt
                  .difference(localWs.updatedAt)
                  .inSeconds
                  .abs() >
              5) {
        if (cloudWs.updatedAt.isAfter(localWs.updatedAt) &&
            !_workspaceProvider.canUndo) {
          _workspaceProvider.applyCloudWorkspace(cloudWs);
          await _authService?.applySyncedSecuritySettings(cloudWs.security);
          await _markSynced();
          return;
        }
        _pendingConflict = SyncConflict(local: localWs, cloud: cloudWs);
        _status = SyncStatus.conflict;
        notifyListeners();
        return;
      }

      if (localChangedSinceSync &&
          cloudChangedSinceSync &&
          cloudWs.updatedAt
                  .difference(localWs.updatedAt)
                  .inSeconds
                  .abs() >
              3) {
        _pendingConflict = SyncConflict(local: localWs, cloud: cloudWs);
        _status = SyncStatus.conflict;
        notifyListeners();
        return;
      }

      if (cloudWs.updatedAt.isAfter(localWs.updatedAt)) {
        _workspaceProvider.applyCloudWorkspace(cloudWs);
        await _authService?.applySyncedSecuritySettings(cloudWs.security);
        await _markSynced();
      } else {
        await _authService?.applySyncedSecuritySettings(cloudWs.security);
        await _uploadLocal(localWs, promptIfNecessary: promptIfNecessary);
      }
    } catch (e) {
      _lastError = e.toString();
      _status = SyncStatus.error;
      notifyListeners();
    }
  }

  Future<void> _uploadLocal(
    CvWorkspace ws, {
    bool promptIfNecessary = false,
  }) async {
    final sec = _authService?.exportSecuritySettings();
    final payload = ws.copyWith(
      isStarterPristine: false,
      security: sec ?? ws.security,
    );
    final fileId = await _syncService.saveDriveWorkspace(
      payload,
      knownFileId: _knownFileId,
      promptIfNecessary: promptIfNecessary,
    );
    _knownFileId = fileId;
    await _markSynced();
  }

  Future<void> _markSynced() async {
    _pendingConflict = null;
    _lastSyncedAt = DateTime.now().toUtc();
    _status = SyncStatus.synced;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefLastSyncIso, _lastSyncedAt!.toIso8601String());
    if (_knownFileId != null) {
      await prefs.setString(_prefDriveFileId, _knownFileId!);
    }
    notifyListeners();
  }

  Future<void> resolveConflictKeepLocal() async {
    final conflict = _pendingConflict;
    if (conflict == null) return;
    _pendingConflict = null;
    _status = SyncStatus.syncing;
    notifyListeners();
    try {
      await _uploadLocal(conflict.local, promptIfNecessary: true);
    } catch (e) {
      _lastError = e.toString();
      _status = SyncStatus.error;
      notifyListeners();
    }
  }

  Future<void> resolveConflictKeepCloud() async {
    final conflict = _pendingConflict;
    if (conflict == null) return;
    _pendingConflict = null;
    _workspaceProvider.applyCloudWorkspace(conflict.cloud);
    await _authService?.applySyncedSecuritySettings(conflict.cloud.security);
    await _markSynced();
  }

  Future<void> resolveConflictKeepBoth() async {
    final conflict = _pendingConflict;
    if (conflict == null) return;
    _pendingConflict = null;
    _workspaceProvider.mergeCloudAsRoleView(conflict.cloud, _profile);
    _status = SyncStatus.syncing;
    notifyListeners();
    try {
      await _uploadLocal(
        _workspaceProvider.workspace,
        promptIfNecessary: true,
      );
    } catch (e) {
      _lastError = e.toString();
      _status = SyncStatus.error;
      notifyListeners();
    }
  }

  /// Signs out and wipes ALL local offline CV & PIN cache so previous user data
  /// never remains behind on shared or personal devices.
  Future<void> signOutAndWipeLocal() async {
    _autoSyncTimer?.cancel();
    await _syncService.signOut();
    await _workspaceProvider.wipeForSignOut();
    await _authService?.clearAllOnSignOut();

    _profile = null;
    _knownFileId = null;
    _lastSyncedAt = null;
    _lastError = null;
    _pendingConflict = null;
    _status = SyncStatus.offline;

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefLastSyncIso);
    await prefs.remove(_prefDriveFileId);
    notifyListeners();
  }

  @override
  void dispose() {
    _autoSyncTimer?.cancel();
    super.dispose();
  }
}
