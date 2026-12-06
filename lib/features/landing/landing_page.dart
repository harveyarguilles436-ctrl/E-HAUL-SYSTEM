import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../../core/theme/brand_colors.dart';
import '../../core/widgets/interactive.dart';
import '../auth/login_page.dart';
import 'data/landing_content.dart';
import 'sections/footer_section.dart';
import 'sections/hero_section.dart';
import 'sections/modules_carousel_section.dart';
import 'sections/nav_bar.dart';
import 'sections/operations_track_section.dart';
import 'sections/preloader.dart';
import 'sections/services_section.dart';
import 'sections/spotlight_section.dart';

/// Entry point for the public site: brand preloader → landing page.
class LandingShell extends StatefulWidget {
  const LandingShell({super.key});

  @override
  State<LandingShell> createState() => _LandingShellState();
}

class _LandingShellState extends State<LandingShell>
    with TickerProviderStateMixin {
  late final AnimationController _loading = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  );
  late final AnimationController _reveal = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );
  final ValueNotifier<bool> _introDone = ValueNotifier(false);
  bool _preloaderGone = false;

  @override
  void initState() {
    super.initState();
    _loading.forward().whenComplete(_startReveal);
    _reveal.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        setState(() => _preloaderGone = true);
      }
    });
  }

  void _startReveal() {
    if (!mounted || _reveal.isAnimating || _reveal.isCompleted) return;
    _introDone.value = true; // kick off the hero entrance under the reveal
    _reveal.forward();
  }

  void _skip() {
    _loading.stop();
    _startReveal();
  }

  @override
  void dispose() {
    _loading.dispose();
    _reveal.dispose();
    _introDone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        LandingPage(introDone: _introDone),
        if (!_preloaderGone)
          AnimatedBuilder(
            animation: _reveal,
            builder: (context, child) => ClipPath(
              clipper: RevealHoleClipper(
                Curves.easeInOutCubic.transform(_reveal.value),
              ),
              child: child,
            ),
            child: Preloader(progress: _loading, exit: _reveal, onSkip: _skip),
          ),
      ],
    );
  }
}

/// The scrolling landing page with all editorial sections.
class LandingPage extends StatefulWidget {
  const LandingPage({super.key, required this.introDone});

  final ValueListenable<bool> introDone;

  @override
  State<LandingPage> createState() => _LandingPageState();
}

