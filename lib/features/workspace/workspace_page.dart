import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/brand_colors.dart';
import '../../core/widgets/brand_logo.dart';
import '../../core/widgets/hover_builder.dart';
import '../auth/data/auth_models.dart';
import '../auth/data/auth_repository.dart';
import 'dashboards/client_dashboard.dart';
import 'dashboards/driver_dashboard.dart';
import 'dashboards/finance_dashboard.dart';
import 'dashboards/operations_dashboard.dart';
import 'dashboards/super_admin_dashboard.dart';
import 'data/workspace_store.dart';
import 'widgets/ui.dart';
import 'workspace_policy.dart';

List<WorkspaceView> viewsFor(WorkspaceKind kind) => switch (kind) {
  WorkspaceKind.superAdmin => superAdminViews,
  WorkspaceKind.operations => operationsViews,
  WorkspaceKind.finance => financeViews,
  WorkspaceKind.driver => driverViews,
  WorkspaceKind.client => clientViews,
};

/// Signed-in shell: sidebar (desktop) / drawer (phone), top bar and the
/// selected view of the workspace the session's attributes allow.
class WorkspacePage extends StatefulWidget {
  const WorkspacePage({super.key, required this.session, this.store});

  final AuthSession session;

  /// Injected in tests; otherwise a fresh sample store.
  final WorkspaceStore? store;

  static Route<void> route(AuthSession session) => PageRouteBuilder<void>(
    settings: const RouteSettings(name: '/app'),
    transitionDuration: const Duration(milliseconds: 600),
    pageBuilder: (context, _, _) => WorkspacePage(session: session),
    transitionsBuilder: (context, anim, _, child) {
      final t = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: t,
        child: SlideTransition(
          position: Tween(
            begin: const Offset(0, 0.03),
            end: Offset.zero,
          ).animate(t),
          child: child,
        ),
      );
    },
  );

  @override
  State<WorkspacePage> createState() => _WorkspacePageState();
}

class _WorkspacePageState extends State<WorkspacePage> {
  late final WorkspaceStore _store = widget.store ?? WorkspaceStore();
  late final WorkspaceKind? _home = WorkspacePolicy.resolve(
    widget.session.attributes,
  );
  late WorkspaceKind? _kind = _home;
  int _view = 0;
  final _scaffold = GlobalKey<ScaffoldState>();
  final _scroll = ScrollController();

