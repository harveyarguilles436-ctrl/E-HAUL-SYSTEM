import 'dart:math' as math;

import 'auth_models.dart';
import 'demo_accounts.dart';

/// Authentication boundary for E-HAUL-SYSTEM (spec A1 / D1 / E1).
///
/// One sign-in for everyone. Authorization is attribute-based (ABAC): the
/// session carries subject attributes and the backend's policies decide
/// access — the client does not choose a role or portal.
///
/// The real implementation should call the backend over HTTPS; passwords
/// are hashed server-side (bcrypt) and never stored on the device.
abstract class AuthRepository {
  /// The repository the app uses.
  ///
  /// Set at startup by `AuthBootstrap.init()`: `SupabaseAuthRepository`
  /// when env.json configures Supabase, otherwise the demo repository
  /// (debug builds only).
  static AuthRepository instance = DemoAuthRepository();

  Future<AuthSession> signIn({
    required String identifier,
    required String password,
    required bool remember,
  });

  /// Starts password recovery. Always completes normally for unknown
  /// identifiers so the response does not reveal which accounts exist.
  Future<void> requestPasswordReset({required String identifier});

  /// Ends the session on this device (spec A1 / D1 "Logout").
  Future<void> signOut();
}

/// Used in release builds when Supabase isn't configured, so the demo
/// accounts can never be used in production.
class UnconfiguredAuthRepository implements AuthRepository {
  const UnconfiguredAuthRepository();

  static const _error = AuthException(
    AuthErrorCode.network,
    'Sign-in is not available right now. Please try again later.',
  );

  @override
  Future<AuthSession> signIn({
    required String identifier,
    required String password,
    required bool remember,
  }) => Future.error(_error);

  @override
  Future<void> requestPasswordReset({required String identifier}) =>
      Future.error(_error);

  @override
  Future<void> signOut() async {}
}

/// In-memory implementation backed by [kDemoAccounts], with the same
/// behaviour the real service must have: generic error messages,
/// deactivated accounts and temporary lockout.
class DemoAuthRepository implements AuthRepository {
  DemoAuthRepository({
    this.latency = const Duration(milliseconds: 900),
    DateTime Function()? clock,
  }) : _now = clock ?? DateTime.now;

  static const maxAttempts = 5;
  static const lockout = Duration(minutes: 1);
  static const idleTimeout = Duration(minutes: 30);
  static const persistentTimeout = Duration(days: 14);

  final Duration latency;
  final DateTime Function() _now;
  final Map<String, int> _failures = {};
  final Map<String, DateTime> _lockedUntil = {};
  final _rng = math.Random.secure();

  @override
  Future<AuthSession> signIn({
    required String identifier,
    required String password,
    required bool remember,
  }) async {
    await Future<void>.delayed(latency);
    final key = identifier.trim().toLowerCase();

    final until = _lockedUntil[key];
    if (until != null && _now().isBefore(until)) {
      final secs = until.difference(_now()).inSeconds + 1;
      throw AuthException(
        AuthErrorCode.lockedOut,
        'Too many attempts. Try again in $secs seconds.',
      );
    }

    DemoAccount? match;
    for (final a in kDemoAccounts) {
      if (a.identifiers.any((i) => i.toLowerCase() == key)) match = a;
    }

    if (match == null || match.password != password) {
      final n = (_failures[key] ?? 0) + 1;
      _failures[key] = n;
      if (n >= maxAttempts) {
        _failures.remove(key);
        _lockedUntil[key] = _now().add(lockout);
        throw const AuthException(
          AuthErrorCode.lockedOut,
          'Too many attempts. This sign-in is locked for 1 minute.',
        );
      }
      throw AuthException(
        AuthErrorCode.invalidCredentials,
        'Those details don\'t match our records. '
        '${maxAttempts - n} attempt${maxAttempts - n == 1 ? '' : 's'} left.',
      );
    }

    _failures.remove(key);
    if (!match.active) {
      throw const AuthException(
        AuthErrorCode.accountDisabled,
        'This account has been deactivated. Contact your system administrator.',
      );
    }
    return AuthSession(
      subjectId: match.subjectId,
      displayName: match.displayName,
      attributes: match.attributes,
      token: List.generate(
        32,
        (_) => _rng.nextInt(16).toRadixString(16),
      ).join(),
      expiresAt: _now().add(remember ? persistentTimeout : idleTimeout),
      persistent: remember,
    );
  }

  @override
  Future<void> requestPasswordReset({required String identifier}) =>
      Future<void>.delayed(latency);

  @override
  Future<void> signOut() async {}
}
