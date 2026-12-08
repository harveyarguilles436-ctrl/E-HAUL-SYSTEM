import 'package:flutter/foundation.dart' show ValueListenable, kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../core/theme/brand_colors.dart';
import '../../core/widgets/brand_logo.dart';
import '../../core/widgets/interactive.dart';
import '../../core/widgets/logo_reveal.dart';
import '../auth/login_page.dart';
import 'data/landing_content.dart';
import 'intro/logo_intro.dart';
import 'sections/footer_section.dart';
import 'sections/hero_section.dart';
import 'sections/modules_carousel_section.dart';
import 'sections/nav_bar.dart';
import 'sections/operations_track_section.dart';
import 'sections/services_section.dart';
import 'sections/spotlight_section.dart';

/// Entry point for the public site: the logo reveal, then the landing page.
///
/// The emblem draws itself in the centre of a blank canvas, the wordmark
/// wipes out beside it, then the lockup glides into the nav-bar logo slot
/// while the page fades up and its pieces stagger in (see
/// [LogoIntroTimeline]). Press Shift+R to replay it.
class LandingShell extends StatefulWidget {
  const LandingShell({super.key});

  @override
  State<LandingShell> createState() => _LandingShellState();
}

class _LandingShellState extends State<LandingShell>
    with SingleTickerProviderStateMixin {
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: LogoIntroTimeline.duration,
  );
  final ValueNotifier<bool> _introDone = ValueNotifier(false);
  final ValueNotifier<int> _replays = ValueNotifier(0);
  final GlobalKey _navLogo = GlobalKey();

  /// While non-null, the hero entrance is held at this value so its states
  /// pre-render behind the splash (see [_warmUpThenPlay]).
  final ValueNotifier<double?> _warming = ValueNotifier(0.3);
  bool _overlayGone = false;

  @override
  void initState() {
    super.initState();
    _intro.addListener(() {
      if (!_introDone.value && LogoIntroTimeline(_intro.value).heroStarted) {
        _introDone.value = true;
      }
    });
    _warmUpThenPlay();
  }

  /// The hero headline and buttons start fully transparent, so Flutter
  /// skips them until they fade in, and their first draw (text layout,
  /// glyph rasterising, shader compiles) would land mid-flight as a long
  /// frame. While the splash still covers the page, render the finished
  /// entrance for a few frames, reset it, and only then start the reveal.
  Future<void> _warmUpThenPlay() async {
    final binding = WidgetsBinding.instance;
    // Never hold the intro hostage to the artwork: the vector strokes draw
    // first anyway, and the image fades in whenever it is ready.
    await Future.wait([BrandLogoImage.load(), EmblemParts.load()])
        .timeout(const Duration(seconds: 2), onTimeout: () => const []);
    for (final v in const [0.3, 0.6, 0.85, 1.0, 1.0, null, null]) {
      if (!mounted) return;
      _warming.value = v;
      binding.scheduleFrame();
      await binding.endOfFrame;
    }
    if (!mounted) return;
    _play();
  }

  void _play() {
    _intro.forward(from: 0).whenComplete(() {
      if (mounted && _intro.isCompleted) setState(() => _overlayGone = true);
    });
  }

  /// Runs the whole opening again from the top of the page.
  void _replay() {
    if (_warming.value != null) return;
    _introDone.value = false;
    _replays.value++;
    setState(() => _overlayGone = false);
    _play();
  }

  @override
  void dispose() {
    _intro.dispose();
    _introDone.dispose();
    _replays.dispose();
    _warming.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyR, shift: true): _replay,
      },
      child: Focus(
        autofocus: true,
        child: Stack(
          children: [
            RepaintBoundary(
              child: LandingPage(
                introDone: _introDone,
                warming: _warming,
                intro: _intro,
                navLogoKey: _navLogo,
                replays: _replays,
              ),
            ),
            if (!_overlayGone)
              Positioned.fill(
                child: LogoIntroOverlay(
                  animation: _intro,
                  targetKey: _navLogo,
                  markSize: LandingNavBar.markSizeFor(width),
                ),
              ),
            if (kDebugMode)
              Positioned(
                left: 16,
                bottom: 16,
                child: TextButton.icon(
                  onPressed: _replay,
                  icon: const Icon(Icons.replay_rounded, size: 18),
                  label: const Text('Replay intro'),
                ),
              ),
          ],
        ),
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
    this.intro = kAlwaysCompleteAnimation,
    this.navLogoKey,
    this.replays,
  });

  final ValueListenable<bool> introDone;

  /// Hero entrance value to pre-render behind the curtain (null = none).
  final ValueListenable<double?> warming;

  /// Opening-intro progress (drives the nav-bar entrance).
  final Animation<double> intro;

  /// Key for the nav-bar logo, where the opening reveal lands.
  final GlobalKey? navLogoKey;

  /// Bumped when the intro replays: the page jumps back to the top.
  final Listenable? replays;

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
    widget.replays?.addListener(_toTop);
  }

  void _toTop() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  void dispose() {
    _scroll.removeListener(_onScroll);
    widget.replays?.removeListener(_toTop);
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
                  logoKey: widget.navLogoKey,
                  intro: widget.intro,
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
