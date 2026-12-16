import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/security_settings.dart';

/// Salted SHA-256 PIN lock, optional biometric unlock, lockout protection,
/// recovery question verification, and Google Drive sync support.
class AuthService extends ChangeNotifier {
  AuthService({LocalAuthentication? localAuth})
      : _localAuth = localAuth ?? LocalAuthentication();

  final LocalAuthentication _localAuth;

  static const _authEnabledKey = 'hcvflow_sec_auth_enabled_v1';
  static const _biometricEnabledKey = 'hcvflow_sec_biometric_enabled_v1';
  static const _pinHashKey = 'hcvflow_sec_pin_hash_v1';
  static const _pinSaltKey = 'hcvflow_sec_pin_salt_v1';
  static const _recoveryQuestionKey = 'hcvflow_sec_recovery_q_v1';
  static const _recoveryAnswerHashKey = 'hcvflow_sec_recovery_hash_v1';
  static const _recoveryAnswerSaltKey = 'hcvflow_sec_recovery_salt_v1';
  static const _securityUpdatedAtKey = 'hcvflow_sec_updated_at_v1';
  static const _failedAttemptsKey = 'hcvflow_sec_failed_attempts_v1';
  static const _lockoutUntilKey = 'hcvflow_sec_lockout_until_v1';

  static const int maxFailedAttempts = 5;
  static const Duration lockoutDuration = Duration(seconds: 30);
  static const int _hashIterations = 10000;

  static const List<String> presetRecoveryQuestions = [
    'What is your favorite childhood nickname?',
    'In which city were you born?',
    'What was the name of your first school?',
    'What is your favorite food?',
    "What was your childhood best friend's name?",
  ];

  bool _isAuthenticated = true;
  bool _authEnabled = false;
  bool _biometricEnabled = false;
  bool _hasBiometrics = false;
  bool _biometricInProgress = false;
  bool _suppressNextAutoLock = false;

  String? _pinHash;
  String? _pinSalt;
  String? _recoveryQuestion;
  String? _recoveryAnswerHash;
  String? _recoveryAnswerSalt;
  DateTime? _securityUpdatedAt;
  DateTime? _lockoutUntil;
  int _failedAttempts = 0;
  VoidCallback? _onSecurityChanged;

  bool get isAuthenticated => _isAuthenticated;
  bool get authEnabled => _authEnabled;
  bool get biometricEnabled => _biometricEnabled;
  bool get hasBiometrics => _hasBiometrics;
  bool get isBiometricInProgress => _biometricInProgress;
  bool get hasConfiguredPin =>
      _authEnabled && (_pinHash ?? '').isNotEmpty && (_pinSalt ?? '').isNotEmpty;
  bool get hasRecoveryQuestion =>
      (_recoveryQuestion ?? '').trim().isNotEmpty &&
      (_recoveryAnswerHash ?? '').isNotEmpty &&
      (_recoveryAnswerSalt ?? '').isNotEmpty;
  String? get recoveryQuestion => _recoveryQuestion;
  int get failedAttempts => _failedAttempts;
  DateTime? get lockoutUntil => _lockoutUntil;
  DateTime? get securityUpdatedAt => _securityUpdatedAt;

  bool get isLockedOut =>
      _lockoutUntil != null && _lockoutUntil!.isAfter(DateTime.now());

  Duration get remainingLockout {
    final until = _lockoutUntil;
    if (until == null) return Duration.zero;
    final diff = until.difference(DateTime.now());
    return diff.isNegative ? Duration.zero : diff;
  }

  void setOnSecurityChanged(VoidCallback? callback) {
    _onSecurityChanged = callback;
  }

  /// Prevents auto-locking right after returning from external pickers/OAuth/print.
  void suppressNextAutoLock() {
    _suppressNextAutoLock = true;
  }

  bool consumeAutoLockSuppression() {
    final val = _suppressNextAutoLock;
    _suppressNextAutoLock = false;
    return val;
  }

