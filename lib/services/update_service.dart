import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme/mono_tokens.dart';
import '../widgets/app_animations.dart';
import '../widgets/mono_surface.dart';

@immutable
class AppUpdateInfo {
  const AppUpdateInfo({
    required this.currentVersion,
    required this.latestVersion,
    required this.notes,
    required this.downloadUrl,
    required this.releasePageUrl,
  });

  final String currentVersion;
  final String latestVersion;
  final String notes;
  final String downloadUrl;
  final String releasePageUrl;
}

class DownloadCancelledException implements Exception {
  const DownloadCancelledException();

  @override
  String toString() => 'Download cancelled';
}

/// Checks GitHub Releases for newer H-CVFlow builds and provides blurred
/// monochrome changelog popups + native in-app APK installation on Android.
class UpdateService {
  static const String _repoOwner = 'naimurhamim';
  static const String _repoName = 'H-CVFlow-CV-Updater-App';
  static const String _apiUrl =
      'https://api.github.com/repos/$_repoOwner/$_repoName/releases/latest';
  static const String _releasesUrl =
      'https://github.com/$_repoOwner/$_repoName/releases/latest';
  static const MethodChannel _nativeChannel =
      MethodChannel('dev.naimurrashid.cv_writer/apk_updater');

  static Future<List<String>> getSupportedAbis() async {
    if (kIsWeb || Platform.isWindows) return const [];
    try {
      final abis = await _nativeChannel.invokeListMethod<String>(
        'getSupportedAbis',
      );
      if (abis != null) return abis;
    } catch (_) {}
    return const [];
  }

  static bool isDirectApkUrl(String url) {
    final parsed = Uri.tryParse(url.trim());
    if (parsed == null) return false;
    return parsed.path.toLowerCase().endsWith('.apk');
  }

