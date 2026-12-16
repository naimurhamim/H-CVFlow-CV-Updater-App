import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/cv_document.dart';
import '../models/google_account_profile.dart';
import 'google_drive_sync_client.dart';

/// Unified Google Sign-In & Drive `appDataFolder` sync service supporting both:
/// - **Android / iOS**: `google_sign_in` + silent scope token refresh.
/// - **Windows Desktop**: OAuth 2.0 PKCE Local Loopback + refresh token persistence.
/// Zero OAuth client secrets are committed to source control; supply via
/// `--dart-define` or configure once in Settings -> Cloud Sync Setup.
class CloudSyncService {
  CloudSyncService({
    GoogleDriveSyncClient? driveClient,
    http.Client? httpClient,
    bool forceDisabled = false,
  })  : _driveClient = driveClient ?? GoogleDriveSyncClient(),
        _httpClient = httpClient ?? http.Client(),
        _forceDisabled = forceDisabled;

  CloudSyncService.disabled()
      : _driveClient = GoogleDriveSyncClient(),
        _httpClient = http.Client(),
        _forceDisabled = true;

  /// Default Google Cloud Web OAuth 2.0 Client ID (public identifier) used as
  /// `serverClientId` by Android `google_sign_in` v7 Credential Manager.
  static const String defaultWebServerClientId =
      '692503551753-81d2m1sfl22gs95ud6f8ha86ucaiiol5.apps.googleusercontent.com';

  static const String _envWebClientId =
      String.fromEnvironment('CV_GOOGLE_WEB_CLIENT_ID');
  static const String _envDesktopClientId =
      String.fromEnvironment('CV_GOOGLE_DESKTOP_CLIENT_ID');
  static const String _envDesktopClientSecret =
      String.fromEnvironment('CV_GOOGLE_DESKTOP_CLIENT_SECRET');

  static const _prefWebClientId = 'cv_oauth_web_client_id';
  static const _prefDesktopClientId = 'cv_oauth_desktop_client_id';
  static const _prefDesktopClientSecret = 'cv_oauth_desktop_client_secret';
  static const _prefRefreshToken = 'cv_oauth_desktop_refresh_token';
  static const _prefCachedProfile = 'cv_oauth_cached_profile';

  final GoogleDriveSyncClient _driveClient;
  final http.Client _httpClient;
  final bool _forceDisabled;

  bool _mobileGoogleInitialized = false;
  GoogleSignInAccount? _mobileAccount;
  GoogleAccountProfile? _authorizedProfile;

  // Desktop ephemeral access token cache
  String? _desktopAccessToken;
  DateTime? _desktopTokenExpiry;
  String? _desktopRefreshToken;

  String? _savedWebClientId;
  String? _savedDesktopClientId;
  String? _savedDesktopClientSecret;

  bool get isMobilePlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  bool get isWindowsPlatform =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  bool get isAvailable =>
      !_forceDisabled && (isMobilePlatform || isWindowsPlatform);

  GoogleAccountProfile? get currentProfile {
    if (_mobileAccount != null) return _profileFromMobile(_mobileAccount!);
    return _authorizedProfile;
  }

  bool get isSignedInSessionActive =>
      _mobileAccount != null || _authorizedProfile != null;

  String get effectiveWebClientId {
    final saved = (_savedWebClientId ?? '').trim();
    if (saved.isNotEmpty) return saved;
    if (_envWebClientId.trim().isNotEmpty) return _envWebClientId.trim();
    return defaultWebServerClientId;
  }

  String get effectiveDesktopClientId =>
      (_savedDesktopClientId ?? '').trim().isNotEmpty
          ? _savedDesktopClientId!.trim()
          : _envDesktopClientId;

  String get effectiveDesktopClientSecret =>
      (_savedDesktopClientSecret ?? '').trim().isNotEmpty
          ? _savedDesktopClientSecret!.trim()
          : _envDesktopClientSecret;

  bool get hasConfiguredOAuth {
    if (isWindowsPlatform) return effectiveDesktopClientId.isNotEmpty;
    if (isMobilePlatform) return true; // Mobile can use google-services.json
    return false;
  }

