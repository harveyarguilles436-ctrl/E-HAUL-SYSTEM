import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../core/theme/brand_colors.dart';
import '../../core/widgets/brand_logo.dart';
import '../../core/widgets/interactive.dart';
import '../auth/login_page.dart';
import 'data/landing_content.dart';
import 'sections/footer_section.dart';
import 'sections/hero_section.dart';
import 'sections/modules_carousel_section.dart';
import 'sections/nav_bar.dart';
import 'sections/operations_track_section.dart';
import 'sections/services_section.dart';
import 'sections/spotlight_section.dart';

/// Entry point for the public site: a short opening transition, then the
/// landing page. Two curtains (lime, then ink) wipe upward while the page
/// eases in underneath; the hero entrance starts as they clear.
class LandingShell extends StatefulWidget {
  const LandingShell({super.key});

  @override
  State<LandingShell> createState() => _LandingShellState();
}

class _LandingShellState extends State<LandingShell>
    with SingleTickerProviderStateMixin {
  late final AnimationController _open = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );
  final ValueNotifier<bool> _introDone = ValueNotifier(false);

  /// While non-null, the hero entrance is held at this value so its states
  /// pre-render behind the closed curtain (see [_warmUpThenOpen]).
  final ValueNotifier<double?> _warming = ValueNotifier(0.3);
  bool _curtainGone = false;

  @override
  void initState() {
    super.initState();
    _open.addListener(() {
      if (!_introDone.value && _open.value >= 0.35) _introDone.value = true;
    });
    _warmUpThenOpen();
  }

  /// Everything the opening reveals is drawn for the first time somewhere
  /// in it: the hero headline and buttons start fully transparent, so
  /// Flutter skips them until they fade in, and their first draw (text
  /// layout, glyph rasterising, GPU shader compiles) used to land mid-
  /// curtain as a long frame — the curtain visibly stopped. Instead, while
  /// the dark curtain still covers the whole screen, render the finished
  /// intro state for a few frames, reset it, and only then open. The
  /// curtain's timing and easing are unchanged; it just starts once the
  /// page is ready.
  Future<void> _warmUpThenOpen() async {
    final binding = WidgetsBinding.instance;
    await BrandLogoImage.load();
    // Mid-fade states draw through offscreen layers (a different, costlier
    // path than fully opaque), so warm a few points of the entrance, then
    // its end state, then reset it to the start.
    for (final v in const [0.3, 0.6, 0.85, 1.0, 1.0, null, null]) {
      if (!mounted) return;
      _warming.value = v;
      binding.scheduleFrame();
      await binding.endOfFrame;
    }
    if (!mounted) return;
    _open.forward().whenComplete(() {
      if (mounted) setState(() => _curtainGone = true);
    });
  }

  /// What shows through the page while it fades in: the host page's
  /// default (white) background behind the Flutter view.
  static const _pageBackdrop = Color(0xFFFFFFFF);

  double get _fadeIn =>
      const Interval(0.2, 1, curve: Curves.easeOutCubic).transform(_open.value);

  @override
  void dispose() {
    _open.dispose();
    _introDone.dispose();
    _warming.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        AnimatedBuilder(
          animation: _open,
          builder: (context, child) {
            final t = _fadeIn;
            return Transform.scale(scale: 1.04 - 0.04 * t, child: child);
          },
          child: RepaintBoundary(
            child: LandingPage(introDone: _introDone, warming: _warming),
          ),
        ),
        // The page fades in from the white page background. Drawing that
        // as a white veil on top gives exactly the same pixels as
        // Opacity(t) over white, without rendering the whole page (3D truck
        // included) into an offscreen layer every frame.
        if (!_curtainGone)
          IgnorePointer(
            child: AnimatedBuilder(
              animation: _open,
              builder: (context, _) => _fadeIn >= 1
                  ? const SizedBox.shrink()
                  : ColoredBox(
                      color: _pageBackdrop.withValues(alpha: 1 - _fadeIn),
                      child: const SizedBox.expand(),
                    ),
            ),
          ),
        if (!_curtainGone)
          IgnorePointer(
            child: AnimatedBuilder(
              animation: _open,
              builder: (context, _) {
                double wipe(double begin, double end) => Interval(
                  begin,
                  end,
                  curve: Curves.easeInOutCubic,
                ).transform(_open.value);
                return Stack(
                  children: [
                    _Curtain(
                      color: BrandColors.lime,
                      progress: wipe(0.12, 0.72),
                    ),
                    _Curtain(color: BrandColors.ink, progress: wipe(0, 0.6)),
                  ],
                );
              },
            ),
          ),
      ],
    );
  }
}

