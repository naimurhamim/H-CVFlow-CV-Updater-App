import 'package:flutter/foundation.dart';

/// Syncable security configuration stored as salted SHA-256 hashes (never plain text).
@immutable
class SecuritySettings {
  const SecuritySettings({
    this.pinEnabled = false,
    this.pinHash,
    this.pinSalt,
    this.biometricEnabled = false,
    this.recoveryQuestion,
    this.recoveryAnswerHash,
    this.recoveryAnswerSalt,
    this.updatedAt,
  });

  final bool pinEnabled;
  final String? pinHash;
  final String? pinSalt;
  final bool biometricEnabled;
  final String? recoveryQuestion;
  final String? recoveryAnswerHash;
  final String? recoveryAnswerSalt;
  final DateTime? updatedAt;

  bool get hasConfiguredPin =>
      pinEnabled &&
      (pinHash ?? '').isNotEmpty &&
      (pinSalt ?? '').isNotEmpty;

  bool get hasRecoveryQuestion =>
      (recoveryQuestion ?? '').trim().isNotEmpty &&
      (recoveryAnswerHash ?? '').isNotEmpty &&
      (recoveryAnswerSalt ?? '').isNotEmpty;

  Map<String, dynamic> toMap() {
    return {
      'pin_enabled': pinEnabled,
      'pin_hash': pinHash,
      'pin_salt': pinSalt,
      'biometric_enabled': biometricEnabled,
      'recovery_question': recoveryQuestion,
      'recovery_answer_hash': recoveryAnswerHash,
      'recovery_answer_salt': recoveryAnswerSalt,
      'updated_at': updatedAt?.toUtc().toIso8601String(),
    };
  }

  factory SecuritySettings.fromMap(Map<String, dynamic> map) {
    return SecuritySettings(
      pinEnabled: _asBool(map['pin_enabled']),
      pinHash: _asNonEmptyString(map['pin_hash']),
      pinSalt: _asNonEmptyString(map['pin_salt']),
      biometricEnabled: _asBool(map['biometric_enabled']),
      recoveryQuestion: _asNonEmptyString(map['recovery_question']),
      recoveryAnswerHash: _asNonEmptyString(map['recovery_answer_hash']),
      recoveryAnswerSalt: _asNonEmptyString(map['recovery_answer_salt']),
      updatedAt: _asDate(map['updated_at']),
    );
  }

  static bool _asBool(dynamic value) {
    if (value is bool) return value;
    if (value is num) return value == 1;
    if (value is String) {
      final lower = value.trim().toLowerCase();
      return lower == 'true' || lower == '1';
    }
    return false;
  }

  static String? _asNonEmptyString(dynamic value) {
    if (value == null) return null;
    final text = value.toString();
    return text.isEmpty ? null : text;
  }

  static DateTime? _asDate(dynamic value) {
    if (value == null) return null;
    return DateTime.tryParse(value.toString());
  }

  /// Resolves conflicts between [cloud] and [local] security settings using [updatedAt].
  static SecuritySettings? resolve({
    SecuritySettings? cloud,
    SecuritySettings? local,
  }) {
    if (cloud == null) return local;
    if (local == null) return cloud;

    final cloudTime = cloud.updatedAt;
    final localTime = local.updatedAt;

    if (cloudTime != null && localTime != null) {
      if (cloudTime.isAfter(localTime)) return cloud;
      if (localTime.isAfter(cloudTime)) return local;
      return cloud.hasConfiguredPin ? cloud : local;
    }

    if (cloudTime != null) {
      if (!cloud.pinEnabled && local.hasConfiguredPin && localTime == null) {
        return cloud;
      }
      return cloud.hasConfiguredPin || !cloud.pinEnabled ? cloud : local;
    }

    if (localTime != null) {
      if (!local.pinEnabled && cloud.hasConfiguredPin && cloudTime == null) {
        return local;
      }
      return local.hasConfiguredPin || !local.pinEnabled ? local : cloud;
    }

    return cloud.hasConfiguredPin ? cloud : local;
  }

  static const _unset = Object();

  SecuritySettings copyWith({
    bool? pinEnabled,
    Object? pinHash = _unset,
    Object? pinSalt = _unset,
    bool? biometricEnabled,
    Object? recoveryQuestion = _unset,
    Object? recoveryAnswerHash = _unset,
    Object? recoveryAnswerSalt = _unset,
    Object? updatedAt = _unset,
  }) {
    return SecuritySettings(
      pinEnabled: pinEnabled ?? this.pinEnabled,
      pinHash: pinHash == _unset ? this.pinHash : pinHash as String?,
      pinSalt: pinSalt == _unset ? this.pinSalt : pinSalt as String?,
      biometricEnabled: biometricEnabled ?? this.biometricEnabled,
      recoveryQuestion: recoveryQuestion == _unset
          ? this.recoveryQuestion
          : recoveryQuestion as String?,
      recoveryAnswerHash: recoveryAnswerHash == _unset
          ? this.recoveryAnswerHash
          : recoveryAnswerHash as String?,
      recoveryAnswerSalt: recoveryAnswerSalt == _unset
          ? this.recoveryAnswerSalt
          : recoveryAnswerSalt as String?,
      updatedAt: updatedAt == _unset ? this.updatedAt : updatedAt as DateTime?,
    );
  }
}