  Future<void> loadConfig() async {
    final prefs = await SharedPreferences.getInstance();
    _savedWebClientId = prefs.getString(_prefWebClientId);
    _savedDesktopClientId = prefs.getString(_prefDesktopClientId);
    _savedDesktopClientSecret = prefs.getString(_prefDesktopClientSecret);
    _desktopRefreshToken = prefs.getString(_prefRefreshToken);
  }

  Future<void> saveOAuthConfig({
    String? webClientId,
    String? desktopClientId,
    String? desktopClientSecret,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    if (webClientId != null) {
      _savedWebClientId = webClientId.trim();
      await prefs.setString(_prefWebClientId, _savedWebClientId!);
      _mobileGoogleInitialized = false;
    }
    if (desktopClientId != null) {
      _savedDesktopClientId = desktopClientId.trim();
      await prefs.setString(_prefDesktopClientId, _savedDesktopClientId!);
    }
    if (desktopClientSecret != null) {
      _savedDesktopClientSecret = desktopClientSecret.trim();
      await prefs.setString(
          _prefDesktopClientSecret, _savedDesktopClientSecret!);
    }
  }

  Future<GoogleAccountProfile?> loadCachedProfile() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefCachedProfile);
    if (raw == null || raw.isEmpty) return null;
    try {
      return GoogleAccountProfile.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> _saveCachedProfile(GoogleAccountProfile? profile) async {
    final prefs = await SharedPreferences.getInstance();
    if (profile == null) {
      await prefs.remove(_prefCachedProfile);
    } else {
      await prefs.setString(_prefCachedProfile, jsonEncode(profile.toJson()));
    }
  }

  static GoogleAccountProfile _profileFromMobile(GoogleSignInAccount a) {
    return GoogleAccountProfile(
      id: a.id,
      email: a.email,
      displayName: a.displayName,
      photoUrl: a.photoUrl,
    );
  }

  Future<void> _ensureMobileInitialized() async {
    if (_mobileGoogleInitialized) return;
    await GoogleSignIn.instance.initialize(
      serverClientId:
          effectiveWebClientId.isEmpty ? null : effectiveWebClientId,
    );
    _mobileGoogleInitialized = true;
  }

  /// Interactive sign-in on Android or Windows (PKCE loopback).
  /// Returns `null` if user cancels.
  Future<GoogleAccountProfile?> signInWithGoogle() async {
    if (!isAvailable) {
      throw StateError('Google Drive sync is unavailable on this platform.');
    }
    await loadConfig();

    if (isWindowsPlatform) {
      return _signInWindowsPkce();
    }
    return _signInMobile();
  }

  Future<GoogleAccountProfile?> _signInMobile() async {
    await _ensureMobileInitialized();
    final GoogleSignInAccount account;
    try {
      account = await GoogleSignIn.instance.authenticate(
        scopeHint: const [GoogleDriveSyncClient.appDataScope],
      );
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled ||
          e.code == GoogleSignInExceptionCode.interrupted) {
        return null;
      }
      final detail = (e.description ?? '').trim();
      throw StateError(
        detail.isEmpty
            ? 'Google Sign-In failed (${e.code.name}).'
            : 'Google Sign-In failed (${e.code.name}): $detail',
      );
    }

    final headers = await account.authorizationClient.authorizationHeaders(
      const [GoogleDriveSyncClient.appDataScope],
      promptIfNecessary: true,
    );
    if (headers == null || headers.isEmpty) {
      throw StateError('Google Drive appDataFolder permission was not granted.');
    }
    final profile = _profileFromMobile(account);
    _mobileAccount = account;
    _authorizedProfile = profile;
    await _saveCachedProfile(profile);
    return profile;
  }

