import 'package:e_haul_system/features/landing/intro/logo_intro.dart';
import 'package:flutter_test/flutter_test.dart';

/// Steps frames until the opening logo reveal has landed in the nav bar.
Future<void> finishIntro(WidgetTester tester) async {
  for (var i = 0; i < 400; i++) {
    if (find.byType(LogoIntroOverlay).evaluate().isEmpty) break;
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(find.byType(LogoIntroOverlay), findsNothing);
}
