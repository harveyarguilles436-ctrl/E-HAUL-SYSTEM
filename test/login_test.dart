import 'package:e_haul_system/core/theme/app_theme.dart';
import 'package:e_haul_system/main.dart';
import 'package:e_haul_system/features/auth/data/auth_models.dart';
import 'package:e_haul_system/features/auth/data/auth_repository.dart';
import 'package:e_haul_system/features/auth/data/demo_accounts.dart';
import 'package:e_haul_system/features/auth/login_page.dart';
import 'package:e_haul_system/features/auth/widgets/login_form.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/intro.dart';

DemoAccount _account(String designation) => kDemoAccounts.firstWhere(
  (a) => a.attributes[SubjectAttr.designation] == designation && a.active,
);

void main() {
  group('DemoAuthRepository', () {
    test('signs in a staff account by Employee ID', () async {
      final repo = DemoAuthRepository(latency: Duration.zero);
      final a = _account('Operations Admin');
      final s = await repo.signIn(
        identifier: a.identifiers.last.toLowerCase(),
        password: a.password,
        remember: false,
      );
      expect(s[SubjectAttr.department], 'operations');
      expect(s.headline, 'Operations Admin');
      expect(s.persistent, isFalse);
    });

    test('rejects a deactivated account', () async {
      final repo = DemoAuthRepository(latency: Duration.zero);
      final a = kDemoAccounts.firstWhere((a) => !a.active);
      expect(
        repo.signIn(
          identifier: a.identifiers.first,
          password: a.password,
          remember: false,
        ),
        throwsA(
          isA<AuthException>().having(
            (e) => e.code,
            'code',
            AuthErrorCode.accountDisabled,
          ),
        ),
      );
    });

    test('locks out after repeated failures', () async {
      final repo = DemoAuthRepository(latency: Duration.zero);
      Future<void> attempt() => repo.signIn(
        identifier: 'DRV-0142',
        password: 'not-the-password',
        remember: false,
      );
      for (var i = 1; i < DemoAuthRepository.maxAttempts; i++) {
        await expectLater(
          attempt(),
          throwsA(
            isA<AuthException>().having(
              (e) => e.code,
              'code',
              AuthErrorCode.invalidCredentials,
            ),
          ),
        );
      }
      await expectLater(
        attempt(),
        throwsA(
          isA<AuthException>().having(
            (e) => e.code,
            'code',
            AuthErrorCode.lockedOut,
          ),
        ),
      );
    });
  });

  group('LoginPage', () {
    setUp(() {
      AuthRepository.instance = DemoAuthRepository(
        latency: const Duration(milliseconds: 50),
      );
    });

    Future<void> pumpLogin(WidgetTester tester, Size size) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(theme: AppTheme.light, home: const LoginPage()),
      );
      await tester.pump(const Duration(milliseconds: 1200));
    }

    for (final (chip, title) in const [
      ('Super Admin', 'Overview'),
      ('Operations', 'Command center'),
      ('Finance', 'Overview'),
      ('Driver', 'Trip ticket'),
      ('Client', 'Overview'),
    ]) {
      testWidgets('quick access opens the $chip dashboard', (tester) async {
        AuthRepository.instance = DemoAuthRepository(latency: Duration.zero);
        await pumpLogin(tester, const Size(1440, 900));
        final target = find.text(chip).last;
        await tester.ensureVisible(target);
        await tester.pump();
        await tester.tap(target);
        for (var i = 0; i < 15; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(find.text('SAMPLE DATA'), findsOneWidget);
        expect(find.text(title), findsWidgets);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('shows validation errors on empty submit', (tester) async {
      await pumpLogin(tester, const Size(1440, 900));
      await tester.ensureVisible(find.byKey(LoginForm.submitKey));
      await tester.pump();
      await tester.tap(find.byKey(LoginForm.submitKey));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Email or Employee ID is required'), findsOneWidget);
      expect(find.text('Password is required'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('wrong password shows an error, right one signs in', (
      tester,
    ) async {
      await pumpLogin(tester, const Size(390, 844));
      final a = _account('Super Admin');
      final fields = find.byType(TextFormField);

      await tester.enterText(fields.at(0), a.identifiers.first);
      await tester.enterText(fields.at(1), 'wrong-password');
      await tester.ensureVisible(find.byKey(LoginForm.submitKey));
      await tester.pump();
      await tester.tap(find.byKey(LoginForm.submitKey));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.textContaining("don't match our records"), findsOneWidget);

      await tester.enterText(fields.at(1), a.password);
      await tester.pump(const Duration(milliseconds: 400)); // banner settles
      await tester.ensureVisible(find.byKey(LoginForm.submitKey));
      await tester.pump();
      await tester.tap(find.byKey(LoginForm.submitKey));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('SIGNED IN'), findsOneWidget);
      // Signing in opens the ABAC-resolved workspace.
      for (var i = 0; i < 15; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('SAMPLE DATA'), findsOneWidget);
      expect(find.text('Overview'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('has no portal tabs — one sign-in for everyone', (
      tester,
    ) async {
      await pumpLogin(tester, const Size(1024, 768));
      expect(find.text('DRIVER'), findsNothing);
      expect(find.text('CLIENT'), findsNothing);
      expect(find.text('EMAIL OR EMPLOYEE ID'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('truck flies landing → login and back without errors', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    AuthRepository.instance = DemoAuthRepository(latency: Duration.zero);

    await tester.pumpWidget(const EHaulApp());
    await finishIntro(tester);
    await tester.pump(const Duration(milliseconds: 1700));
    await tester.tap(find.text('LOGIN').hitTestable().first);
    // Mid-flight frames.
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Welcome back.'), findsOneWidget);

    await tester.tap(find.text('SITE'));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Welcome back.'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