  /// Windows OAuth 2.0 PKCE Local Loopback sign-in.
  Future<GoogleAccountProfile?> _signInWindowsPkce() async {
    final clientId = effectiveDesktopClientId;
    if (clientId.isEmpty) {
      throw StateError(
        'Windows Google Sign-In is not configured in this build. Pass oauth_local.json via --dart-define-from-file when building Windows.',
      );
    }

    final verifier = _randomUrlSafe(48);
    final challenge = base64UrlEncode(
      sha256.convert(utf8.encode(verifier)).bytes,
    ).replaceAll('=', '');
    final state = _randomUrlSafe(24);

    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final redirectUri = 'http://127.0.0.1:${server.port}/oauth2callback';

    try {
      final authUri = Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
        'client_id': clientId,
        'redirect_uri': redirectUri,
        'response_type': 'code',
        'scope':
            'openid email profile ${GoogleDriveSyncClient.appDataScope}',
        'code_challenge': challenge,
        'code_challenge_method': 'S256',
        'state': state,
        'access_type': 'offline',
        'prompt': 'consent select_account',
      });

      final launched = await launchUrl(
        authUri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched) {
        throw StateError('Could not open browser for Google sign-in.');
      }

      String? authCode;
      String? authError;

      await for (final req in server.timeout(const Duration(minutes: 3))) {
        if (req.uri.path == '/oauth2callback') {
          final q = req.uri.queryParameters;
          if (q['state'] != state) {
            authError = 'OAuth state mismatch.';
          } else if (q['error'] != null) {
            authError = q['error'];
          } else {
            authCode = q['code'];
          }

          req.response.statusCode = 200;
          req.response.headers.contentType = ContentType.html;
          req.response.write(_oauthLoopbackHtml(authCode != null));
          await req.response.close();
          break;
        } else {
          req.response.statusCode = 404;
          await req.response.close();
        }
      }

      if (authError == 'access_denied') return null;
      if (authError != null) {
        throw StateError('Google sign-in failed: $authError');
      }
      if (authCode == null || authCode.isEmpty) return null;

      final tokenBody = <String, String>{
        'client_id': clientId,
        if (effectiveDesktopClientSecret.isNotEmpty)
          'client_secret': effectiveDesktopClientSecret,
        'code': authCode,
        'code_verifier': verifier,
        'grant_type': 'authorization_code',
        'redirect_uri': redirectUri,
      };
      final tokenResp = await _httpClient.post(
        Uri.https('oauth2.googleapis.com', '/token'),
        headers: {'Content-Type': 'application/x-www-form-urlencoded'},
        body: tokenBody,
      );
      if (tokenResp.statusCode != 200) {
        String detail = '';
        try {
          final errJson = jsonDecode(tokenResp.body) as Map<String, dynamic>;
          final errCode = errJson['error']?.toString() ?? '';
          final errDesc = errJson['error_description']?.toString() ?? '';
          detail = [errCode, errDesc].where((s) => s.isNotEmpty).join(' — ');
        } catch (_) {}
        throw StateError(
          detail.isEmpty
              ? 'OAuth token exchange failed (${tokenResp.statusCode}).'
              : 'OAuth token exchange failed (${tokenResp.statusCode}): $detail',
        );
      }
      final tokens = jsonDecode(tokenResp.body) as Map<String, dynamic>;
      final accessToken = (tokens['access_token'] ?? '').toString();
      final refreshToken = (tokens['refresh_token'] ?? '').toString();
      final expiresIn = (tokens['expires_in'] as num?)?.toInt() ?? 3500;
      if (accessToken.isEmpty) {
        throw StateError('Google did not return an access token.');
      }

