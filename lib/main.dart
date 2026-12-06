import 'package:flutter/material.dart';

import 'core/theme/app_theme.dart';
import 'features/auth/data/auth_bootstrap.dart';
import 'features/auth/login_page.dart';
import 'features/landing/landing_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Connects Supabase when env.json provides it (see README → Supabase).
  await AuthBootstrap.init();
  runApp(const EHaulApp());
}

/// E-HAUL-SYSTEM — Express Waste Solutions, Inc. "WE TRANSPORT SOLUTIONS".
///
/// Built so far: the public landing page and the sign-in page. Add the
/// system modules as new folders under `lib/features/` and register their
/// routes here.
class EHaulApp extends StatelessWidget {
  const EHaulApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'E-Haul-System | Express Waste Solutions, Inc.',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: const LandingShell(),
      onGenerateRoute: (settings) =>
          settings.name == LoginPage.routeName ? LoginPage.route() : null,
    );
  }
}