  static Future<String> getCurrentVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (info.version.trim().isNotEmpty) {
        return info.version.trim();
      }
    } catch (_) {}
    return '2.1.0';
  }

  /// Compares two semantic version strings (e.g. `v2.1.0` > `2.0.0+1`).
  static bool isVersionNewer(String currentRaw, String latestRaw) {
    final latestParts = _parseVersionParts(latestRaw);
    final currentParts = _parseVersionParts(currentRaw);
    final maxLen = latestParts.length > currentParts.length
        ? latestParts.length
        : currentParts.length;

    for (var i = 0; i < maxLen; i++) {
      final l = i < latestParts.length ? latestParts[i] : 0;
      final c = i < currentParts.length ? currentParts[i] : 0;
      if (l > c) return true;
      if (l < c) return false;
    }
    return false;
  }

  static List<int> _parseVersionParts(String raw) {
    var cleaned = raw.trim();
    if (cleaned.startsWith('v') || cleaned.startsWith('V')) {
      cleaned = cleaned.substring(1);
    }
    cleaned = cleaned.split('+').first.split('-').first;
    if (cleaned.isEmpty) return const [0];
    return cleaned
        .split('.')
        .map((segment) => int.tryParse(segment.trim()) ?? 0)
        .toList();
  }

  /// Picks the best asset URL across release binaries for Android or Windows.
  static String selectPreferredAssetUrl(
    List<dynamic> assets, {
    required String fallbackUrl,
    required bool isWindows,
    List<String>? supportedAbis,
  }) {
    if (isWindows) {
      String? exeUrl;
      String? zipUrl;
      for (final asset in assets) {
        if (asset is! Map) continue;
        final url = asset['browser_download_url']?.toString().trim() ?? '';
        final name = asset['name']?.toString().trim().toLowerCase() ?? '';
        if (url.isEmpty) continue;
        final pathLower = Uri.tryParse(url)?.path.toLowerCase() ?? '';
        if (pathLower.endsWith('.exe') || name.endsWith('.exe')) {
          exeUrl ??= url;
        } else if (pathLower.endsWith('.zip') || name.endsWith('.zip')) {
          zipUrl ??= url;
        }
      }
      return exeUrl ?? zipUrl ?? fallbackUrl;
    }

    final apkEntries = <({String url, String combined})>[];
    String? universalUrl;
    String? arm64Url;
    String? firstApkUrl;

    for (final asset in assets) {
      if (asset is! Map) continue;
      final url = asset['browser_download_url']?.toString().trim() ?? '';
      if (url.isEmpty) continue;
      final name = asset['name']?.toString().trim() ?? '';
      final pathLower = Uri.tryParse(url)?.path.toLowerCase() ?? '';
      if (!pathLower.endsWith('.apk') && !name.toLowerCase().endsWith('.apk')) {
        continue;
      }

      final combined = '$name $url'.toLowerCase();
      apkEntries.add((url: url, combined: combined));
      firstApkUrl ??= url;
      if (combined.contains('universal')) {
        universalUrl ??= url;
      } else if (combined.contains('arm64-v8a') || combined.contains('arm64')) {
        arm64Url ??= url;
      }
    }

    if (supportedAbis != null && supportedAbis.isNotEmpty) {
      for (final rawAbi in supportedAbis) {
        final abi = rawAbi.trim().toLowerCase();
        if (abi.isEmpty) continue;
        for (final entry in apkEntries) {
          if (entry.combined.contains(abi)) {
            return entry.url;
          }
        }
      }
    }

    return universalUrl ?? arm64Url ?? firstApkUrl ?? fallbackUrl;
  }

  @visibleForTesting
  static AppUpdateInfo? parseReleasePayload(
    String body, {
    required String currentVersion,
    required bool isWindows,
    List<String>? supportedAbis,
  }) {
    final data = jsonDecode(body) as Map<String, dynamic>;
    final rawTag = (data['tag_name'] ?? '0.0.0').toString();
    final latestTag = rawTag.replaceFirst(RegExp(r'^[vV]'), '').trim();
    if (!isVersionNewer(currentVersion, latestTag)) {
      return null;
    }

    final notes = (data['body'] ?? '').toString().trim();
    final pageUrl = (data['html_url'] ?? _releasesUrl).toString();
    final assets = data['assets'];
    final downloadUrl = assets is List
        ? selectPreferredAssetUrl(
            assets,
            fallbackUrl: pageUrl,
            isWindows: isWindows,
            supportedAbis: supportedAbis,
          )
        : pageUrl;

    return AppUpdateInfo(
      currentVersion: currentVersion,
      latestVersion: latestTag,
      notes: notes,
      downloadUrl: downloadUrl,
      releasePageUrl: pageUrl,
    );
  }

  static Future<({AppUpdateInfo? update, String? error})> fetchUpdateStatus({
    http.Client? client,
    String? currentVersionOverride,
  }) async {
    final ownedClient = client == null;
    final httpClient = client ?? http.Client();
    final currentVersion =
        currentVersionOverride ?? await getCurrentVersion();

    try {
      final response = await httpClient
          .get(
            Uri.parse(_apiUrl),
            headers: const {'Accept': 'application/vnd.github.v3+json'},
          )
          .timeout(const Duration(seconds: 12));

      if (response.statusCode == 404) {
        return (update: null, error: null);
      }
      if (response.statusCode != 200) {
        return (
          update: null,
          error: 'Could not check updates (HTTP ${response.statusCode}).',
        );
      }
      final isWindows = !kIsWeb && Platform.isWindows;
      final abis = isWindows ? const <String>[] : await getSupportedAbis();
      final info = parseReleasePayload(
        response.body,
        currentVersion: currentVersion,
        isWindows: isWindows,
        supportedAbis: abis,
      );
      return (update: info, error: null);
    } catch (_) {
      return (
        update: null,
        error: 'Unable to reach GitHub Releases. Check your internet connection.',
      );
    } finally {
      if (ownedClient) {
        httpClient.close();
      }
    }
  }

  static Future<AppUpdateInfo?> fetchLatestUpdate({
    http.Client? client,
    String? currentVersionOverride,
  }) async {
    final res = await fetchUpdateStatus(
      client: client,
      currentVersionOverride: currentVersionOverride,
    );
    return res.update;
  }

  static Future<File> downloadApkToFile({
    required String url,
    required File destination,
    http.Client? client,
    void Function(int receivedBytes, int totalBytes)? onProgress,
    bool Function()? isCancelled,
  }) async {
    final ownedClient = client == null;
    final httpClient = client ?? http.Client();
    await destination.parent.create(recursive: true);
    final partFile = File('${destination.path}.part');
    if (await partFile.exists()) {
      try {
        await partFile.delete();
      } catch (_) {}
    }

    IOSink? sink;
    var succeeded = false;
    try {
      final req = http.Request('GET', Uri.parse(url))
        ..headers['Accept'] = 'application/octet-stream';
      final resp =
          await httpClient.send(req).timeout(const Duration(seconds: 30));

      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw HttpException(
          'Download failed (HTTP ${resp.statusCode})',
          uri: Uri.parse(url),
        );
      }

      final totalBytes = resp.contentLength ?? -1;
      var receivedBytes = 0;
      onProgress?.call(0, totalBytes);

      sink = partFile.openWrite();
      await for (final chunk in resp.stream) {
        if (isCancelled?.call() == true) {
          throw const DownloadCancelledException();
        }
        sink.add(chunk);
        receivedBytes += chunk.length;
        onProgress?.call(receivedBytes, totalBytes);
      }
      await sink.flush();
      await sink.close();
      sink = null;

      if (isCancelled?.call() == true) {
        throw const DownloadCancelledException();
      }
      if (!await partFile.exists() || await partFile.length() == 0) {
        throw const FileSystemException('Downloaded APK file is empty');
      }
      if (await destination.exists()) {
        await destination.delete();
      }
      await partFile.rename(destination.path);
      succeeded = true;
      return destination;
    } finally {
      if (sink != null) {
        try {
          await sink.close();
        } catch (_) {}
      }
      if (!succeeded && await partFile.exists()) {
        try {
          await partFile.delete();
        } catch (_) {}
      }
      if (ownedClient) {
        httpClient.close();
      }
    }
  }

  static Future<String> installApk(String apkPath) async {
    final status = await _nativeChannel.invokeMethod<String>(
      'installApk',
      {'path': apkPath},
    );
    return status ?? 'launched';
  }

  static Future<void> openInstallPermissionSettings() async {
    try {
      await _nativeChannel.invokeMethod<bool>('openInstallPermissionSettings');
    } catch (_) {}
  }

  /// Displays blurred monochrome update popup with notes and in-app install.
  static Future<void> showUpdateDialog(
    BuildContext context,
    AppUpdateInfo info,
  ) {
    return showAppAnimatedDialog<void>(
      context: context,
      builder: (_) => _MonoUpdateDialog(info: info),
    );
  }
}

