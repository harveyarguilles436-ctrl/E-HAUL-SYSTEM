import 'package:flutter/material.dart';

import '../../../core/theme/brand_colors.dart';
import '../data/workspace_models.dart';
import '../widgets/ui.dart';
import '../workspace_policy.dart';

/// A1–A4: system administration, security monitoring and reports.
final superAdminViews = <WorkspaceView>[
  WorkspaceView(
    label: 'Overview',
    icon: Icons.space_dashboard_rounded,
    code: 'A1',
    builder: (context, ctx) => _Overview(ctx),
  ),
  WorkspaceView(
    label: 'Accounts & access',
    icon: Icons.manage_accounts_rounded,
    code: 'A2',
    builder: (context, ctx) => _Accounts(ctx),
  ),
  WorkspaceView(
    label: 'Audit log',
    icon: Icons.policy_rounded,
    code: 'A3',
    builder: (context, ctx) => _AuditLog(ctx),
  ),
  WorkspaceView(
    label: 'Reports',
    icon: Icons.insights_rounded,
    code: 'A4',
    builder: (context, ctx) => _Reports(ctx),
  ),
];

class _Overview extends StatelessWidget {
  const _Overview(this.ctx);
  final WorkspaceContext ctx;

  @override
  Widget build(BuildContext context) {
    final s = ctx.store;
    final active = s.staff.where((a) => a.active).length;
    final alerts = s.audit.where((e) => e.kind == AuditKind.alert).toList();
    final overrides = s.audit.where((e) => e.kind == AuditKind.override).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ResponsiveGrid(
          children: [
            KpiTile(
              label: 'Active accounts',
              value: '$active / ${s.staff.length}',
              icon: Icons.people_alt_rounded,
              note: '${s.staff.length - active} deactivated',
            ),
            KpiTile(
              label: 'Security alerts (24 h)',
              value: '${alerts.length}',
              icon: Icons.shield_rounded,
              tone: alerts.isEmpty ? Tone.good : Tone.critical,
              note: alerts.isEmpty ? 'All clear' : 'Needs review',
            ),
            KpiTile(
              label: 'Dispatch overrides',
              value: '$overrides',
              icon: Icons.alt_route_rounded,
              tone: overrides == 0 ? Tone.good : Tone.warning,
              note: 'Balasa recommendation bypassed',
            ),
            KpiTile(
              label: 'Revenue this month',
              value: compactPeso(s.monthlyRevenue.last),
              icon: Icons.payments_rounded,
              accent: BrandColors.leaf,
              note: '${s.monthlyTons.last.toStringAsFixed(0)} t hauled',
            ),
          ],
        ),
        gap,
        for (final a in alerts.take(2)) ...[
          AlertBanner(
            title: 'System alert · ${ago(a.at)}',
            message: a.ip == '—' ? a.detail : '${a.detail} (IP ${a.ip})',
          ),
          const SizedBox(height: 12),
        ],
        SplitRow(
          left: Panel(
            title: 'Monthly revenue',
            subtitle: 'Hauling invoices issued, last 6 months',
            child: BarChart(
              values: s.monthlyRevenue,
              labels: lastMonths(s.monthlyRevenue.length),
              format: compactPeso,
            ),
          ),
          right: Panel(
            title: 'Recent activity',
            child: Column(
              children: [
                for (final e in s.audit.take(6)) _AuditTile(e, dense: true),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Accounts extends StatelessWidget {
  const _Accounts(this.ctx);
  final WorkspaceContext ctx;

  @override
  Widget build(BuildContext context) {
    final s = ctx.store;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AlertBanner(
          tone: Tone.info,
          title: 'Access follows attributes, not roles',
          message:
              'Each account\'s user type, department and designation decide '
              'which workspace and records it can reach. For now they are '
              'set in lib/features/auth/data/demo_accounts.dart.',
        ),
        gap,
        Panel(
          title: 'Accounts',
          subtitle: '${s.staff.length} accounts',
          child: DataRows(
            columns: const [
              TableCol('Name', flex: 3),
              TableCol('Attributes', flex: 3),
              TableCol('Last sign-in', flex: 2),
              TableCol('Status', flex: 2),
              TableCol('', flex: 2, alignEnd: true),
            ],
            rows: [
              for (final a in s.staff)
                [
                  CellText(a.name, strong: true, sub: a.employeeId),
                  CellText(
                    '${a.userType} · ${a.department}',
                    sub: a.designation,
                  ),
                  CellText(a.lastLogin == null ? 'Never' : ago(a.lastLogin!)),
                  StatusPill(
                    a.active ? 'Active' : 'Deactivated',
                    a.active ? Tone.good : Tone.neutral,
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: a.department == 'administration'
                        ? const SizedBox.shrink()
                        : MiniButton(
                            label: a.active ? 'Deactivate' : 'Activate',
                            primary: !a.active,
                            danger: a.active,
                            onPressed: () {
                              s.setStaffActive(a, !a.active, ctx.actor);
                              toast(
                                context,
                                '${a.name} ${a.active ? 'activated' : 'deactivated'}.',
                              );
                            },
                          ),
                  ),
                ],
            ],
          ),
        ),
      ],
    );
  }
}

class _AuditLog extends StatefulWidget {
  const _AuditLog(this.ctx);
  final WorkspaceContext ctx;

  @override
  State<_AuditLog> createState() => _AuditLogState();
}

class _AuditLogState extends State<_AuditLog> {
  AuditKind? _filter;

  @override
  Widget build(BuildContext context) {
    final events = widget.ctx.store.audit
        .where((e) => _filter == null || e.kind == _filter)
        .toList();
    return Panel(
      title: 'Audit log',
      subtitle: 'Every sign-in, change, approval and override',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                label: const Text('All'),
                selected: _filter == null,
                onSelected: (_) => setState(() => _filter = null),
              ),
              for (final k in AuditKind.values)
                ChoiceChip(
                  label: Text(_kindLabel(k)),
                  selected: _filter == k,
                  onSelected: (_) => setState(() => _filter = k),
                ),
            ],
          ),
          const SizedBox(height: 14),
          if (events.isEmpty)
            Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                'No events of this kind.',
                style: TextStyle(color: BrandColors.textMuted),
              ),
            ),
          for (final e in events) _AuditTile(e),
        ],
      ),
    );
  }
}