/// Full-screen panel that slides up and out as [progress] goes 0 → 1.
class _Curtain extends StatelessWidget {
  const _Curtain({required this.color, required this.progress});

  final Color color;
  final double progress;

  @override
  Widget build(BuildContext context) {
    if (progress >= 1) return const SizedBox.shrink();
    return Positioned.fill(
      child: FractionalTranslation(
        translation: Offset(0, -progress),
        child: ColoredBox(color: color),
      ),
    );
  }
}

/// The scrolling landing page with all editorial sections.
class LandingPage extends StatefulWidget {
  const LandingPage({
    super.key,
    required this.introDone,
    this.warming = const _NotWarming(),
  });

  final ValueListenable<bool> introDone;

  /// Hero entrance value to pre-render behind the curtain (null = none).
  final ValueListenable<double?> warming;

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
    if (scrolled != _scrolled || hidden != _navHidden) {
      setState(() {
        _scrolled = scrolled;
        _navHidden = hidden;
      });
    }
    // Finding the active section walks five render boxes; wheel and
    // trackpad can fire several scroll events per frame, so do it once
    // per frame (immediately during animated scrolls, which update
    // mid-frame).
    if (SchedulerBinding.instance.schedulerPhase != SchedulerPhase.idle) {
      _updateActive();
    } else if (!_activeQueued) {
      _activeQueued = true;
      SchedulerBinding.instance.scheduleFrameCallback((_) {
        _activeQueued = false;
        _updateActive();
      });
    }
  }

  bool _activeQueued = false;

  void _updateActive() {
    if (!mounted || !_scroll.hasClients) return;
    // Active section = last section whose top has passed 40% of the viewport.
    final vh = _scroll.position.viewportDimension;
    var active = LandingSection.home;
    for (final s in LandingSection.values) {
      final box = _keys[s]!.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.attached) continue;
      final top = box.localToGlobal(Offset.zero).dy;
      if (top <= vh * 0.4) active = s;
    }
    if (active != _active) setState(() => _active = active);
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
                        child: RepaintBoundary(
                          child: HeroSection(
                            scrollController: _scroll,
                            introDone: widget.introDone,
                            warming: widget.warming,
                            onAction: _handleAction,
                          ),
                        ),
                      ),
                      KeyedSubtree(
                        key: _keys[LandingSection.about],
                        child: RepaintBoundary(
                          child: SpotlightSection(
                            scrollController: _scroll,
                            onAction: _handleAction,
                          ),
                        ),
                      ),
                      KeyedSubtree(
                        key: _keys[LandingSection.operations],
                        child: RepaintBoundary(
                          child: OperationsTrackSection(
                            scrollController: _scroll,
                          ),
                        ),
                      ),
                      KeyedSubtree(
                        key: _keys[LandingSection.modules],
                        child: RepaintBoundary(
                          child: ModulesCarouselSection(
                            scrollController: _scroll,
                            onAction: _handleAction,
                          ),
                        ),
                      ),
                      KeyedSubtree(
                        key: _keys[LandingSection.services],
                        child: RepaintBoundary(
                          child: ServicesSection(
                            scrollController: _scroll,
                            onAction: _handleAction,
                          ),
                        ),
                      ),
                      RepaintBoundary(
                        child: FooterSection(
                          onAction: _handleAction,
                          onBackToTop: () => _scroll.animateTo(
                            0,
                            duration: const Duration(milliseconds: 1400),
                            curve: Curves.easeInOutCubic,
                          ),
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

/// A [ValueListenable] that is always null (no warm-up phase).
class _NotWarming implements ValueListenable<double?> {
  const _NotWarming();

  @override
  double? get value => null;

  @override
  void addListener(VoidCallback listener) {}

  @override
  void removeListener(VoidCallback listener) {}
}
