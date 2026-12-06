import 'package:flutter/material.dart';

import '../../../core/theme/brand_colors.dart';
import '../data/workspace_models.dart';
import '../data/workspace_store.dart';
import '../widgets/ui.dart';
import '../workspace_policy.dart';

/// B1–B6: live operations, Balasa dispatch, fleet, drivers, fuel audit.
final operationsViews = <WorkspaceView>[
  WorkspaceView(
    label: 'Command center',
    icon: Icons.space_dashboard_rounded,
    code: 'B1',
    builder: (context, ctx) => _Command(ctx),
  ),
  WorkspaceView(
    label: 'Balasa dispatch',
    icon: Icons.balance_rounded,
    code: 'B2',
    builder: (context, ctx) => _Dispatch(ctx),
  ),
  WorkspaceView(
    label: 'Fleet & maintenance',
    icon: Icons.local_shipping_rounded,
    code: 'B3·B4',
    builder: (context, ctx) => _Fleet(ctx),
  ),
  WorkspaceView(
    label: 'Drivers',
    icon: Icons.badge_rounded,
    code: 'B5',
    builder: (context, ctx) => _Drivers(ctx),
  ),
  WorkspaceView(
    label: 'Fuel audit',
    icon: Icons.local_gas_station_rounded,
    code: 'B6',
    builder: (context, ctx) => _FuelAudit(ctx),
  ),
];

Tone tripTone(TripStatus s) => switch (s) {
  TripStatus.completed => Tone.good,
  TripStatus.flagged => Tone.critical,
  TripStatus.confirmed => Tone.neutral,
  _ => Tone.info,
};

String tripLabel(TripStatus s) => switch (s) {
  TripStatus.confirmed => 'Confirmed',
  TripStatus.enRoute => 'En route',
  TripStatus.atClient => 'At client',
  TripStatus.unloading => 'Unloading',
  TripStatus.completed => 'Completed',
  TripStatus.flagged => 'Flagged',
};

(String, Tone) truckStatus(TruckStatus s) => switch (s) {
  TruckStatus.available => ('Available', Tone.good),
  TruckStatus.onTrip => ('On trip', Tone.info),
  TruckStatus.underMaintenance => ('In garage', Tone.warning),
  TruckStatus.outOfService => ('Out of service', Tone.critical),
};

(String, Tone) driverStatus(DriverStatus s) => switch (s) {
  DriverStatus.available => ('Available', Tone.good),
  DriverStatus.onTrip => ('On trip', Tone.info),
  DriverStatus.restMandatory => ('Mandatory rest', Tone.warning),
  DriverStatus.suspended => ('Locked out', Tone.critical),
};

class _Command extends StatelessWidget {
  const _Command(this.ctx);
  final WorkspaceContext ctx;

