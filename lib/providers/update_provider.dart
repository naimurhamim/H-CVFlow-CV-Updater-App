import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../services/update_service.dart';

/// Manages silent startup update checks, top banner state, and manual checks.
class UpdateProvider extends ChangeNotifier {
  UpdateProvider({
    http.Client? httpClient,
    String? currentVersionOverride,
    bool disabled = false,
  })  : _httpClient = httpClient,
        _currentVersionOverride = currentVersionOverride,
        _disabled = disabled;

  UpdateProvider.disabled()
      : _httpClient = null,
        _currentVersionOverride = null,
        _disabled = true;

  final http.Client? _httpClient;
  final String? _currentVersionOverride;
  final bool _disabled;

  AppUpdateInfo? _availableUpdate;
  bool _showTopBanner = false;
  bool _launchPopupShown = false;
  bool _checking = false;
  bool _hasChecked = false;
  bool _disposed = false;

  AppUpdateInfo? get availableUpdate => _availableUpdate;
  bool get hasUpdate => _availableUpdate != null;
  bool get showTopBanner => _showTopBanner && _availableUpdate != null;
  bool get shouldShowLaunchPopup =>
      _availableUpdate != null && !_launchPopupShown;
  bool get isChecking => _checking;

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  /// Checks GitHub Releases silently at launch without blocking or error prompts.
  Future<void> checkSilently({bool force = false}) async {
    if (_disabled || _checking || (_hasChecked && !force) || _disposed) return;
    _checking = true;
    _hasChecked = true;

    try {
      final info = await UpdateService.fetchLatestUpdate(
        client: _httpClient,
        currentVersionOverride: _currentVersionOverride,
      );
      if (_disposed) return;
      if (info == null) {
        if (_availableUpdate != null || _showTopBanner) {
          _availableUpdate = null;
          _showTopBanner = false;
          _safeNotify();
        }
        return;
      }

      final prev = _availableUpdate?.latestVersion;
      _availableUpdate = info;
      _showTopBanner = true;
      if (prev != info.latestVersion) {
        _launchPopupShown = false;
      }
      _safeNotify();
    } finally {
      _checking = false;
    }
  }

  Future<({AppUpdateInfo? update, String? error})> checkManually() async {
    if (_disabled) return (update: null, error: null);
    _checking = true;
    _safeNotify();
    try {
      final res = await UpdateService.fetchUpdateStatus(
        client: _httpClient,
        currentVersionOverride: _currentVersionOverride,
      );
      if (_disposed) return res;
      if (res.update != null) {
        _availableUpdate = res.update;
        _showTopBanner = true;
      }
      return res;
    } finally {
      _checking = false;
      _safeNotify();
    }
  }

  void markLaunchPopupShown() {
    if (_launchPopupShown) return;
    _launchPopupShown = true;
    _safeNotify();
  }

  void dismissTopBanner() {
    if (!_showTopBanner) return;
    _showTopBanner = false;
    _safeNotify();
  }

  void markUpToDate() {
    if (_availableUpdate == null && !_showTopBanner) return;
    _availableUpdate = null;
    _showTopBanner = false;
    _safeNotify();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
