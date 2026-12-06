import 'package:flutter/material.dart';

import '../../../core/theme/brand_colors.dart';
import '../data/workspace_models.dart';
import '../widgets/ui.dart';
import '../workspace_policy.dart';

/// C1–C4: diesel POs, LTR liquidation, payroll and receivables.
final financeViews = <WorkspaceView>[
  WorkspaceView(
    label: 'Overview',
    icon: Icons.space_dashboard_rounded,
    code: 'C',
    builder: (context, ctx) => _Overview(ctx),
  ),
  WorkspaceView(
    label: 'Diesel PO desk',
    icon: Icons.local_gas_station_rounded,
    code: 'C1',
    builder: (context, ctx) => _PoDesk(ctx),
  ),
  WorkspaceView(
    label: 'LTR liquidation',
    icon: Icons.receipt_long_rounded,
    code: 'C2',
    builder: (context, ctx) => _Ltr(ctx),
  ),
  WorkspaceView(
    label: 'Payroll',
    icon: Icons.groups_rounded,
    code: 'C3',
    builder: (context, ctx) => _Payroll(ctx),
  ),
  WorkspaceView(
    label: 'Billing & receivables',
    icon: Icons.request_quote_rounded,
    code: 'C4',
    builder: (context, ctx) => _Billing(ctx),
  ),
];

(String, Tone) invoiceStatus(Invoice i) => switch (i.status) {
  InvoiceStatus.paid => ('Paid', Tone.good),
  InvoiceStatus.partial => ('Partial', Tone.info),
  InvoiceStatus.unpaid => ('Unpaid', Tone.neutral),
  InvoiceStatus.overdue => ('${i.daysOverdue} d overdue', Tone.critical),
};

class _Overview extends StatelessWidget {
  const _Overview(this.ctx);
  final WorkspaceContext ctx;

  @override
  Widget build(BuildContext context) {
    final s = ctx.store;
    final pos = s.fuelPos.where((p) => p.status == PoStatus.requested);
    final ltr = s.ltrClaims.where((c) => c.status == LtrStatus.pending);
    final open = s.invoices.where((i) => i.status != InvoiceStatus.paid);
    final ar = open.fold<double>(0, (a, i) => a + i.amount - i.paid);
    final overdue = open.where((i) => i.status == InvoiceStatus.overdue);
    final payroll = s.payroll.fold<double>(0, (a, p) => a + p.net);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ResponsiveGrid(
          children: [
            KpiTile(
              label: 'Diesel POs waiting',
              value: '${pos.length}',
              icon: Icons.local_gas_station_rounded,
              tone: pos.isEmpty ? Tone.good : Tone.warning,
              note: peso(pos.fold<double>(0, (a, p) => a + p.amount)),
            ),
            KpiTile(
              label: 'LTR claims to clear',
              value: '${ltr.length}',
              icon: Icons.receipt_long_rounded,
              tone: ltr.isEmpty ? Tone.good : Tone.warning,
            ),
            KpiTile(
              label: 'Open receivables',
              value: compactPeso(ar),
              icon: Icons.request_quote_rounded,
              note: '${overdue.length} overdue',
              tone: overdue.isEmpty ? null : Tone.critical,
            ),
            KpiTile(
              label: 'Payroll this period',
              value: compactPeso(payroll),
              icon: Icons.groups_rounded,
              accent: BrandColors.leaf,
              note: '${s.payroll.length} drivers',
            ),
          ],
        ),
        gap,
        for (final i in overdue) ...[
          AlertBanner(
            title: '${i.number} is ${i.daysOverdue} days overdue',
            message:
                '${s.client(i.clientId).name} · ${peso(i.amount - i.paid)} '
                'outstanding.',
          ),
          const SizedBox(height: 12),
        ],
        Panel(
          title: 'Monthly billings',
          subtitle: 'Hauling invoices issued, last 6 months',
          child: BarChart(
            values: s.monthlyRevenue,
            labels: lastMonths(s.monthlyRevenue.length),
            format: compactPeso,
          ),
        ),
      ],
    );
  }
}

class _PoDesk extends StatelessWidget {
  const _PoDesk(this.ctx);
  final WorkspaceContext ctx;