class _LandingPageState extends State<LandingPage> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  final _scroll = ScrollController();
  final _keys = {for (final s in LandingSection.values) s: GlobalKey()};

  LandingSection _active = LandingSection.home;
  bool _scrolled = false;
  bool _navHidden = false;
  double _lastOffset = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    final offset = _scroll.offset;
    final scrolled = offset > 24;
    // Hide the nav while scrolling down, show it again when scrolling up.
    final delta = offset - _lastOffset;
    var hidden = _navHidden;
    if (delta > 6 && offset > 400) hidden = true;
    if (delta < -6 || offset < 400) hidden = false;
    _lastOffset = offset;

    // Active section = last section whose top has passed 40% of the viewport.
    final vh = _scroll.position.viewportDimension;
    var active = LandingSection.home;
    for (final s in LandingSection.values) {
      final box = _keys[s]!.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.attached) continue;
      final top = box.localToGlobal(Offset.zero).dy;
      if (top <= vh * 0.4) active = s;
    }

    if (scrolled != _scrolled || hidden != _navHidden || active != _active) {
      setState(() {
        _scrolled = scrolled;
        _navHidden = hidden;
        _active = active;
      });
    }
  }

  void _scrollTo(LandingSection section) {
    final ctx = _keys[section]!.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      duration: const Duration(milliseconds: 1100),
      curve: Curves.easeInOutCubic,
    );
  }

  void _openLogin() {
    Navigator.of(context).push(
      LoginPage.route(
        onRequestAccess: () {
          Navigator.of(context).pop();
          _handleAction(LandingAction.bookHaul);
        },
      ),
    );
  }

  /// Single hook for every CTA on the page.
  /// TODO: replace the snackbar with real navigation once modules exist,
  /// e.g. `Navigator.pushNamed(context, AppRoutes.login)`.
  void _handleAction(LandingAction action) {
    if (action == LandingAction.exploreSystem) {
      _scrollTo(LandingSection.modules);
      return;
    }
    if (action == LandingAction.login || action == LandingAction.clientPortal) {
      _openLogin();
      return;
    }
    final label = switch (action) {
      LandingAction.login => 'Login',
      LandingAction.bookHaul => 'Book a Haul',
      LandingAction.dispatch => 'Dispatch & Routing',
      LandingAction.fleet => 'Fleet & GPS',
      LandingAction.compliance => 'Audit & Compliance',
      LandingAction.clientPortal => 'Client Portal',
      LandingAction.billing => 'Billing & Analytics',
      LandingAction.requestService => 'Request Pickup',
      LandingAction.exploreSystem => 'Explore System',
    };
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('$label — module coming soon to E-HAUL-SYSTEM.'),
          width: 420,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: BrandColors.offWhite,
      endDrawer: LandingMenuDrawer(
        active: _active,
        onNavigate: _scrollTo,
        onAction: _handleAction,
      ),
      body: CursorGlow(
        child: Stack(
          children: [
            LandingScrollScope(
              controller: _scroll,
              child: Scrollbar(
                controller: _scroll,
                child: SingleChildScrollView(
                  controller: _scroll,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      KeyedSubtree(
                        key: _keys[LandingSection.home],
                        child: HeroSection(
                          scrollController: _scroll,
                          introDone: widget.introDone,
                          onAction: _handleAction,
                        ),
                      ),
                      KeyedSubtree(
                        key: _keys[LandingSection.about],
                        child: SpotlightSection(
                          scrollController: _scroll,
                          onAction: _handleAction,
                        ),
                      ),
                      KeyedSubtree(
                        key: _keys[LandingSection.operations],
                        child: OperationsTrackSection(
                          scrollController: _scroll,
                        ),
                      ),
                      KeyedSubtree(
                        key: _keys[LandingSection.modules],
                        child: ModulesCarouselSection(onAction: _handleAction),
                      ),
                      KeyedSubtree(
                        key: _keys[LandingSection.services],
                        child: ServicesSection(onAction: _handleAction),
                      ),
                      FooterSection(
                        onAction: _handleAction,
                        onBackToTop: () => _scroll.animateTo(
                          0,
                          duration: const Duration(milliseconds: 1400),
                          curve: Curves.easeInOutCubic,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: 3,
              child: IgnorePointer(
                child: _ScrollProgressBar(controller: _scroll),
              ),
            ),
            Positioned(
              right: 20,
              bottom: 24,
              child: _BackToTopButton(
                controller: _scroll,
                onPressed: () => _scroll.animateTo(
                  0,
                  duration: const Duration(milliseconds: 1400),
                  curve: Curves.easeInOutCubic,
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: SafeArea(
                bottom: false,
                child: LandingNavBar(
                  active: _active,
                  scrolled: _scrolled,
                  hidden: _navHidden,
                  onNavigate: _scrollTo,
                  onAction: _handleAction,
                  onOpenMenu: () => _scaffoldKey.currentState?.openEndDrawer(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Thin lime bar along the top edge showing how far down the page you are.
class _ScrollProgressBar extends StatelessWidget {
  const _ScrollProgressBar({required this.controller});

  final ScrollController controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        var p = 0.0;
        if (controller.hasClients &&
            controller.position.hasContentDimensions &&
            controller.position.maxScrollExtent > 0) {
          p = (controller.offset / controller.position.maxScrollExtent).clamp(
            0.0,
            1.0,
          );
        }
        return Align(
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: p,
            heightFactor: 1,
            child: const DecoratedBox(
              decoration: BoxDecoration(gradient: BrandColors.limeGradient),
            ),
          ),
        );
      },
    );
  }
}

/// Floating round button that appears after ~2 screens of scrolling.
class _BackToTopButton extends StatelessWidget {
  const _BackToTopButton({required this.controller, required this.onPressed});

  final ScrollController controller;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final show =
            controller.hasClients &&
            controller.offset > MediaQuery.sizeOf(context).height * 2;
        return IgnorePointer(
          ignoring: !show,
          child: AnimatedScale(
            scale: show ? 1 : 0.6,
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutBack,
            child: AnimatedOpacity(
              opacity: show ? 1 : 0,
              duration: const Duration(milliseconds: 220),
              child: Material(
                color: BrandColors.ink,
                shape: const CircleBorder(),
                elevation: 6,
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: onPressed,
                  child: const SizedBox(
                    width: 52,
                    height: 52,
                    child: Icon(Icons.north_rounded, color: BrandColors.lime),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