  @override
  Widget build(BuildContext context) {
    final s = ctx.store;
    final onTrip = s.trucks.where((t) => t.status == TruckStatus.onTrip).length;
    final garage = s.trucks
        .where((t) => t.status == TruckStatus.underMaintenance)
        .length;
    final onDuty = s.drivers
        .where((d) => d.status == DriverStatus.onTrip)
        .length;
    final resting = s.drivers
        .where((d) => d.status == DriverStatus.restMandatory)
        .length;
    final pos = s.fuelPos.where((p) => p.status == PoStatus.requested).toList();
    final flags = s.fuelRedFlags;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ResponsiveGrid(
          children: [
            KpiTile(
              label: 'Trucks on the road',
              value: '$onTrip / ${s.trucks.length}',
              icon: Icons.local_shipping_rounded,
              note: '$garage in garage',
            ),
            KpiTile(
              label: 'Drivers on duty',
              value: '$onDuty',
              icon: Icons.badge_rounded,
              note: '$resting on mandatory rest',
              accent: BrandColors.leaf,
            ),
            KpiTile(
              label: 'Requests to dispatch',
              value: '${s.pendingRequests.length}',
              icon: Icons.inbox_rounded,
              tone: s.pendingRequests.isEmpty ? Tone.good : Tone.warning,
              note: s.pendingRequests.isEmpty
                  ? 'All scheduled'
                  : 'Awaiting Balasa',
            ),
            KpiTile(
              label: 'Fuel red flags',
              value: '${flags.length}',
              icon: Icons.local_gas_station_rounded,
              tone: flags.isEmpty ? Tone.good : Tone.critical,
              note: '≤ 2.5 km/L',
            ),
          ],
        ),
        gap,
        for (final t in flags) ...[
          AlertBanner(
            title: 'Fuel red flag · ${t.ticket}',
            message:
                '${s.truck(t.truckId).plate} · ${s.driver(t.driverId).name} '
                'recorded ${t.kml.toStringAsFixed(2)} km/L '
                '(${t.kmTravelled} km on ${t.litersPumped.toStringAsFixed(0)} L). '
                'Audit before the next PO.',
          ),
          const SizedBox(height: 12),
        ],
        SplitRow(
          left: Panel(
            title: 'Live schedule',
            subtitle: '${s.activeTrips.length} trips in progress',
            child: DataRows(
              columns: const [
                TableCol('Trip', flex: 2),
                TableCol('Client', flex: 3),
                TableCol('Truck · driver', flex: 3),
                TableCol('Status', flex: 2),
              ],
              rows: [
                for (final t in s.activeTrips)
                  [
                    CellText(
                      t.ticket,
                      strong: true,
                      sub: t.eta == null ? null : 'ETA ${clock(t.eta!)}',
                    ),
                    CellText(
                      s.client(s.request(t.requestId).clientId).name,
                      sub: s.request(t.requestId).category.label,
                    ),
                    CellText(
                      s.truck(t.truckId).plate,
                      sub: s.driver(t.driverId).name,
                    ),
                    StatusPill(tripLabel(t.status), tripTone(t.status)),
                  ],
              ],
              empty: 'No trips on the road.',
            ),
          ),
          right: Panel(
            title: 'Diesel POs waiting',
            subtitle: 'Quick-authorize from the field',
            child: pos.isEmpty
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: StatusPill('Nothing waiting', Tone.good),
                  )
                : Column(
                    children: [for (final p in pos) _PoTile(po: p, ctx: ctx)],
                  ),
          ),
        ),
      ],
    );
  }
}

class _PoTile extends StatelessWidget {
  const _PoTile({required this.po, required this.ctx});
  final FuelPo po;
  final WorkspaceContext ctx;

  @override
  Widget build(BuildContext context) {
    final s = ctx.store;
    final trip = s.trip(po.tripId);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: CellText(
              '${po.liters.toStringAsFixed(0)} L · ${peso(po.amount)}',
              strong: true,
              sub:
                  '${s.truck(trip.truckId).plate} · ${po.station} · ${ago(po.requestedAt)}'
                  '${po.odometerPhotoOk ? '' : ' · odometer photo missing'}',
            ),
          ),
          const SizedBox(width: 8),
          MiniButton(
            label: 'Authorize',
            icon: Icons.check_rounded,
            onPressed: po.odometerPhotoOk
                ? () {
                    s.authorizePo(po, ctx.actor);
                    toast(context, 'Released ${po.poNumber} to the driver.');
                  }
                : null,
          ),
        ],
      ),
    );
  }
}

class _Dispatch extends StatelessWidget {
  const _Dispatch(this.ctx);
  final WorkspaceContext ctx;