  @visibleForTesting
  static String generateSalt() {
    final rng = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    return base64UrlEncode(bytes);
  }

  @visibleForTesting
  static String hashSecret(
    String secret,
    String salt, {
    int iterations = _hashIterations,
  }) {
    var digest = sha256.convert(utf8.encode('$salt:$secret')).bytes;
    for (var i = 1; i < iterations; i++) {
      digest = sha256.convert(digest).bytes;
    }
    return base64UrlEncode(digest);
  }

  @visibleForTesting
  static String normalizeRecoveryAnswer(String raw) =>
      raw.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  static bool _constantTimeEquals(String a, String b) {
    final aUnits = a.codeUnits;
    final bUnits = b.codeUnits;
    if (aUnits.length != bUnits.length) return false;
    var diff = 0;
    for (var i = 0; i < aUnits.length; i++) {
      diff |= aUnits[i] ^ bUnits[i];
    }
    return diff == 0;
  }

  static String? _nonEmptyOrNull(String? value) {
    if (value == null || value.isEmpty) return null;
    return value;
  }

  static DateTime? _parseDate(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw);
  }

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _authEnabled = prefs.getBool(_authEnabledKey) ?? false;
    _biometricEnabled = prefs.getBool(_biometricEnabledKey) ?? false;
    _pinHash = _nonEmptyOrNull(prefs.getString(_pinHashKey));
    _pinSalt = _nonEmptyOrNull(prefs.getString(_pinSaltKey));
    _recoveryQuestion = _nonEmptyOrNull(prefs.getString(_recoveryQuestionKey));
    _recoveryAnswerHash =
        _nonEmptyOrNull(prefs.getString(_recoveryAnswerHashKey));
    _recoveryAnswerSalt =
        _nonEmptyOrNull(prefs.getString(_recoveryAnswerSaltKey));
    _securityUpdatedAt = _parseDate(prefs.getString(_securityUpdatedAtKey));
    _failedAttempts = prefs.getInt(_failedAttemptsKey) ?? 0;
    _lockoutUntil = _parseDate(prefs.getString(_lockoutUntilKey));

    if (_lockoutUntil != null && !_lockoutUntil!.isAfter(DateTime.now())) {
      _lockoutUntil = null;
      await prefs.remove(_lockoutUntilKey);
    }

    if (_authEnabled && (_pinHash == null || _pinSalt == null)) {
      _authEnabled = false;
      _biometricEnabled = false;
      await prefs.setBool(_authEnabledKey, false);
      await prefs.setBool(_biometricEnabledKey, false);
    }

    _hasBiometrics = await _checkBiometrics();
    _isAuthenticated = !_authEnabled;
    notifyListeners();
  }

  Future<bool> _checkBiometrics() async {
    if (kIsWeb || Platform.environment.containsKey('FLUTTER_TEST')) {
      return false;
    }
    try {
      final canAuth = await _localAuth.canCheckBiometrics;
      final isDeviceSupported = await _localAuth.isDeviceSupported();
      return canAuth && isDeviceSupported;
    } catch (_) {
      return false;
    }
  }

  Future<bool> authenticateWithBiometrics() async {
    if (_biometricInProgress || !_hasBiometrics) return false;
    _biometricInProgress = true;
    suppressNextAutoLock();
    try {
      final result = await _localAuth.authenticate(
        localizedReason: 'Unlock H-CVFlow',
        options: const AuthenticationOptions(
          biometricOnly: true,
          stickyAuth: true,
        ),
      );
      if (result) {
        _failedAttempts = 0;
        _lockoutUntil = null;
        _isAuthenticated = true;
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove(_failedAttemptsKey);
        await prefs.remove(_lockoutUntilKey);
        notifyListeners();
      }
      return result;
    } catch (_) {
      return false;
    } finally {
      _biometricInProgress = false;
    }
  }

  Future<bool> verifyPin(String pin) => _checkPin(pin, unlockOnSuccess: true);

  Future<bool> verifyPinForAction(String pin) =>
      _checkPin(pin, unlockOnSuccess: false);

  Future<bool> _checkPin(String pin, {required bool unlockOnSuccess}) async {
    final prefs = await SharedPreferences.getInstance();
    if (_lockoutUntil != null && !_lockoutUntil!.isAfter(DateTime.now())) {
      _lockoutUntil = null;
      await prefs.remove(_lockoutUntilKey);
    }
    if (isLockedOut) {
      notifyListeners();
      return false;
    }

    final isCorrect = _pinHash != null &&
        _pinSalt != null &&
        _constantTimeEquals(hashSecret(pin, _pinSalt!), _pinHash!);

    if (isCorrect) {
      _failedAttempts = 0;
      _lockoutUntil = null;
      await prefs.remove(_failedAttemptsKey);
      await prefs.remove(_lockoutUntilKey);
      if (unlockOnSuccess) {
        _isAuthenticated = true;
      }
      notifyListeners();
      return true;
    }

    _failedAttempts++;
    if (_failedAttempts >= maxFailedAttempts) {
      _lockoutUntil = DateTime.now().add(lockoutDuration);
      _failedAttempts = 0;
      await prefs.setInt(_failedAttemptsKey, 0);
      await prefs.setString(
        _lockoutUntilKey,
        _lockoutUntil!.toIso8601String(),
      );
    } else {
      await prefs.setInt(_failedAttemptsKey, _failedAttempts);
    }
    notifyListeners();
    return false;
  }

  Future<void> setPin(
    String pin, {
    String? recoveryQuestion,
    String? recoveryAnswer,
    bool markAuthenticated = true,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final salt = generateSalt();
    final hash = hashSecret(pin, salt);

    _pinSalt = salt;
    _pinHash = hash;
    _authEnabled = true;
    _isAuthenticated = markAuthenticated;
    _failedAttempts = 0;
    _lockoutUntil = null;
    _securityUpdatedAt = DateTime.now().toUtc();

    await prefs.setString(_pinHashKey, hash);
    await prefs.setString(_pinSaltKey, salt);
    await prefs.setBool(_authEnabledKey, true);
    await prefs.setString(
      _securityUpdatedAtKey,
      _securityUpdatedAt!.toIso8601String(),
    );
    await prefs.remove(_failedAttemptsKey);
    await prefs.remove(_lockoutUntilKey);

    final trimmedQ = recoveryQuestion?.trim();
    final trimmedA = recoveryAnswer?.trim();
    if (trimmedQ != null &&
        trimmedQ.isNotEmpty &&
        trimmedA != null &&
        trimmedA.isNotEmpty) {
      final ansSalt = generateSalt();
      final ansHash = hashSecret(normalizeRecoveryAnswer(trimmedA), ansSalt);
      _recoveryQuestion = trimmedQ;
      _recoveryAnswerSalt = ansSalt;
      _recoveryAnswerHash = ansHash;
      await prefs.setString(_recoveryQuestionKey, trimmedQ);
      await prefs.setString(_recoveryAnswerHashKey, ansHash);
      await prefs.setString(_recoveryAnswerSaltKey, ansSalt);
    }

    notifyListeners();
    _onSecurityChanged?.call();
  }

  Future<void> setRecoveryQuestion({
    required String question,
    required String answer,
  }) async {
    final trimmedQ = question.trim();
    final normalizedA = normalizeRecoveryAnswer(answer);
    if (trimmedQ.isEmpty || normalizedA.isEmpty) return;

    final prefs = await SharedPreferences.getInstance();
    final ansSalt = generateSalt();
    final ansHash = hashSecret(normalizedA, ansSalt);

    _recoveryQuestion = trimmedQ;
    _recoveryAnswerSalt = ansSalt;
    _recoveryAnswerHash = ansHash;
    _securityUpdatedAt = DateTime.now().toUtc();

    await prefs.setString(_recoveryQuestionKey, trimmedQ);
    await prefs.setString(_recoveryAnswerHashKey, ansHash);
    await prefs.setString(_recoveryAnswerSaltKey, ansSalt);
    await prefs.setString(
      _securityUpdatedAtKey,
      _securityUpdatedAt!.toIso8601String(),
    );

    notifyListeners();
    _onSecurityChanged?.call();
  }

  bool verifyRecoveryAnswer(String answer) {
    if (!hasRecoveryQuestion) return false;
    final normalized = normalizeRecoveryAnswer(answer);
    if (normalized.isEmpty) return false;

    final computed = hashSecret(normalized, _recoveryAnswerSalt!);
    final ok = _constantTimeEquals(computed, _recoveryAnswerHash!);
    if (ok) {
      _failedAttempts = 0;
      _lockoutUntil = null;
      unawaited(
        SharedPreferences.getInstance().then((prefs) async {
          await prefs.remove(_failedAttemptsKey);
          await prefs.remove(_lockoutUntilKey);
        }),
      );
      notifyListeners();
    }
    return ok;
  }

  Future<void> setBiometricEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    _biometricEnabled = enabled;
    _securityUpdatedAt = DateTime.now().toUtc();
    await prefs.setBool(_biometricEnabledKey, enabled);
    await prefs.setString(
      _securityUpdatedAtKey,
      _securityUpdatedAt!.toIso8601String(),
    );
    notifyListeners();
    _onSecurityChanged?.call();
  }

  Future<void> disablePin() async {
    final prefs = await SharedPreferences.getInstance();
    _authEnabled = false;
    _biometricEnabled = false;
    _isAuthenticated = true;
    _pinHash = null;
    _pinSalt = null;
    _recoveryQuestion = null;
    _recoveryAnswerHash = null;
    _recoveryAnswerSalt = null;
    _failedAttempts = 0;
    _lockoutUntil = null;
    _securityUpdatedAt = DateTime.now().toUtc();

    await prefs.setBool(_authEnabledKey, false);
    await prefs.setBool(_biometricEnabledKey, false);
    await prefs.setString(
      _securityUpdatedAtKey,
      _securityUpdatedAt!.toIso8601String(),
    );
    await prefs.remove(_pinHashKey);
    await prefs.remove(_pinSaltKey);
    await prefs.remove(_recoveryQuestionKey);
    await prefs.remove(_recoveryAnswerHashKey);
    await prefs.remove(_recoveryAnswerSaltKey);
    await prefs.remove(_failedAttemptsKey);
    await prefs.remove(_lockoutUntilKey);
    notifyListeners();
    _onSecurityChanged?.call();
  }

  /// Clears all local PIN & recovery data on sign-out without writing a cloud tombstone.
  Future<void> clearAllOnSignOut() async {
    final prefs = await SharedPreferences.getInstance();
    _authEnabled = false;
    _biometricEnabled = false;
    _isAuthenticated = true;
    _pinHash = null;
    _pinSalt = null;
    _recoveryQuestion = null;
    _recoveryAnswerHash = null;
    _recoveryAnswerSalt = null;
    _securityUpdatedAt = null;
    _failedAttempts = 0;
    _lockoutUntil = null;
    _suppressNextAutoLock = false;

    for (final k in const [
      _authEnabledKey,
      _biometricEnabledKey,
      _pinHashKey,
      _pinSaltKey,
      _recoveryQuestionKey,
      _recoveryAnswerHashKey,
      _recoveryAnswerSaltKey,
      _securityUpdatedAtKey,
      _failedAttemptsKey,
      _lockoutUntilKey,
    ]) {
      await prefs.remove(k);
    }
    notifyListeners();
  }

  SecuritySettings? exportSecuritySettings() {
    if (_securityUpdatedAt == null &&
        !_authEnabled &&
        (_pinHash == null || _pinHash!.isEmpty) &&
        !hasRecoveryQuestion) {
      return null;
    }
    return SecuritySettings(
      pinEnabled: _authEnabled && (_pinHash ?? '').isNotEmpty,
      pinHash: _pinHash,
      pinSalt: _pinSalt,
      biometricEnabled: _biometricEnabled,
      recoveryQuestion: _recoveryQuestion,
      recoveryAnswerHash: _recoveryAnswerHash,
      recoveryAnswerSalt: _recoveryAnswerSalt,
      updatedAt: _securityUpdatedAt,
    );
  }

  /// Applies security settings restored from Google Drive.
  /// Returns `true` when app lock becomes active on this device.
  Future<bool> applySyncedSecuritySettings(
    SecuritySettings? cloud, {
    bool lockIfEnabled = false,
  }) async {
    if (cloud == null) return false;
    final local = exportSecuritySettings();
    final resolved = lockIfEnabled
        ? cloud
        : SecuritySettings.resolve(cloud: cloud, local: local);
    if (resolved == null) return false;
    if (!lockIfEnabled && identical(resolved, local)) {
      return false;
    }

    final wasEnabled = _authEnabled;
    final oldHash = _pinHash;

    _pinHash = resolved.hasConfiguredPin ? resolved.pinHash : null;
    _pinSalt = resolved.hasConfiguredPin ? resolved.pinSalt : null;
    _recoveryQuestion =
        resolved.hasRecoveryQuestion ? resolved.recoveryQuestion : null;
    _recoveryAnswerHash =
        resolved.hasRecoveryQuestion ? resolved.recoveryAnswerHash : null;
    _recoveryAnswerSalt =
        resolved.hasRecoveryQuestion ? resolved.recoveryAnswerSalt : null;
    _securityUpdatedAt = resolved.updatedAt;
    _failedAttempts = 0;
    _lockoutUntil = null;

    if (resolved.hasConfiguredPin) {
      _authEnabled = true;
      _biometricEnabled = resolved.biometricEnabled && _hasBiometrics;
      if (lockIfEnabled || !wasEnabled || oldHash != resolved.pinHash) {
        _isAuthenticated = false;
      }
    } else {
      _authEnabled = false;
      _biometricEnabled = false;
      _isAuthenticated = true;
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_authEnabledKey, _authEnabled);
    await prefs.setBool(_biometricEnabledKey, _biometricEnabled);
    await prefs.remove(_failedAttemptsKey);
    await prefs.remove(_lockoutUntilKey);

    if (_pinHash != null && _pinSalt != null) {
      await prefs.setString(_pinHashKey, _pinHash!);
      await prefs.setString(_pinSaltKey, _pinSalt!);
    } else {
      await prefs.remove(_pinHashKey);
      await prefs.remove(_pinSaltKey);
    }

    if (hasRecoveryQuestion) {
      await prefs.setString(_recoveryQuestionKey, _recoveryQuestion!);
      await prefs.setString(_recoveryAnswerHashKey, _recoveryAnswerHash!);
      await prefs.setString(_recoveryAnswerSaltKey, _recoveryAnswerSalt!);
    } else {
      await prefs.remove(_recoveryQuestionKey);
      await prefs.remove(_recoveryAnswerHashKey);
      await prefs.remove(_recoveryAnswerSaltKey);
    }

    if (_securityUpdatedAt != null) {
      await prefs.setString(
        _securityUpdatedAtKey,
        _securityUpdatedAt!.toIso8601String(),
      );
    } else {
      await prefs.remove(_securityUpdatedAtKey);
    }

    notifyListeners();
    return _authEnabled && !_isAuthenticated;
  }

  void lock() {
    if (_authEnabled) {
      _isAuthenticated = false;
      notifyListeners();
    }
  }

  void unlock() {
    _isAuthenticated = true;
    notifyListeners();
  }
}
