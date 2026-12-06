/// Build-time configuration, passed with `--dart-define-from-file=env.json`
/// (see `env.example.json`). Nothing secret lives here: the Supabase URL and
/// publishable (anon) key are meant to ship inside the app — the database is
/// protected by Row Level Security, not by hiding the key.
///
/// NEVER put the `service_role` / secret key in the app or in env.json.
abstract final class AppConfig {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');

  /// Project "publishable" key (`sb_publishable_…`) or legacy anon key.
  static const supabaseKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  /// Domain used for accounts that sign in with an Employee ID instead of a
  /// real email: `DRV-0142` → `drv-0142@<this domain>`.
  static const employeeLoginDomain = String.fromEnvironment(
    'EMPLOYEE_LOGIN_DOMAIN',
    defaultValue: 'employees.e-haul.internal',
  );

  /// Where Supabase's password-reset email links back to (optional).
  static const passwordResetRedirect = String.fromEnvironment(
    'PASSWORD_RESET_REDIRECT',
  );

  static bool get hasSupabase =>
      supabaseUrl.isNotEmpty && supabaseKey.isNotEmpty;
}