String _kindLabel(AuditKind k) => switch (k) {
  AuditKind.login => 'Sign-in',
  AuditKind.logout => 'Sign-out',
  AuditKind.create => 'Created',
  AuditKind.update => 'Updated',
  AuditKind.delete => 'Deleted',
  AuditKind.override => 'Override',
  AuditKind.approval => 'Approval',
  AuditKind.alert => 'Alert',
};

Tone _kindTone(AuditKind k) => switch (k) {
  AuditKind.alert => Tone.critical,
  AuditKind.override => Tone.warning,
  AuditKind.approval => Tone.good,
  AuditKind.delete => Tone.critical,
  _ => Tone.info,
};

class _AuditTile extends StatelessWidget {
  const _AuditTile(this.e, {this.dense = false});
  final AuditEvent e;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final tone = _kindTone(e.kind);
    return Padding(
      padding: EdgeInsets.symmetric(vertical: dense ? 7 : 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: tone.bg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(tone.icon, size: 17, color: tone.fg),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  e.detail,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                    color: BrandColors.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  dense
                      ? '${_kindLabel(e.kind)} · ${ago(e.at)}'
                      : '${_kindLabel(e.kind)} · ${e.actor} · ${ago(e.at)} · IP ${e.ip}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: BrandColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Reports extends StatelessWidget {
  const _Reports(this.ctx);
  final WorkspaceContext ctx;

  @override
  Widget build(BuildContext context) {
    final s = ctx.store;
    final months = lastMonths(s.monthlyRevenue.length);
    final measured = s.trips.where((t) => t.litersPumped > 0).toList();
    final totalRev = s.monthlyRevenue.fold<double>(0, (a, b) => a + b);
    final totalTons = s.monthlyTons.fold<double>(0, (a, b) => a + b);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ResponsiveGrid(
          children: [
            KpiTile(
              label: '6-month revenue',
              value: compactPeso(totalRev),
              icon: Icons.payments_rounded,
            ),
            KpiTile(
              label: '6-month tonnage',
              value: '${totalTons.toStringAsFixed(0)} t',
              icon: Icons.scale_rounded,
              accent: BrandColors.leaf,
            ),
            KpiTile(
              label: 'Revenue per ton',
              value: peso(totalRev / totalTons),
              icon: Icons.calculate_rounded,
            ),
          ],
        ),
        gap,
        SplitRow(
          leftFlex: 1,
          rightFlex: 1,
          left: Panel(
            title: 'Revenue by month',
            child: BarChart(
              values: s.monthlyRevenue,
              labels: months,
              format: compactPeso,
            ),
          ),
          right: Panel(
            title: 'Hazardous tonnage by month',
            child: BarChart(
              values: s.monthlyTons,
              labels: months,
              format: (v) => '${v.toStringAsFixed(0)} t',
              color: BrandColors.leaf,
            ),
          ),
        ),
        gap,
        Panel(
          title: 'Fuel efficiency by trip',
          subtitle: 'km per liter · red flag at 2.5 km/L or lower',
          child: BarChart(
            values: [for (final t in measured) t.kml],
            labels: [for (final t in measured) '#${t.id}'],
            format: (v) => '${v.toStringAsFixed(2)} km/L',
            threshold: 2.5,
            thresholdLabel: '2.5 limit',
            highlightBelow: 2.5,
          ),
        ),
      ],
    );
  }
}