enum _UpdateStage { info, downloading, installing, needsPermission, error }

class _MonoUpdateDialog extends StatefulWidget {
  const _MonoUpdateDialog({required this.info});
  final AppUpdateInfo info;

  @override
  State<_MonoUpdateDialog> createState() => _MonoUpdateDialogState();
}

class _MonoUpdateDialogState extends State<_MonoUpdateDialog> {
  _UpdateStage _stage = _UpdateStage.info;
  http.Client? _client;
  bool _cancelled = false;
  int _receivedBytes = 0;
  int _totalBytes = -1;
  String? _downloadedPath;
  String? _error;

  @override
  void dispose() {
    _cancelled = true;
    _client?.close();
    super.dispose();
  }

  Future<void> _onUpdateTap() async {
    final isAndroidDirect =
        !kIsWeb && Platform.isAndroid && UpdateService.isDirectApkUrl(widget.info.downloadUrl);

    if (!isAndroidDirect) {
      final uri = Uri.tryParse(widget.info.downloadUrl) ??
          Uri.parse(widget.info.releasePageUrl);
      await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (mounted) Navigator.of(context).pop();
      return;
    }

    setState(() {
      _stage = _UpdateStage.downloading;
      _receivedBytes = 0;
      _totalBytes = -1;
      _cancelled = false;
      _error = null;
    });

    final client = http.Client();
    _client = client;

    try {
      final tmp = await getTemporaryDirectory();
      final updatesDir = Directory(p.join(tmp.path, 'apk_updates'));
      if (!await updatesDir.exists()) {
        await updatesDir.create(recursive: true);
      } else {
        await for (final f in updatesDir.list()) {
          if (f is File) {
            try {
              await f.delete();
            } catch (_) {}
          }
        }
      }

      final safeVer =
          widget.info.latestVersion.replaceAll(RegExp(r'[^0-9A-Za-z._-]'), '_');
      final dest = File(p.join(updatesDir.path, 'H-CVFlow-v$safeVer.apk'));

      final file = await UpdateService.downloadApkToFile(
        url: widget.info.downloadUrl,
        destination: dest,
        client: client,
        isCancelled: () => _cancelled,
        onProgress: (r, t) {
          if (!mounted || _cancelled) return;
          setState(() {
            _receivedBytes = r;
            _totalBytes = t;
          });
        },
      );
      if (!mounted || _cancelled) return;
      _downloadedPath = file.path;
      await _triggerInstall();
    } on DownloadCancelledException {
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (!mounted || _cancelled) return;
      setState(() {
        _stage = _UpdateStage.error;
        _error = 'Download failed: $e';
      });
    } finally {
      client.close();
      if (identical(_client, client)) _client = null;
    }
  }

