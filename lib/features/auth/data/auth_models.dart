import 'package:flutter/foundation.dart';

/// Attribute keys the server returns for the signed-in subject.
///
/// E-HAUL-SYSTEM uses attribute-based access control (ABAC): everyone signs
/// in through the same form, and what they can see or do is decided by
/// server-side policies that evaluate these subject attributes together with
/// resource, action and environment attributes. The client never picks a
/// "portal" or role — it only renders what the session's policies allow.
abstract final class SubjectAttr {
  /// `staff`, `driver` or `client`.
  static const userType = 'user_type';

  /// e.g. `administration`, `operations`, `finance`, `fleet`.
  static const department = 'department';

  /// Job title / designation, e.g. `Operations Admin`.
  static const designation = 'designation';

  /// Client company or plant the subject belongs to (clients only).
  static const organization = 'organization';

  /// `active` or `deactivated`.
  static const status = 'status';
}

/// An authenticated session returned by `AuthRepository.signIn`.
@immutable
class AuthSession {
  const AuthSession({
    required this.subjectId,
    required this.displayName,
    required this.attributes,
    required this.token,
    required this.expiresAt,
    required this.persistent,
  });

  final String subjectId;
  final String displayName;

  /// Subject attributes used by the ABAC policies (see [SubjectAttr]).
  final Map<String, String> attributes;

  /// Opaque session token from the server (send as a bearer token).
  final String token;

  /// When the session times out unless refreshed by activity.
  final DateTime expiresAt;

  /// Whether the user asked to stay signed in on this device.
  final bool persistent;

  String? operator [](String key) => attributes[key];

  /// Short human label, e.g. "Operations Admin" or "Demo Plant Co.".
  String get headline =>
      attributes[SubjectAttr.designation] ??
      attributes[SubjectAttr.organization] ??
      displayName;
}

enum AuthErrorCode { invalidCredentials, accountDisabled, lockedOut, network }

class AuthException implements Exception {
  const AuthException(this.code, this.message);

  final AuthErrorCode code;
  final String message;

  @override
  String toString() => 'AuthException($code): $message';
}

/// Client-side format checks. The server remains the source of truth.
abstract final class AuthValidators {
  static final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static final _employeeId = RegExp(r'^[A-Za-z]{2,4}-\d{3,6}$');

  static bool isEmail(String v) => _email.hasMatch(v.trim());
  static bool isEmployeeId(String v) => _employeeId.hasMatch(v.trim());

  static String? identifier(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Email or Employee ID is required';
    if (isEmail(v) || isEmployeeId(v)) return null;
    return 'Enter an email address or an Employee ID like EWS-0001';
  }

  static String? password(String? value) {
    final v = value ?? '';
    if (v.isEmpty) return 'Password is required';
    if (v.length < 8) return 'Passwords are at least 8 characters';
    return null;
  }
}