  @override
  Widget build(BuildContext context) {
    final s = ctx.store;
    final list = [...s.fuelPos]
      ..sort((a, b) => a.status.index.compareTo(b.status.index));
    return Panel(
      title: 'Diesel purchase orders',
      subtitle: 'Release a PO only after the start-odometer photo is verified',
      child: DataRows(
        columns: const [
          TableCol('Request', flex: 2),
          TableCol('Trip · truck', flex: 3),
          TableCol('Amount', flex: 2, alignEnd: true),
          TableCol('Odometer photo', flex: 2),
          TableCol('', flex: 4, alignEnd: true),
        ],
        rows: [
          for (final p in list)
            [
              CellText(
                '#${p.id}',
                strong: true,
                sub: p.poNumber ?? ago(p.requestedAt),
              ),
              CellText(
                s.trip(p.tripId).ticket,
                sub:
                    '${s.truck(s.trip(p.tripId).truckId).plate} · ${p.station}',
              ),
              CellText(
                peso(p.amount),
                strong: true,
                sub:
                    '${p.liters.toStringAsFixed(0)} L × ${peso(p.pricePerLiter, decimals: true)}',
              ),
              StatusPill(
                p.odometerPhotoOk ? 'Verified' : 'Missing',
                p.odometerPhotoOk ? Tone.good : Tone.critical,
              ),
              Align(
                alignment: Alignment.centerRight,
                child: switch (p.status) {
                  PoStatus.authorized => const StatusPill(
                    'Authorized',
                    Tone.good,
                  ),
                  PoStatus.rejected => const StatusPill(
                    'Rejected',
                    Tone.neutral,
                  ),
                  PoStatus.requested => Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.end,
                    children: [
                      MiniButton(
                        label: 'Authorize',
                        onPressed: p.odometerPhotoOk
                            ? () {
                                s.authorizePo(p, ctx.actor);
                                toast(context, 'Released ${p.poNumber}.');
                              }
                            : null,
                      ),
                      MiniButton(
                        label: 'Reject',
                        primary: false,
                        danger: true,
                        onPressed: () => s.rejectPo(p, ctx.actor),
                      ),
                    ],
                  ),
                },
              ),
            ],
        ],
      ),
    );
  }
}

class _Ltr extends StatelessWidget {
  const _Ltr(this.ctx);
  final WorkspaceContext ctx;

  @override
  Widget build(BuildContext context) {
    final s = ctx.store;
    final claims = [...s.ltrClaims]
      ..sort((a, b) => a.status.index.compareTo(b.status.index));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AlertBanner(
          tone: Tone.info,
          title: 'Balance = cash advance − validated receipts',
          message:
              'A positive balance is cash the driver returns; a negative '
              'balance is reimbursed to the driver.',
        ),
        gap,
        ResponsiveGrid(
          minItemWidth: 300,
          children: [for (final c in claims) _LtrCard(claim: c, ctx: ctx)],
        ),
      ],
    );
  }
}

class _LtrCard extends StatelessWidget {
  const _LtrCard({required this.claim, required this.ctx});
  final LtrClaim claim;
  final WorkspaceContext ctx;