  Future<void> _triggerInstall() async {
    final path = _downloadedPath;
    if (path == null) return;
    setState(() => _stage = _UpdateStage.installing);
    try {
      final status = await UpdateService.installApk(path);
      if (!mounted) return;
      if (status == 'needs_permission') {
        setState(() => _stage = _UpdateStage.needsPermission);
        return;
      }
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _stage = _UpdateStage.error;
        _error = 'Installer failed: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = context.mono;
    final hasTotal = _totalBytes > 0;
    final progress =
        hasTotal ? (_receivedBytes / _totalBytes).clamp(0.0, 1.0) : null;
    final mbReceived = (_receivedBytes / (1024 * 1024)).toStringAsFixed(1);
    final mbTotal =
        hasTotal ? (_totalBytes / (1024 * 1024)).toStringAsFixed(1) : null;

    return PopScope(
      canPop: _stage != _UpdateStage.downloading &&
          _stage != _UpdateStage.installing,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Material(
            color: Colors.transparent,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: MonoSurface(
                borderRadius: AppRadius.lg,
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: m.primary,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            Icons.system_update_rounded,
                            size: 18,
                            color: m.onPrimary,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Update Available',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                'v${widget.info.currentVersion} → v${widget.info.latestVersion}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: m.textSecondary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (_stage == _UpdateStage.info ||
                            _stage == _UpdateStage.error)
                          MonoCircleButton(
                            icon: Icons.close_rounded,
                            size: 32,
                            onTap: () => Navigator.of(context).pop(),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    if (_stage == _UpdateStage.info) ...[
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 200),
                        child: SingleChildScrollView(
                          child: MonoSurface(
                            subtle: true,
                            borderRadius: AppRadius.md,
                            padding: const EdgeInsets.all(12),
                            child: Text(
                              widget.info.notes.isEmpty
                                  ? 'Performance improvements, bug fixes, and stability enhancements.'
                                  : widget.info.notes,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: m.textPrimary,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => Navigator.of(context).pop(),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: m.textPrimary,
                                side: BorderSide(color: m.borderStrong),
                                shape: const StadiumBorder(),
                              ),
                              child: const Text('Later'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: ElevatedButton(
                              onPressed: _onUpdateTap,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: m.primary,
                                foregroundColor: m.onPrimary,
                                elevation: 0,
                                shape: const StadiumBorder(),
                              ),
                              child: Text(
                                !kIsWeb && Platform.isAndroid
                                    ? 'Update Now'
                                    : 'Download',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ] else if (_stage == _UpdateStage.downloading ||
                        _stage == _UpdateStage.installing) ...[
                      LinearProgressIndicator(
                        value: _stage == _UpdateStage.installing
                            ? null
                            : progress,
                        minHeight: 7,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        color: m.primary,
                        backgroundColor: m.surfaceSubtle,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _stage == _UpdateStage.installing
                            ? 'Opening Android installer...'
                            : mbTotal != null
                                ? '$mbReceived / $mbTotal MB'
                                : '$mbReceived MB downloaded',
                        style: TextStyle(fontSize: 12, color: m.textSecondary),
                      ),
                      if (_stage == _UpdateStage.downloading) ...[
                        const SizedBox(height: 10),
                        OutlinedButton(
                          onPressed: () {
                            _cancelled = true;
                            _client?.close();
                          },
                          style: OutlinedButton.styleFrom(
                            foregroundColor: m.textPrimary,
                            side: BorderSide(color: m.borderStrong),
                            shape: const StadiumBorder(),
                          ),
                          child: const Text('Cancel'),
                        ),
                      ],
                    ] else if (_stage == _UpdateStage.needsPermission) ...[
                      Text(
                        'Allow H-CVFlow to install updates in Android Settings, then tap Install Now.',
                        style: TextStyle(fontSize: 12.5, color: m.textSecondary),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () =>
                                  UpdateService.openInstallPermissionSettings(),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: m.textPrimary,
                                side: BorderSide(color: m.borderStrong),
                                shape: const StadiumBorder(),
                              ),
                              child: const Text('Settings'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: ElevatedButton(
                              onPressed: _triggerInstall,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: m.primary,
                                foregroundColor: m.onPrimary,
                                elevation: 0,
                                shape: const StadiumBorder(),
                              ),
                              child: const Text('Install Now'),
                            ),
                          ),
                        ],
                      ),
                    ] else ...[
                      Text(
                        _error ?? 'Update failed.',
                        style: TextStyle(fontSize: 12.5, color: m.textPrimary),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () async {
                                final uri = Uri.parse(widget.info.releasePageUrl);
                                await launchUrl(
                                  uri,
                                  mode: LaunchMode.externalApplication,
                                );
                              },
                              style: OutlinedButton.styleFrom(
                                foregroundColor: m.textPrimary,
                                side: BorderSide(color: m.borderStrong),
                                shape: const StadiumBorder(),
                              ),
                              child: const Text('Open GitHub'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: ElevatedButton(
                              onPressed: _onUpdateTap,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: m.primary,
                                foregroundColor: m.onPrimary,
                                elevation: 0,
                                shape: const StadiumBorder(),
                              ),
                              child: const Text('Retry'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
