import 'package:e_haul_system/features/auth/data/auth_models.dart';
import 'package:e_haul_system/features/auth/data/supabase_auth_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

void main() {
  group('loginEmailFor', () {
    test('maps an Employee ID to its login address', () {
      expect(
        SupabaseAuthRepository.loginEmailFor(' DRV-0142 '),
        'drv-0142@employees.e-haul.internal',
      );
    });

    test('leaves real emails alone', () {
      expect(
        SupabaseAuthRepository.loginEmailFor('ops@company.com'),
        'ops@company.com',
      );
    });
  });

  group('mapAuthError', () {
    AuthErrorCode codeOf(sb.AuthException e) =>
        SupabaseAuthRepository.mapAuthError(e).code;

    test('wrong password → invalid credentials', () {
      expect(
        codeOf(
          const sb.AuthApiException(
            'Invalid login credentials',
            statusCode: '400',
            code: 'invalid_credentials',
          ),
        ),
        AuthErrorCode.invalidCredentials,
      );
    });

    test('banned user → account disabled', () {
      expect(
        codeOf(
          const sb.AuthApiException(
            'User is banned',
            statusCode: '400',
            code: 'user_banned',
          ),
        ),
        AuthErrorCode.accountDisabled,
      );
    });

    test('rate limit → locked out', () {
      expect(
        codeOf(
          const sb.AuthApiException(
            'Too many requests',
            statusCode: '429',
            code: 'over_request_rate_limit',
          ),
        ),
        AuthErrorCode.lockedOut,
      );
    });

    test('network failure → network', () {
      expect(
        codeOf(sb.AuthRetryableFetchException(message: 'offline')),
        AuthErrorCode.network,
      );
    });
  });
}
