import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/brand_colors.dart';
import '../data/workspace_models.dart';
import '../widgets/ui.dart';
import '../workspace_policy.dart';

/// D2–D5: the driver's phone app. Laid out for one-handed use.
final driverViews = <WorkspaceView>[
  WorkspaceView(
    label: 'Trip ticket',
    icon: Icons.confirmation_number_rounded,
    code: 'D2',
    builder: (context, ctx) => _Narrow(_TripTicket(ctx)),
  ),
  WorkspaceView(
    label: 'Odometer & fuel',
    icon: Icons.photo_camera_rounded,
    code: 'D3',
    builder: (context, ctx) => _Narrow(_Capture(ctx)),
  ),
  WorkspaceView(
    label: 'Trip expenses',
    icon: Icons.receipt_rounded,
    code: 'D4',
    builder: (context, ctx) => _Narrow(_Expenses(ctx)),
  ),
  WorkspaceView(
    label: 'Rest & profile',
    icon: Icons.bedtime_rounded,
    code: 'D5',
    builder: (context, ctx) => _Narrow(_Rest(ctx)),
  ),
];

class _Narrow extends StatelessWidget {
  const _Narrow(this.child);
  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 620),
      child: child,
    ),
  );
}

Trip? _currentTrip(WorkspaceContext ctx) {
  final mine = ctx.store.activeTrips.where((t) => t.driverId == ctx.driverId);
  return mine.isEmpty ? null : mine.first;
}

class _TripTicket extends StatelessWidget {
  const _TripTicket(this.ctx);
  final WorkspaceContext ctx;

  Future<void> _report(BuildContext context, Trip t) async {
    final issue = await askText(
      context,
      title: 'Report an issue',
      label: 'What happened?',
      hint: 'e.g. flat tire at km 42, gate closed',
      confirm: 'Send to dispatcher',
    );
    if (issue == null || !context.mounted) return;
    ctx.store.reportIssue(t, ctx.actor, issue);
    toast(context, 'Dispatcher notified.');
  }