  @override
  void dispose() {
    if (widget.store == null) _store.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _signOut() async {
    await AuthRepository.instance.signOut();
    if (!mounted) return;
    Navigator.of(context).pushNamedAndRemoveUntil('/', (_) => false);
  }

  void _toTop() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _select(int i) {
    setState(() => _view = i);
    _toTop();
    _scaffold.currentState?.closeDrawer();
  }

  void _preview(WorkspaceKind k) {
    setState(() {
      _kind = k;
      _view = 0;
    });
    _toTop();
    _scaffold.currentState?.closeDrawer();
  }

  @override
  Widget build(BuildContext context) {
    final kind = _kind;
    if (kind == null) return _NoAccess(onSignOut: _signOut);

    final views = viewsFor(kind);
    final view = views[_view.clamp(0, views.length - 1)];
    final ctx = WorkspaceContext(
      store: _store,
      session: widget.session,
      kind: kind,
    );
    final w = MediaQuery.sizeOf(context).width;
    final wide = w >= 1000;

    final sidebar = _Sidebar(
      session: widget.session,
      kind: kind,
      home: _home!,
      views: views,
      selected: _view,
      onSelect: _select,
      onPreview: _preview,
      onSignOut: _signOut,
    );

    final content = ListenableBuilder(
      listenable: _store,
      builder: (context, _) => CustomScrollView(
        controller: _scroll,
        slivers: [
          SliverToBoxAdapter(
            child: _TopBar(
              title: view.label,
              code: view.code,
              session: widget.session,
              previewing: kind != _home ? kind : null,
              onMenu: wide ? null : () => _scaffold.currentState?.openDrawer(),
            ),
          ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              w < 720 ? 16 : 28,
              8,
              w < 720 ? 16 : 28,
              40,
            ),
            sliver: SliverToBoxAdapter(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 280),
                transitionBuilder: (child, a) => FadeTransition(
                  opacity: a,
                  child: SlideTransition(
                    position: Tween(
                      begin: const Offset(0, 0.015),
                      end: Offset.zero,
                    ).animate(a),
                    child: child,
                  ),
                ),
                child: KeyedSubtree(
                  key: ValueKey('${kind.name}-$_view'),
                  child: view.builder(context, ctx),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    return Scaffold(
      key: _scaffold,
      backgroundColor: BrandColors.offWhite,
      drawer: wide ? null : Drawer(width: 290, child: sidebar),
      body: wide
          ? Row(
              children: [
                SizedBox(width: 270, child: sidebar),
                Expanded(child: content),
              ],
            )
          : SafeArea(child: content),
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.session,
    required this.kind,
    required this.home,
    required this.views,
    required this.selected,
    required this.onSelect,
    required this.onPreview,
    required this.onSignOut,
  });

  final AuthSession session;
  final WorkspaceKind kind;
  final WorkspaceKind home;
  final List<WorkspaceView> views;
  final int selected;
  final ValueChanged<int> onSelect;
  final ValueChanged<WorkspaceKind> onPreview;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    final previews = WorkspacePolicy.previewable(home);
    return ColoredBox(
      color: BrandColors.ink,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(22, 22, 22, 18),
              child: Align(
                alignment: Alignment.centerLeft,
                child: BrandLogo(onDark: true, markSize: 34),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 22),
              child: Text(
                kind.label.toUpperCase(),
                style: AppText.micro(color: BrandColors.lime, size: 10),
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (var i = 0; i < views.length; i++)
                    _NavItem(
                      icon: views[i].icon,
                      label: views[i].label,
                      code: views[i].code,
                      selected: i == selected,
                      onTap: () => onSelect(i),
                    ),
                  if (previews.length > 1) ...[
                    const SizedBox(height: 22),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Text(
                        'PREVIEW WORKSPACES',
                        style: AppText.micro(
                          color: BrandColors.textOnDarkMuted,
                          size: 9.5,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (final k in previews)
                      _NavItem(
                        icon: k.icon,
                        label: k.label,
                        selected: false,
                        active: k == kind,
                        compact: true,
                        onTap: () => onPreview(k),
                      ),
                  ],
                ],
              ),
            ),
            Container(
              margin: const EdgeInsets.all(12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: BrandColors.lime,
                    child: Text(
                      _initials(session.displayName),
                      style: const TextStyle(
                        color: BrandColors.ink,
                        fontWeight: FontWeight.w900,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          session.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                          ),
                        ),
                        Text(
                          session.headline,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: BrandColors.textOnDarkMuted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Sign out',
                    onPressed: onSignOut,
                    icon: const Icon(
                      Icons.logout_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    return parts.take(2).map((p) => p[0].toUpperCase()).join();
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.code,
    this.active = false,
    this.compact = false,
  });

  final IconData icon;
  final String label;
  final String? code;
  final bool selected;
  final bool active;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return HoverBuilder(
      onTap: onTap,
      builder: (context, hovered) => AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        margin: const EdgeInsets.only(bottom: 4),
        padding: EdgeInsets.symmetric(
          horizontal: 12,
          vertical: compact ? 9 : 12,
        ),
        decoration: BoxDecoration(
          color: selected
              ? BrandColors.lime
              : (hovered ? Colors.white.withValues(alpha: 0.06) : null),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: compact ? 17 : 19,
              color: selected
                  ? BrandColors.ink
                  : (active ? BrandColors.lime : BrandColors.textOnDarkMuted),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: selected ? BrandColors.ink : Colors.white,
                  fontWeight: selected || active
                      ? FontWeight.w800
                      : FontWeight.w600,
                  fontSize: compact ? 13 : 14,
                ),
              ),
            ),
            if (code != null)
              Text(
                code!,
                style: TextStyle(
                  color: selected
                      ? BrandColors.ink.withValues(alpha: 0.6)
                      : BrandColors.textOnDarkMuted,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            if (active && !selected)
              const Icon(
                Icons.visibility_rounded,
                size: 15,
                color: BrandColors.lime,
              ),
          ],
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.title,
    required this.code,
    required this.session,
    this.previewing,
    this.onMenu,
  });

  final String title;
  final String code;
  final AuthSession session;
  final WorkspaceKind? previewing;
  final VoidCallback? onMenu;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final w = MediaQuery.sizeOf(context).width;
    final greeting = now.hour < 12
        ? 'Good morning'
        : (now.hour < 18 ? 'Good afternoon' : 'Good evening');
    return Padding(
      padding: EdgeInsets.fromLTRB(w < 720 ? 8 : 28, 18, w < 720 ? 16 : 28, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (onMenu != null)
                IconButton(
                  tooltip: 'Menu',
                  onPressed: onMenu,
                  icon: const Icon(Icons.menu_rounded),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$greeting, ${session.displayName.split(' ').first} · '
                      '${shortDate(now)}',
                      style: AppText.body(size: 13),
                    ),
                    const SizedBox(height: 2),
                    Text(title, style: AppText.heading(w < 720 ? 24 : 30)),
                  ],
                ),
              ),
              if (WorkspaceStore.isSample)
                const Tooltip(
                  message:
                      'Fleet, trip, finance and client records are sample data. '
                      'Changes last until you sign out or reload.',
                  child: StatusPill('SAMPLE DATA', Tone.warning),
                ),
            ],
          ),
          if (previewing != null) ...[
            const SizedBox(height: 12),
            StatusPill(
              'Previewing the ${previewing!.label} workspace',
              Tone.info,
            ),
          ],
        ],
      ),
    );
  }
}

class _NoAccess extends StatelessWidget {
  const _NoAccess({required this.onSignOut});

  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BrandColors.offWhite,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Panel(
              child: Column(
                children: [
                  const Icon(
                    Icons.lock_outline_rounded,
                    size: 40,
                    color: BrandColors.royal,
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'No workspace assigned yet',
                    style: AppText.heading(22),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Your account is signed in, but it doesn\'t have access '
                    'attributes (user type and department) yet. Ask your '
                    'system administrator to set them.',
                    style: AppText.body(size: 14),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  MiniButton(
                    label: 'Sign out',
                    icon: Icons.logout_rounded,
                    onPressed: onSignOut,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