  @override
  Widget build(BuildContext context) {
    final s = ctx.store;
    final pending = s.pendingRequests;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AlertBanner(
          tone: Tone.info,
          title: 'How Balasa picks a driver',
          message:
              'Only drivers with 8+ hours of rest and a valid license are '
              'considered. Juicy (short, lucrative) routes go to the driver '
              'furthest below a fair share; hard long-hauls to the one '
              'furthest above it. Overrides need a reason and are audited.',
        ),
        gap,
        if (pending.isEmpty)
          const Panel(
            child: StatusPill('All requests are scheduled', Tone.good),
          ),
        for (final r in pending) ...[_RequestCard(request: r, ctx: ctx), gap],
      ],
    );
  }
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({required this.request, required this.ctx});
  final HaulRequest request;
  final WorkspaceContext ctx;

  Future<void> _override(BuildContext context, WorkspaceStore s) async {
    final fit = s.drivers
        .where((d) => d.fitForDuty && d.status == DriverStatus.available)
        .toList();
    final picked = await showDialog<Driver>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Assign a different driver'),
        children: [
          for (final d in fit)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, d),
              child: Text(
                '${d.name} · ${(d.juicyRatio * 100).round()}% juicy · '
                'rested ${d.restHours.toStringAsFixed(1)} h',
              ),
            ),
        ],
      ),
    );
    if (picked == null || !context.mounted) return;
    final reason = await askText(
      context,
      title: 'Reason for override',
      label: 'Why this driver?',
      hint: 'e.g. familiar with plant gate protocol',
      confirm: 'Override & dispatch',
    );
    if (reason == null || !context.mounted) return;
    s.confirmDispatch(
      request,
      picked,
      supervisor: ctx.actor,
      overrideReason: reason,
    );
    toast(context, 'Dispatched ${picked.name} (override logged).');
  }

  @override
  Widget build(BuildContext context) {
    final s = ctx.store;
    final client = s.client(request.clientId);
    final rec = s.recommend(request);
    return Panel(
      title: 'Request #${request.id} · ${client.name}',
      subtitle:
          '${request.category.label} · ${request.tons.toStringAsFixed(1)} t in '
          '${request.container} · ${shortDate(request.pickupDate)} ${request.window}',
      trailing: StatusPill(
        request.route.label,
        request.route == RouteClass.hardLongHaul ? Tone.warning : Tone.info,
      ),
      child: rec == null
          ? const AlertBanner(
              tone: Tone.warning,
              title: 'No rested driver available',
              message: 'Every driver is on a trip, resting or locked out.',
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: BrandColors.offWhite,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE3E8EF)),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.auto_awesome_rounded,
                        color: BrandColors.leaf,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: CellText(
                          'Recommended: ${rec.driver.name} (${rec.driver.code})',
                          strong: true,
                          sub: rec.reason,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    MiniButton(
                      label: 'Confirm & dispatch',
                      icon: Icons.send_rounded,
                      onPressed: () {
                        s.confirmDispatch(
                          request,
                          rec.driver,
                          supervisor: ctx.actor,
                        );
                        toast(
                          context,
                          'Trip ticket issued to ${rec.driver.name}.',
                        );
                      },
                    ),
                    MiniButton(
                      label: 'Override',
                      icon: Icons.alt_route_rounded,
                      primary: false,
                      onPressed: () => _override(context, s),
                    ),
                  ],
                ),
              ],
            ),
    );
  }
}

class _Fleet extends StatelessWidget {
  const _Fleet(this.ctx);
  final WorkspaceContext ctx;

  @override
  Widget build(BuildContext context) {
    final s = ctx.store;
    final due = s.trucks.where((t) => t.kmToPms <= 1000).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final t in due) ...[
          AlertBanner(
            tone: t.kmToPms < 0 ? Tone.critical : Tone.warning,
            title: t.kmToPms < 0
                ? 'PMS overdue · ${t.plate}'
                : 'PMS due soon · ${t.plate}',
            message: t.kmToPms < 0
                ? '${-t.kmToPms} km past the scheduled service.'
                : '${t.kmToPms} km left before the scheduled service.',
          ),
          const SizedBox(height: 12),
        ],
        Panel(
          title: 'Fleet',
          subtitle: '${s.trucks.length} trucks',
          child: DataRows(
            columns: const [
              TableCol('Plate', flex: 2),
              TableCol('Body', flex: 2),
              TableCol('Odometer', flex: 2, alignEnd: true),
              TableCol('Next PMS', flex: 2, alignEnd: true),
              TableCol('Status', flex: 2),
            ],
            rows: [
              for (final t in s.trucks)
                [
                  CellText(t.plate, strong: true),
                  CellText(
                    t.bodyType,
                    sub:
                        '${t.capacityTons.toStringAsFixed(0)} t · '
                        'baseline ${t.baselineKml} km/L',
                  ),
                  CellText('${_km(t.odometer)} km'),
                  CellText(
                    t.kmToPms < 0 ? 'Overdue' : 'in ${_km(t.kmToPms)} km',
                    strong: t.kmToPms <= 1000,
                  ),
                  StatusPill(
                    truckStatus(t.status).$1,
                    truckStatus(t.status).$2,
                  ),
                ],
            ],
          ),
        ),
        gap,
        Panel(
          title: 'Maintenance log',
          child: DataRows(
            columns: const [
              TableCol('Truck', flex: 2),
              TableCol('Work', flex: 3),
              TableCol('Date', flex: 2),
              TableCol('Cost', flex: 2, alignEnd: true),
            ],
            rows: [
              for (final m in s.maintenance)
                [
                  CellText(s.truck(m.truckId).plate, strong: true),
                  CellText(m.type),
                  CellText(shortDate(m.date)),
                  CellText(peso(m.cost)),
                ],
            ],
          ),
        ),
      ],
    );
  }
}

