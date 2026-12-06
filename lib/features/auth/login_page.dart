import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/brand_colors.dart';
import '../../core/widgets/brand_logo.dart';
import '../../core/widgets/hover_builder.dart';
import 'data/auth_models.dart';
import 'widgets/login_form.dart';
import 'widgets/login_showcase.dart';

/// E-HAUL-SYSTEM sign-in page — one form for everyone; access is
/// attribute-based (ABAC) and decided by the server after sign-in.
///
/// Wide screens: light brand panel with the interactive 3D truck on the
/// left, dark sign-in panel on the right. Phones: the dark panel only.
///
/// Opening it from the site: the landing truck glides into the left panel
/// (shared [Hero]), the panel's text fades in and the form slides in from
/// the right. Going back plays the same motion in reverse.
class LoginPage extends StatefulWidget {
  const LoginPage({super.key, this.onSignedIn, this.onRequestAccess});

  static const routeName = '/login';

  static Route<void> route({VoidCallback? onRequestAccess}) =>
      PageRouteBuilder<void>(
        settings: const RouteSettings(name: routeName),
        transitionDuration: const Duration(milliseconds: 1000),
        reverseTransitionDuration: const Duration(milliseconds: 850),
        pageBuilder: (context, _, _) =>
            LoginPage(onRequestAccess: onRequestAccess),
        // The page animates its own parts (see build); no whole-page fade.
        transitionsBuilder: (context, anim, _, child) => child,
      );

  /// Called with the new session. Defaults to [_defaultSignedIn].
  final void Function(BuildContext context, AuthSession session)? onSignedIn;

  /// "New client?" link target.
  final VoidCallback? onRequestAccess;

  /// TODO: open the workspace the session's attributes allow once those
  /// modules exist, e.g. `Navigator.pushReplacementNamed(context, '/app')`
  /// and let the ABAC policies decide which tools it shows.
  static void _defaultSignedIn(BuildContext context, AuthSession s) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          width: 440,
          content: Text(
            'Signed in as ${s.displayName} · ${s.headline}. '
            'Your workspace is the next module.',
          ),
        ),
      );
  }

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  /// The form panel — the flying truck is clipped at its left edge.
  final _panelKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final wide = w >= 1000;
    final formWidth = wide ? (w * 0.4).clamp(460.0, 580.0) : w;
    final route = ModalRoute.of(context)?.animation ?? kAlwaysCompleteAnimation;
    final curved = CurvedAnimation(
      parent: route,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );

    final panel = _SignInPanel(
      compact: Breakpoints.isMobile(w),
      onSignedIn: (s) =>
          (widget.onSignedIn ?? LoginPage._defaultSignedIn)(context, s),
      onRequestAccess: widget.onRequestAccess,
    );

    return Scaffold(
      // Transparent so the site stays visible while the page slides in.
      backgroundColor: Colors.transparent,
      body: wide
          ? Row(
              children: [
                Expanded(child: LoginShowcase(occluder: _panelKey)),
                SizedBox(
                  width: formWidth,
                  child: SlideTransition(
                    position: Tween(
                      begin: const Offset(1, 0),
                      end: Offset.zero,
                    ).animate(curved),
                    // Keyed inside the slide so its on-screen edge moves.
                    child: KeyedSubtree(key: _panelKey, child: panel),
                  ),
                ),
              ],
            )
          : FadeTransition(
              opacity: curved,
              child: SlideTransition(
                position: Tween(
                  begin: const Offset(0, 0.08),
                  end: Offset.zero,
                ).animate(curved),
                child: panel,
              ),
            ),
    );
  }
}

class _SignInPanel extends StatelessWidget {
  const _SignInPanel({
    required this.compact,
    required this.onSignedIn,
    this.onRequestAccess,
  });

  final bool compact;
  final ValueChanged<AuthSession> onSignedIn;
  final VoidCallback? onRequestAccess;

  @override
  Widget build(BuildContext context) {
    final pad = compact ? 22.0 : 48.0;
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: BrandColors.ink,
        gradient: RadialGradient(
          center: Alignment(1.1, -1.1),
          radius: 1.3,
          colors: [Color(0xFF0E2A12), BrandColors.ink],
        ),
      ),
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, c) => SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(pad, 20, pad, 32),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: c.maxHeight - 52),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: BrandLogo(onDark: true, markSize: 38),
                            ),
                          ),
                          const SizedBox(width: 12),
                          _BackLink(
                            onTap: () => Navigator.of(context).maybePop(),
                          ),
                        ],
                      ),
                      SizedBox(height: compact ? 36 : 56),
                      LoginForm(
                        onSignedIn: onSignedIn,
                        onRequestAccess: onRequestAccess,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BackLink extends StatelessWidget {
  const _BackLink({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Back to website',
      child: HoverBuilder(
        onTap: onTap,
        builder: (context, hovered) => AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          decoration: BoxDecoration(
            color: hovered ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedSlide(
                offset: Offset(hovered ? -0.2 : 0, 0),
                duration: const Duration(milliseconds: 220),
                child: Icon(
                  Icons.arrow_back_rounded,
                  size: 16,
                  color: hovered ? BrandColors.ink : Colors.white,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'SITE',
                style: AppText.micro(
                  color: hovered ? BrandColors.ink : Colors.white,
                  size: 10.5,
                  weight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