      _desktopAccessToken = accessToken;
      _desktopTokenExpiry =
          DateTime.now().add(Duration(seconds: max(60, expiresIn - 60)));
      if (refreshToken.isNotEmpty) {
        _desktopRefreshToken = refreshToken;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_prefRefreshToken, refreshToken);
      }

      final userResp = await _httpClient.get(
        Uri.https('www.googleapis.com', '/oauth2/v2/userinfo'),
        headers: {'Authorization': 'Bearer $accessToken'},
      );
      if (userResp.statusCode != 200) {
        throw StateError('Could not fetch Google account profile.');
      }
      final info = jsonDecode(userResp.body) as Map<String, dynamic>;
      final profile = GoogleAccountProfile(
        id: (info['id'] ?? '').toString(),
        email: (info['email'] ?? '').toString(),
        displayName: info['name']?.toString(),
        photoUrl: info['picture']?.toString(),
      );
      _authorizedProfile = profile;
      await _saveCachedProfile(profile);
      return profile;
    } finally {
      await server.close(force: true);
    }
  }

  /// Restores a previously signed-in session silently without prompting.
  Future<GoogleAccountProfile?> restoreSilentSession() async {
    if (!isAvailable) return null;
    await loadConfig();
    final cached = await loadCachedProfile();
    if (cached == null || cached.email.trim().isEmpty) return null;

    if (isWindowsPlatform) {
      if ((_desktopRefreshToken ?? '').isEmpty ||
          effectiveDesktopClientId.isEmpty) {
        return null;
      }
      try {
        await _refreshDesktopToken();
        _authorizedProfile = cached;
        return cached;
      } catch (_) {
        return null;
      }
    }

    try {
      await _ensureMobileInitialized();
      final tokenData = await GoogleSignInPlatform.instance
          .clientAuthorizationTokensForScopes(
        ClientAuthorizationTokensForScopesParameters(
          request: AuthorizationRequestDetails(
            scopes: const [GoogleDriveSyncClient.appDataScope],
            userId: cached.id,
            email: cached.email,
            promptIfUnauthorized: false,
          ),
        ),
      );
      if (tokenData == null || tokenData.accessToken.trim().isEmpty) {
        return null;
      }
      _authorizedProfile = cached;
      return cached;
    } catch (_) {
      return null;
    }
  }

  Future<void> _refreshDesktopToken() async {
    final refresh = _desktopRefreshToken;
    final clientId = effectiveDesktopClientId;
    if (refresh == null || refresh.isEmpty || clientId.isEmpty) {
      throw const DriveAuthExpiredException(
        'Desktop session expired. Sign in again to sync.',
      );
    }
    final resp = await _httpClient.post(
      Uri.https('oauth2.googleapis.com', '/token'),
      headers: {'Content-Type': 'application/x-www-form-urlencoded'},
      body: {
        'client_id': clientId,
        if (effectiveDesktopClientSecret.isNotEmpty)
          'client_secret': effectiveDesktopClientSecret,
        'refresh_token': refresh,
        'grant_type': 'refresh_token',
      },
    );
    if (resp.statusCode != 200) {
      throw const DriveAuthExpiredException(
        'Google authorization expired. Tap Reconnect.',
      );
    }
    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    final token = (decoded['access_token'] ?? '').toString();
    final expiresIn = (decoded['expires_in'] as num?)?.toInt() ?? 3500;
    if (token.isEmpty) {
      throw const DriveAuthExpiredException();
    }
    _desktopAccessToken = token;
    _desktopTokenExpiry =
        DateTime.now().add(Duration(seconds: max(60, expiresIn - 60)));
  }

  Future<Map<String, String>> _requireHeaders({
    required bool promptIfNecessary,
  }) async {
    if (isWindowsPlatform) {
      final tokenValid = _desktopAccessToken != null &&
          _desktopTokenExpiry != null &&
          DateTime.now().isBefore(_desktopTokenExpiry!);
      if (!tokenValid) {
        await _refreshDesktopToken();
      }
      return {'Authorization': 'Bearer $_desktopAccessToken'};
    }

    if (_mobileAccount != null) {
      final headers = await _mobileAccount!.authorizationClient
          .authorizationHeaders(
        const [GoogleDriveSyncClient.appDataScope],
        promptIfNecessary: promptIfNecessary,
      );
      if (headers == null || headers.isEmpty) {
        throw const DriveAuthExpiredException(
          'Google Drive permission missing. Tap Reconnect.',
        );
      }
      return headers;
    }

    final cached = _authorizedProfile;
    if (cached != null && cached.email.trim().isNotEmpty) {
      final tokenData = await GoogleSignInPlatform.instance
          .clientAuthorizationTokensForScopes(
        ClientAuthorizationTokensForScopesParameters(
          request: AuthorizationRequestDetails(
            scopes: const [GoogleDriveSyncClient.appDataScope],
            userId: cached.id,
            email: cached.email,
            promptIfUnauthorized: promptIfNecessary,
          ),
        ),
      );
      if (tokenData != null && tokenData.accessToken.trim().isNotEmpty) {
        return {
          'Authorization': 'Bearer ${tokenData.accessToken}',
          'X-Goog-AuthUser': '0',
        };
      }
    }

    throw const DriveAuthExpiredException(
      'Google session inactive. Sign in to sync.',
    );
  }

  Future<T> _withAuth<T>(
    Future<T> Function(Map<String, String> headers) action, {
    required bool promptIfNecessary,
  }) async {
    var headers = await _requireHeaders(promptIfNecessary: promptIfNecessary);
    try {
      return await action(headers);
    } on DriveAuthExpiredException {
      if (!isSignedInSessionActive) rethrow;
      if (isWindowsPlatform) {
        _desktopAccessToken = null;
        _desktopTokenExpiry = null;
        await _refreshDesktopToken();
        headers = {'Authorization': 'Bearer $_desktopAccessToken'};
        return action(headers);
      }
      final bearer = headers['Authorization'] ?? '';
      if (bearer.startsWith('Bearer ')) {
        final expired = bearer.substring(7).trim();
        if (expired.isNotEmpty) {
          try {
            if (_mobileAccount != null) {
              await _mobileAccount!.authorizationClient
                  .clearAuthorizationToken(accessToken: expired);
            } else {
              await GoogleSignInPlatform.instance.clearAuthorizationToken(
                ClearAuthorizationTokenParams(accessToken: expired),
              );
            }
          } catch (_) {}
        }
      }
      headers = await _requireHeaders(promptIfNecessary: promptIfNecessary);
      return action(headers);
    }
  }

  Future<({CvWorkspace? workspace, String? fileId})> fetchDriveWorkspace({
    bool promptIfNecessary = false,
  }) {
    return _withAuth(
      (h) => _driveClient.downloadWorkspace(h),
      promptIfNecessary: promptIfNecessary,
    );
  }

  Future<String> saveDriveWorkspace(
    CvWorkspace workspace, {
    String? knownFileId,
    bool promptIfNecessary = false,
  }) {
    return _withAuth(
      (h) => _driveClient.uploadWorkspace(h, workspace, knownFileId: knownFileId),
      promptIfNecessary: promptIfNecessary,
    );
  }

  Future<void> signOut() async {
    _mobileAccount = null;
    _authorizedProfile = null;
    _desktopAccessToken = null;
    _desktopTokenExpiry = null;
    _desktopRefreshToken = null;

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefRefreshToken);
    await prefs.remove(_prefCachedProfile);

    if (isMobilePlatform) {
      try {
        await _ensureMobileInitialized();
        await GoogleSignIn.instance.signOut();
      } catch (_) {}
    }
  }

  static String _randomUrlSafe(int length) {
    const chars =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~';
    final rng = Random.secure();
    return List.generate(length, (_) => chars[rng.nextInt(chars.length)])
        .join();
  }

  static String _oauthLoopbackHtml(bool ok) => '''
<!doctype html>
<html>
<head><meta charset="utf-8"><title>H-CVFlow Sync</title></head>
<body style="font-family:system-ui,-apple-system,sans-serif;background:#0a0a0b;color:#f5f5f7;display:flex;align-items:center;justify-content:center;min-height:92vh;margin:0;">
  <div style="background:#141416;border:1px solid #2a2a2e;border-radius:18px;padding:28px 32px;max-width:380px;text-align:center;">
    <h2 style="margin:0 0 8px;font-size:18px;">${ok ? 'Connected to H-CVFlow' : 'Sign-In Cancelled'}</h2>
    <p style="margin:0;color:#9a9aa2;font-size:13px;">${ok ? 'You can close this browser tab and return to H-CVFlow.' : 'No account was linked. Return to H-CVFlow to retry.'}</p>
  </div>
</body>
</html>''';
}
