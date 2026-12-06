import 'auth_repository.dart';

/// Picks the auth backend at startup.
///
/// The app currently runs fully offline: sign-in uses the local accounts in
/// demo_accounts.dart (also reachable from the login page's Quick access).
/// The Supabase implementation (supabase_auth_repository.dart) is kept but
/// not started. To switch back, initialize Supabase here and set
/// `AuthRepository.instance = SupabaseAuthRepository(...)`.
abstract final class AuthBootstrap {
  static Future<void> init() async {
    AuthRepository.instance = DemoAuthRepository();
  }
}