  @override
  Widget build(BuildContext context) {
    final s = ctx.store;
    final c = claim;
    final bal = c.balance;
    return Panel(
      title: 'LTR #${c.id}',
      subtitle: '${s.driver(c.driverId).name} · trip #${c.tripId}',
      trailing: StatusPill(
        c.status == LtrStatus.cleared ? 'Cleared' : 'Pending',
        c.status == LtrStatus.cleared ? Tone.good : Tone.warning,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _line('Cash advance', peso(c.cashAdvance)),
          for (final r in c.receipts) _line(r.category, '− ${peso(r.amount)}'),
          const Divider(height: 20),
          _line(
            bal >= 0 ? 'Driver returns' : 'Reimburse driver',
            peso(bal.abs()),
            strong: true,
          ),
          if (c.status == LtrStatus.pending) ...[
            const SizedBox(height: 14),
            Align(
              alignment: Alignment.centerLeft,
              child: MiniButton(
                label: 'Validate & clear',
                icon: Icons.verified_rounded,
                onPressed: () {
                  s.clearLtr(c, ctx.actor);
                  toast(context, 'LTR #${c.id} cleared.');
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _line(String a, String b, {bool strong = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        Expanded(
          child: Text(
            a,
            style: TextStyle(
              color: strong ? BrandColors.ink : BrandColors.textMuted,
              fontWeight: strong ? FontWeight.w800 : FontWeight.w500,
            ),
          ),
        ),
        Text(
          b,
          style: TextStyle(
            color: BrandColors.ink,
            fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    ),
  );
}

class _Payroll extends StatelessWidget {
  const _Payroll(this.ctx);
  final WorkspaceContext ctx;

  @override
  Widget build(BuildContext context) {
    final s = ctx.store;
    final total = s.payroll.fold<double>(0, (a, p) => a + p.net);
    return Panel(
      title: 'Driver payroll · current period',
      subtitle: 'Trip pay plus hazard pay for hazardous loads',
      trailing: StatusPill('Total ${peso(total)}', Tone.info),
      child: DataRows(
        columns: const [
          TableCol('Driver', flex: 3),
          TableCol('Trips', alignEnd: true),
          TableCol('Base', flex: 2, alignEnd: true),
          TableCol('Hazard', flex: 2, alignEnd: true),
          TableCol('Deductions', flex: 2, alignEnd: true),
          TableCol('Net', flex: 2, alignEnd: true),
        ],
        rows: [
          for (final p in s.payroll)
            [
              CellText(s.driver(p.driverId).name, strong: true),
              CellText('${p.trips}'),
              CellText(peso(p.basePay)),
              CellText(peso(p.hazardPay)),
              CellText(p.deductions == 0 ? '—' : peso(p.deductions)),
              CellText(peso(p.net), strong: true),
            ],
        ],
      ),
    );
  }
}

class _Billing extends StatelessWidget {
  const _Billing(this.ctx);
  final WorkspaceContext ctx;

  Future<void> _pay(BuildContext context, Invoice i) async {
    final v = await askText(
      context,
      title: 'Record payment · ${i.number}',
      label: 'Amount received (₱)',
      hint: 'Outstanding ${peso(i.amount - i.paid)}',
      numeric: true,
      confirm: 'Record',
    );
    final amount = double.tryParse(v?.replaceAll(',', '') ?? '');
    if (amount == null || amount <= 0 || !context.mounted) return;
    ctx.store.recordPayment(i, amount, ctx.actor);
    toast(context, 'Payment recorded on ${i.number}.');
  }

  @override
  Widget build(BuildContext context) {
    final s = ctx.store;
    final open = s.invoices.where((i) => i.status != InvoiceStatus.paid);
    double bucket(bool Function(int d) test) => open
        .where((i) => test(i.daysOverdue))
        .fold<double>(0, (a, i) => a + i.amount - i.paid);
    final buckets = [
      bucket((d) => d <= 0),
      bucket((d) => d > 0 && d <= 30),
      bucket((d) => d > 30 && d <= 60),
      bucket((d) => d > 60),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Panel(
          title: 'Receivables aging',
          subtitle: 'Outstanding balance by days past due',
          child: BarChart(
            values: buckets,
            labels: const ['Current', '1–30 d', '31–60 d', '60+ d'],
            format: compactPeso,
            height: 180,
          ),
        ),
        gap,
        Panel(
          title: 'Invoices',
          child: DataRows(
            columns: const [
              TableCol('Invoice', flex: 2),
              TableCol('Client', flex: 3),
              TableCol('Amount', flex: 2, alignEnd: true),
              TableCol('Due', flex: 2),
              TableCol('Status', flex: 2),
              TableCol('', flex: 3, alignEnd: true),
            ],
            rows: [
              for (final i in s.invoices)
                [
                  CellText(i.number, strong: true, sub: i.manifestNo),
                  CellText(s.client(i.clientId).name),
                  CellText(
                    peso(i.amount),
                    sub: i.paid > 0 && i.paid < i.amount
                        ? '${peso(i.paid)} paid'
                        : null,
                  ),
                  CellText(shortDate(i.dueDate)),
                  StatusPill(invoiceStatus(i).$1, invoiceStatus(i).$2),
                  Align(
                    alignment: Alignment.centerRight,
                    child: i.status == InvoiceStatus.paid
                        ? const SizedBox.shrink()
                        : MiniButton(
                            label: 'Record payment',
                            primary: false,
                            onPressed: () => _pay(context, i),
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