String _km(int v) {
  final s = v.abs().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}

class _Drivers extends StatelessWidget {
  const _Drivers(this.ctx);
  final WorkspaceContext ctx;

  @override
  Widget build(BuildContext context) {
    final s = ctx.store;
    final expiring = s.drivers.where((d) => d.licenseDaysLeft <= 30).toList()
      ..sort((a, b) => a.licenseDaysLeft.compareTo(b.licenseDaysLeft));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final d in expiring) ...[
          AlertBanner(
            tone: d.licenseDaysLeft <= 7 ? Tone.critical : Tone.warning,
            title: d.licenseExpired
                ? 'License expired · ${d.name}'
                : 'License expires in ${d.licenseDaysLeft} days · ${d.name}',
            message: d.licenseExpired
                ? 'Locked out of dispatch until a renewed license is on file.'
                : 'Renew before ${shortDate(d.licenseExpiry)} or the account '
                      'is locked out of dispatch.',
          ),
          const SizedBox(height: 12),
        ],
        Panel(
          title: 'Driver roster',
          subtitle: 'Rest, license and route balance',
          child: DataRows(
            columns: const [
              TableCol('Driver', flex: 3),
              TableCol('Juicy ratio', flex: 2, alignEnd: true),
              TableCol('Rest', flex: 2, alignEnd: true),
              TableCol('License', flex: 2),
              TableCol('Status', flex: 2),
            ],
            rows: [
              for (final d in s.drivers)
                [
                  CellText(
                    d.name,
                    strong: true,
                    sub: '${d.code} · ${d.daysPerWeek}×/week',
                  ),
                  CellText(
                    '${(d.juicyRatio * 100).round()}%',
                    sub: '${d.juicyTrips} of ${d.totalTrips} trips',
                  ),
                  CellText(
                    '${d.restHours.toStringAsFixed(1)} h',
                    strong: d.restHours < 8,
                    sub: d.restHours < 8 ? 'Below 8 h' : null,
                  ),
                  CellText(
                    d.licenseExpired ? 'Expired' : shortDate(d.licenseExpiry),
                    sub: d.licenseExpired
                        ? null
                        : '${d.licenseDaysLeft} days left',
                  ),
                  StatusPill(
                    driverStatus(d.status).$1,
                    driverStatus(d.status).$2,
                  ),
                ],
            ],
          ),
        ),
      ],
    );
  }
}

class _FuelAudit extends StatelessWidget {
  const _FuelAudit(this.ctx);
  final WorkspaceContext ctx;

  @override
  Widget build(BuildContext context) {
    final s = ctx.store;
    final measured = s.trips.where((t) => t.litersPumped > 0).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Panel(
          title: 'Fuel efficiency by trip',
          subtitle: 'km/L = (end odometer − start odometer) ÷ liters pumped',
          child: BarChart(
            values: [for (final t in measured) t.kml],
            labels: [for (final t in measured) '#${t.id}'],
            format: (v) => '${v.toStringAsFixed(2)} km/L',
            threshold: 2.5,
            thresholdLabel: '2.5 limit',
            highlightBelow: 2.5,
          ),
        ),
        gap,
        Panel(
          title: 'Trip fuel records',
          child: DataRows(
            columns: const [
              TableCol('Trip', flex: 2),
              TableCol('Truck', flex: 2),
              TableCol('Distance', flex: 2, alignEnd: true),
              TableCol('Liters', flex: 2, alignEnd: true),
              TableCol('km/L', flex: 2),
            ],
            rows: [
              for (final t in measured)
                [
                  CellText(t.ticket, strong: true),
                  CellText(
                    s.truck(t.truckId).plate,
                    sub: 'baseline ${s.truck(t.truckId).baselineKml} km/L',
                  ),
                  CellText('${t.kmTravelled} km'),
                  CellText('${t.litersPumped.toStringAsFixed(0)} L'),
                  StatusPill(
                    t.kml.toStringAsFixed(2),
                    t.fuelRedFlag ? Tone.critical : Tone.good,
                  ),
                ],
            ],
          ),
        ),
      ],
    );
  }
}