  @override
  Widget build(BuildContext context) {
    final s = ctx.store;
    final t = _currentTrip(ctx);
    if (t == null) {
      return Panel(
        child: Column(
          children: [
            const Icon(
              Icons.check_circle_rounded,
              size: 44,
              color: BrandColors.leaf,
            ),
            const SizedBox(height: 12),
            Text('No active trip', style: AppText.heading(22)),
            const SizedBox(height: 6),
            Text(
              'New trip tickets appear here as soon as dispatch confirms them.',
              textAlign: TextAlign.center,
              style: AppText.body(size: 14),
            ),
          ],
        ),
      );
    }
    final r = s.request(t.requestId);
    final c = s.client(r.clientId);
    final reached = t.stage == null ? 0 : t.stage!.index + 1;
    final next = reached < Milestone.values.length
        ? Milestone.values[reached]
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Panel(
          dark: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'TRIP TICKET',
                style: AppText.micro(color: BrandColors.lime, size: 10),
              ),
              const SizedBox(height: 6),
              Text(t.ticket, style: AppText.heading(26, color: Colors.white)),
              const SizedBox(height: 14),
              _darkLine(Icons.apartment_rounded, c.name, c.plantAddress),
              _darkLine(
                Icons.science_rounded,
                '${r.category.label} · ${r.tons.toStringAsFixed(1)} t',
                r.container,
              ),
              _darkLine(
                Icons.local_shipping_rounded,
                s.truck(t.truckId).plate,
                'Helper: ${t.helper}',
              ),
              const SizedBox(height: 20),
              MilestoneStepper(
                labels: [for (final m in Milestone.values) m.short],
                reached: reached,
                dark: true,
              ),
            ],
          ),
        ),
        gap,
        if (next != null)
          SizedBox(
            height: 64,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: BrandColors.lime,
                foregroundColor: BrandColors.ink,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
                textStyle: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
              onPressed: () {
                s.advanceTrip(t, ctx.actor);
                toast(context, next.label);
              },
              icon: const Icon(Icons.arrow_forward_rounded),
              label: Text(next.label),
            ),
          ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
            foregroundColor: const Color(0xFFB42318),
            side: const BorderSide(color: Color(0xFFF2B8B5)),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          onPressed: () => _report(context, t),
          icon: const Icon(Icons.report_problem_rounded),
          label: const Text('Report an issue'),
        ),
        const SizedBox(height: 10),
        Text(
          'Trip tickets can\'t be declined from the app. Call dispatch if '
          'you can\'t take this trip.',
          textAlign: TextAlign.center,
          style: AppText.body(size: 12.5),
        ),
      ],
    );
  }

  Widget _darkLine(IconData icon, String a, String b) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: BrandColors.textOnDarkMuted),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                a,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                b,
                style: const TextStyle(
                  color: BrandColors.textOnDarkMuted,
                  fontSize: 12.5,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _Capture extends StatefulWidget {
  const _Capture(this.ctx);
  final WorkspaceContext ctx;

  @override
  State<_Capture> createState() => _CaptureState();
}

class _CaptureState extends State<_Capture> {
  static const _steps = [
    ('Start odometer photo', 'Before leaving the garage', Icons.speed_rounded),
    (
      'Pump meter photo',
      'When refueling with the PO',
      Icons.local_gas_station_rounded,
    ),
    ('Fuel receipt', 'Station receipt with PO number', Icons.receipt_rounded),
    ('End odometer photo', 'Back at the garage', Icons.flag_rounded),
  ];
  final _done = <int>{};

  @override
  Widget build(BuildContext context) {
    final t = _currentTrip(widget.ctx);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AlertBanner(
          tone: Tone.info,
          title: 'Why photos matter',
          message:
              'Finance releases diesel POs only after the start odometer '
              'photo is verified, and fuel efficiency (km/L) is computed '
              'from your odometer readings.',
        ),
        gap,
        Panel(
          title: 'Capture checklist',
          subtitle: t == null ? 'No active trip' : t.ticket,
          trailing: StatusPill(
            '${_done.length} / ${_steps.length}',
            _done.length == _steps.length ? Tone.good : Tone.neutral,
          ),
          child: Column(
            children: [
              for (var i = 0; i < _steps.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Icon(
                        _done.contains(i)
                            ? Icons.check_circle_rounded
                            : _steps[i].$3,
                        color: _done.contains(i)
                            ? BrandColors.leaf
                            : BrandColors.textMuted,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: CellText(
                          _steps[i].$1,
                          strong: true,
                          sub: _steps[i].$2,
                        ),
                      ),
                      MiniButton(
                        label: _done.contains(i) ? 'Retake' : 'Capture',
                        icon: Icons.photo_camera_rounded,
                        primary: !_done.contains(i),
                        onPressed: t == null
                            ? null
                            : () {
                                setState(() => _done.add(i));
                                toast(
                                  context,
                                  'Sample mode: marked as captured (no photo '
                                  'is stored yet).',
                                );
                              },
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Expenses extends StatelessWidget {
  const _Expenses(this.ctx);
  final WorkspaceContext ctx;

  static const _categories = [
    'Tollway (RFID)',
    'Tollway (Cash)',
    'Truck scale',
    'Parking',
    'Meals',
  ];

  Future<void> _add(BuildContext context, LtrClaim claim) async {
    final category = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Expense type'),
        children: [
          for (final c in _categories)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, c),
              child: Text(c),
            ),
        ],
      ),
    );
    if (category == null || !context.mounted) return;
    final v = await askText(
      context,
      title: category,
      label: 'Amount on receipt (₱)',
      numeric: true,
      confirm: 'Add',
    );
    final amount = double.tryParse(v?.replaceAll(',', '') ?? '');
    if (amount == null || amount <= 0 || !context.mounted) return;
    ctx.store.addExpense(claim, category, amount);
  }

  @override
  Widget build(BuildContext context) {
    final s = ctx.store;
    final claims = s.ltrClaims
        .where(
          (c) => c.driverId == ctx.driverId && c.status == LtrStatus.pending,
        )
        .toList();
    if (claims.isEmpty) {
      return const Panel(child: StatusPill('No open cash advance', Tone.good));
    }
    final c = claims.first;
    final left = c.balance;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ResponsiveGrid(
          minItemWidth: 170,
          children: [
            KpiTile(
              label: 'Cash advance',
              value: peso(c.cashAdvance),
              icon: Icons.account_balance_wallet_rounded,
            ),
            KpiTile(
              label: left >= 0 ? 'Remaining' : 'Over budget',
              value: peso(left.abs()),
              icon: Icons.savings_rounded,
              tone: left >= 0 ? Tone.good : Tone.warning,
              note: left >= 0 ? 'Return at liquidation' : 'Reimbursed to you',
            ),
          ],
        ),
        gap,
        Panel(
          title: 'Receipts · trip #${c.tripId}',
          trailing: MiniButton(
            label: 'Add',
            icon: Icons.add_rounded,
            onPressed: () => _add(context, c),
          ),
          child: Column(
            children: [
              for (final r in c.receipts)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.receipt_rounded,
                        size: 18,
                        color: BrandColors.textMuted,
                      ),
                      const SizedBox(width: 10),
                      Expanded(child: CellText(r.category)),
                      CellText(peso(r.amount), strong: true),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Rest extends StatefulWidget {
  const _Rest(this.ctx);
  final WorkspaceContext ctx;

  @override
  State<_Rest> createState() => _RestState();
}

class _RestState extends State<_Rest> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.ctx.store;
    final d = s.driver(widget.ctx.driverId);
    final history = s.trips
        .where((t) => t.driverId == d.id && t.status == TripStatus.completed)
        .toList();
    final restLeft = (8 - d.restHours).clamp(0, 8);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Panel(
          child: Row(
            children: [
              Icon(
                d.fitForDuty ? Icons.verified_rounded : Icons.bedtime_rounded,
                size: 40,
                color: d.fitForDuty
                    ? BrandColors.leaf
                    : const Color(0xFFB54708),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      d.fitForDuty ? 'Fit for duty' : 'Rest required',
                      style: AppText.heading(22),
                    ),
                    Text(
                      d.fitForDuty
                          ? 'Rested ${d.restHours.toStringAsFixed(1)} h — eligible for dispatch.'
                          : '${restLeft.toStringAsFixed(1)} h more rest before your next dispatch.',
                      style: AppText.body(size: 14),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        gap,
        ResponsiveGrid(
          minItemWidth: 170,
          children: [
            KpiTile(
              label: 'Juicy ratio',
              value: '${(d.juicyRatio * 100).round()}%',
              icon: Icons.balance_rounded,
              note: '${d.juicyTrips} of ${d.totalTrips} trips',
            ),
            KpiTile(
              label: 'License',
              value: d.licenseExpired ? 'Expired' : '${d.licenseDaysLeft} d',
              icon: Icons.badge_rounded,
              tone: d.licenseDaysLeft <= 7
                  ? Tone.critical
                  : (d.licenseDaysLeft <= 30 ? Tone.warning : Tone.good),
              note: 'Expires ${shortDate(d.licenseExpiry)}',
            ),
          ],
        ),
        gap,
        Panel(
          title: 'Trip history',
          child: history.isEmpty
              ? Text('No completed trips yet.', style: AppText.body(size: 14))
              : Column(
                  children: [
                    for (final t in history)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: CellText(
                                t.ticket,
                                strong: true,
                                sub: s
                                    .client(s.request(t.requestId).clientId)
                                    .name,
                              ),
                            ),
                            CellText(shortDate(t.dispatchedAt)),
                          ],
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}
