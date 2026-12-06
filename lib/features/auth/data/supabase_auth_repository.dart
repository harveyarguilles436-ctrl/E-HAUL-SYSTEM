import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../../../core/config/app_config.dart';
import 'auth_models.dart';
import 'auth_repository.dart';

/// Supabase-backed sign-in (spec A1 / D1 / E1).
///
/// * Email → `signInWithPassword(email)`.
/// * Employee ID (e.g. `DRV-0142`) → the account's login address is
///   derived from the ID: `drv-0142@<EMPLOYEE_LOGIN_DOMAIN>`. No lookup
///   endpoint is needed, so the server never reveals which IDs exist.
/// * ABAC subject attributes come from the user's `app_metadata`
///   (`user_type`, `department`, `designation`, `organization`, `status`),
///   which only the service role can change. Row Level Security policies in
///   `supabase/migrations` read the same values from the JWT.
/// * Passwords are hashed by Supabase Auth (bcrypt); nothing is stored here
///   except the session Supabase itself persists.
class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._client);

  final sb.SupabaseClient _client;

  static const rememberKey = 'ehaul.remember_device';

  /// Login address for an identifier the user typed.
  static String loginEmailFor(String identifier) {
    final v = identifier.trim();
    return AuthValidators.isEmployeeId(v)
        ? '${v.toLowerCase()}@${AppConfig.employeeLoginDomain}'
        : v;
  }

  @override
  Future<AuthSession> signIn({
    required String identifier,
    required String password,
    required bool remember,
  }) async {
    try {
      final res = await _client.auth.signInWithPassword(
        email: loginEmailFor(identifier),
        password: password,
      );
      final session = res.session;
      final user = res.user ?? session?.user;
      if (session == null || user == null) {
        throw const AuthException(
          AuthErrorCode.invalidCredentials,
          _badCredentials,
        );
      }

      final attrs = attributesOf(user);
      if (attrs[SubjectAttr.status] == 'deactivated') {
        await _client.auth.signOut();
        throw const AuthException(AuthErrorCode.accountDisabled, _disabled);
      }

      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(rememberKey, remember);

      return AuthSession(
        subjectId: user.id,
        displayName: await _displayName(user),
        attributes: attrs,
        token: session.accessToken,
        expiresAt: session.expiresAt == null
            ? DateTime.now().add(const Duration(hours: 1))
            : DateTime.fromMillisecondsSinceEpoch(session.expiresAt! * 1000),
        persistent: remember,
      );
    } on AuthException {
      rethrow;
    } on sb.AuthException catch (e) {
      throw mapAuthError(e);
    } catch (_) {
      throw const AuthException(AuthErrorCode.network, _offline);
    }
  }

  @override
  Future<void> requestPasswordReset({required String identifier}) async {
    final v = identifier.trim();
    try {
      if (AuthValidators.isEmployeeId(v)) {
        // ID-only accounts have no inbox: queue a request for the
        // dispatcher (database function, see migrations).
        await _client.rpc(
          'request_employee_password_reset',
          params: {'p_employee_id': v.toUpperCase()},
        );
      } else {
        await _client.auth.resetPasswordForEmail(
          v,
          redirectTo: AppConfig.passwordResetRedirect.isEmpty
              ? null
              : AppConfig.passwordResetRedirect,
        );
      }
    } on sb.AuthException catch (e) {
      // Don't reveal whether the account exists — only surface throttling.
      final mapped = mapAuthError(e);
      if (mapped.code == AuthErrorCode.lockedOut) throw mapped;
    } on sb.PostgrestException {
      // Same: unknown IDs and other server-side refusals look identical.
    } catch (_) {
      throw const AuthException(AuthErrorCode.network, _offline);
    }
  }

  @override
  Future<void> signOut() async {
    await _client.auth.signOut();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(rememberKey);
  }

  /// Called once at startup: if the user didn't tick "keep me signed in"
  /// last time, drop the stored session.
  Future<void> enforceRememberChoice() async {
    if (_client.auth.currentSession == null) return;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(rememberKey) != true) {
      await _client.auth.signOut(scope: sb.SignOutScope.local);
    }
  }

  static Map<String, String> attributesOf(sb.User user) {
    const keys = [
      SubjectAttr.userType,
      SubjectAttr.department,
      SubjectAttr.designation,
      SubjectAttr.organization,
      SubjectAttr.status,
    ];
    final meta = user.appMetadata;
    return {
      for (final k in keys)
        if (meta[k] != null && '${meta[k]}'.isNotEmpty) k: '${meta[k]}',
    };
  }

  Future<String> _displayName(sb.User user) async {
    try {
      final row = await _client
          .from('profiles')
          .select('display_name')
          .eq('id', user.id)
          .maybeSingle();
      final name = row?['display_name'] as String?;
      if (name != null && name.isNotEmpty) return name;
    } catch (_) {
      // Profile row missing or not readable yet — fall back below.
    }
    final meta = user.userMetadata?['display_name'] as String?;
    if (meta != null && meta.isNotEmpty) return meta;
    final email = user.email ?? '';
    return email.contains('@') ? email.split('@').first.toUpperCase() : email;
  }

  static AuthException mapAuthError(sb.AuthException e) {
    final code = e.code ?? '';
    if (e is sb.AuthRetryableFetchException) {
      return const AuthException(AuthErrorCode.network, _offline);
    }
    if (code == 'user_banned') {
      return const AuthException(AuthErrorCode.accountDisabled, _disabled);
    }
    if (e.statusCode == '429' || code.startsWith('over_')) {
      return const AuthException(
        AuthErrorCode.lockedOut,
        'Too many attempts. Wait a few minutes and try again.',
      );
    }
    if (code == 'email_not_confirmed') {
      return const AuthException(
        AuthErrorCode.invalidCredentials,
        'Confirm your email address first — check your inbox for the link.',
      );
    }
    return const AuthException(
      AuthErrorCode.invalidCredentials,
      _badCredentials,
    );
  }

  static const _badCredentials =
      'Those details don\'t match our records. Check them and try again.';
  static const _disabled =
      'This account has been deactivated. Contact your system administrator.';
  static const _offline =
      'Can\'t reach the server. Check your connection and try again.';
}
