import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/brand_colors.dart';
import '../data/workspace_models.dart';
import '../widgets/ui.dart';
import '../workspace_policy.dart';
import 'finance_dashboard.dart' show invoiceStatus;

/// E1–E4: the generator's (client company's) portal.
final clientViews = <WorkspaceView>[
  WorkspaceView(
    label: 'Overview',
    icon: Icons.space_dashboard_rounded,
    code: 'E',
    builder: (context, ctx) => _Overview(ctx),
  ),
  WorkspaceView(
    label: 'Request a haul',
    icon: Icons.add_box_rounded,
    code: 'E2',
    builder: (context, ctx) => _RequestForm(ctx),
  ),
  WorkspaceView(
    label: 'Track pickups',
    icon: Icons.near_me_rounded,
    code: 'E3',
    builder: (context, ctx) => _Tracking(ctx),
  ),
  WorkspaceView(
    label: 'Manifest vault',
    icon: Icons.folder_copy_rounded,
    code: 'E4',
    builder: (context, ctx) => _Vault(ctx),
  ),
  WorkspaceView(
    label: 'Company profile',
    icon: Icons.apartment_rounded,
    code: 'E1',
    builder: (context, ctx) => _Profile(ctx),
  ),
];

(String, Tone) bookingStatus(BookingStatus s) => switch (s) {
  BookingStatus.pendingReview => ('Under review', Tone.warning),
  BookingStatus.scheduled => ('Scheduled', Tone.info),
  BookingStatus.completed => ('Completed', Tone.good),
  BookingStatus.cancelled => ('Cancelled', Tone.neutral),
};

class _Overview extends StatelessWidget {
  const _Overview(this.ctx);
  final WorkspaceContext ctx;

  @override
  Widget build(BuildContext context) {
    final s = ctx.store;
    final id = ctx.clientId;
    final reqs = s.requests.where((r) => r.clientId == id).toList()
      ..sort((a, b) => b.pickupDate.compareTo(a.pickupDate));
    final manifests = s.manifests.where((m) => m.clientId == id).toList();
    final invoices = s.invoices.where((i) => i.clientId == id).toList();
    final due = invoices
        .where((i) => i.status != InvoiceStatus.paid)
        .fold<double>(0, (a, i) => a + i.amount - i.paid);
    final tons = manifests.fold<double>(0, (a, m) => a + m.tons);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ResponsiveGrid(
          children: [
            KpiTile(
              label: 'Upcoming pickups',
              value:
                  '${reqs.where((r) => r.status == BookingStatus.scheduled || r.status == BookingStatus.pendingReview).length}',
              icon: Icons.event_rounded,
            ),
            KpiTile(
              label: 'Waste hauled',
              value: '${tons.toStringAsFixed(1)} t',
              icon: Icons.scale_rounded,
              accent: BrandColors.leaf,
              note: '${manifests.length} manifests',
            ),
            KpiTile(
              label: 'Balance due',
              value: peso(due),
              icon: Icons.request_quote_rounded,
              tone: due == 0 ? Tone.good : null,
            ),
          ],
        ),
        gap,
        SplitRow(
          left: Panel(
            title: 'Your requests',
            child: DataRows(
              columns: const [
                TableCol('Request', flex: 2),
                TableCol('Waste', flex: 3),
                TableCol('Pickup', flex: 2),
                TableCol('Status', flex: 2),
              ],
              rows: [
                for (final r in reqs)
                  [
                    CellText('#${r.id}', strong: true),
                    CellText(
                      r.category.label,
                      sub: '${r.tons.toStringAsFixed(1)} t · ${r.container}',
                    ),
                    CellText(shortDate(r.pickupDate), sub: r.window),
                    StatusPill(
                      bookingStatus(r.status).$1,
                      bookingStatus(r.status).$2,
                    ),
                  ],
              ],
            ),
          ),
          right: Panel(
            title: 'Invoices',
            child: Column(
              children: [
                for (final i in invoices)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Row(
                      children: [
                        Expanded(
                          child: CellText(
                            i.number,
                            strong: true,
                            sub:
                                '${peso(i.amount)} · due ${shortDate(i.dueDate)}',
                          ),
                        ),
                        StatusPill(invoiceStatus(i).$1, invoiceStatus(i).$2),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _RequestForm extends StatefulWidget {
  const _RequestForm(this.ctx);
  final WorkspaceContext ctx;

  @override
  State<_RequestForm> createState() => _RequestFormState();
}

class _RequestFormState extends State<_RequestForm> {
  final _form = GlobalKey<FormState>();
  final _tons = TextEditingController();
  WasteCategory _category = WasteCategory.hazardous;
  String _container = 'Drums';
  String _window = '08:00–11:00';
  DateTime _date = DateTime.now().add(const Duration(days: 2));
  HaulRequest? _submitted;

  static const _containers = [
    'Drums',
    'IBC',
    'Bulk / loose',
    'Dump bins',
    'Sacks',
  ];
  static const _windows = ['06:00–09:00', '08:00–11:00', '13:00–16:00'];

  @override
  void dispose() {
    _tons.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: now.add(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 90)),
    );
    if (d != null) setState(() => _date = d);
  }

  void _submit() {
    if (!_form.currentState!.validate()) return;
    final r = widget.ctx.store.submitRequest(
      clientId: widget.ctx.clientId,
      category: _category,
      container: _container,
      tons: double.parse(_tons.text.trim()),
      pickupDate: _date,
      window: _window,
      actor: widget.ctx.actor,
    );
    setState(() {
      _submitted = r;
      _tons.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final done = _submitted;
    return Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (done != null) ...[
              AlertBanner(
                tone: Tone.good,
                title: 'Request #${done.id} sent',
                message:
                    'Dispatch will review it and assign a truck. Track it under '
                    '"Track pickups".',
              ),
              gap,
            ],
            Panel(
              title: 'Request a haul',
              subtitle: 'Hazardous waste pickup from your plant',
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DropdownButtonFormField<WasteCategory>(
                      isExpanded: true,
                      initialValue: _category,
                      decoration: const InputDecoration(
                        labelText: 'Waste category',
                      ),
                      items: [
                        for (final c in WasteCategory.values)
                          DropdownMenuItem(value: c, child: Text(c.label)),
                      ],
                      onChanged: (v) => setState(() => _category = v!),
                    ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: _container,
                      decoration: const InputDecoration(labelText: 'Container'),
                      items: [
                        for (final c in _containers)
                          DropdownMenuItem(value: c, child: Text(c)),
                      ],
                      onChanged: (v) => setState(() => _container = v!),
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _tons,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Estimated weight (tons)',
                      ),
                      validator: (v) {
                        final t = double.tryParse(v?.trim() ?? '');
                        if (t == null || t <= 0) {
                          return 'Enter the weight in tons.';
                        }
                        if (t > 12) {
                          return 'Max 12 t per truck — split the request.';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(52),
                            ),
                            onPressed: _pickDate,
                            icon: const Icon(Icons.event_rounded),
                            label: Text('Pickup ${shortDate(_date)}'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            isExpanded: true,
                            initialValue: _window,
                            decoration: const InputDecoration(
                              labelText: 'Window',
                            ),
                            items: [
                              for (final w in _windows)
                                DropdownMenuItem(value: w, child: Text(w)),
                            ],
                            onChanged: (v) => setState(() => _window = v!),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: MiniButton(
                        label: 'Submit request',
                        icon: Icons.send_rounded,
                        onPressed: _submit,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Tracking extends StatelessWidget {
  const _Tracking(this.ctx);
  final WorkspaceContext ctx;

  @override
  Widget build(BuildContext context) {
    final s = ctx.store;
    final trips = s.activeTrips
        .where((t) => s.request(t.requestId).clientId == ctx.clientId)
        .toList();
    final pending = s.requests
        .where(
          (r) =>
              r.clientId == ctx.clientId &&
              r.status == BookingStatus.pendingReview,
        )
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (trips.isEmpty)
          Panel(
            child: Text(
              'No truck is on the way right now.',
              style: AppText.body(size: 14),
            ),
          ),
        for (final t in trips) ...[
          Panel(
            title: 'Request #${t.requestId} · ${t.ticket}',
            subtitle: t.eta == null ? null : 'ETA ${clock(t.eta!)}',
            trailing: StatusPill(s.truck(t.truckId).plate, Tone.info),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                MilestoneStepper(
                  labels: [for (final m in Milestone.values) m.short],
                  reached: t.stage == null ? 0 : t.stage!.index + 1,
                ),
                const SizedBox(height: 16),
                CellText(
                  'Driver: ${s.driver(t.driverId).name}',
                  sub:
                      'Helper: ${t.helper} · dispatched ${clock(t.dispatchedAt)}',
                ),
              ],
            ),
          ),
          gap,
        ],
        if (pending.isNotEmpty)
          Panel(
            title: 'Waiting for dispatch',
            child: Column(
              children: [
                for (final r in pending)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: CellText(
                            'Request #${r.id} · ${r.category.label}',
                            strong: true,
                            sub: '${shortDate(r.pickupDate)} ${r.window}',
                          ),
                        ),
                        const StatusPill('Under review', Tone.warning),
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

class _Vault extends StatefulWidget {
  const _Vault(this.ctx);
  final WorkspaceContext ctx;

  @override
  State<_Vault> createState() => _VaultState();
}

class _VaultState extends State<_Vault> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = _q.toLowerCase();
    final list = widget.ctx.store.manifests
        .where((m) => m.clientId == widget.ctx.clientId)
        .where(
          (m) =>
              q.isEmpty ||
              m.number.toLowerCase().contains(q) ||
              m.category.label.toLowerCase().contains(q),
        )
        .toList();
    return Panel(
      title: 'Manifest vault',
      subtitle: 'Hazardous waste manifests and certificates of treatment',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search_rounded),
              hintText: 'Search manifest number or waste type',
            ),
            onChanged: (v) => setState(() => _q = v.trim()),
          ),
          const SizedBox(height: 14),
          DataRows(
            empty: 'No manifests match.',
            columns: const [
              TableCol('Manifest', flex: 3),
              TableCol('Waste', flex: 3),
              TableCol('Date', flex: 2),
              TableCol('Certificate', flex: 2),
            ],
            rows: [
              for (final m in list)
                [
                  CellText(m.number, strong: true),
                  CellText(
                    m.category.label,
                    sub: '${m.tons.toStringAsFixed(1)} t',
                  ),
                  CellText(shortDate(m.date)),
                  StatusPill(
                    m.hasCertificate ? 'Issued' : 'Processing',
                    m.hasCertificate ? Tone.good : Tone.warning,
                  ),
                ],
            ],
          ),
        ],
      ),
    );
  }
}

class _Profile extends StatelessWidget {
  const _Profile(this.ctx);
  final WorkspaceContext ctx;

  @override
  Widget build(BuildContext context) {
    final c = ctx.store.client(ctx.clientId);
    Widget row(String a, String b) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 150, child: Text(a, style: AppText.body(size: 13.5))),
          Expanded(
            child: Text(
              b,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: BrandColors.ink,
              ),
            ),
          ),
        ],
      ),
    );
    return Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Panel(
          title: c.name,
          subtitle: 'Registered waste generator',
          child: Column(
            children: [
              row('HWG ID', c.hwgId),
              row('Plant address', c.plantAddress),
              row('Contact person', c.contact),
              row('Portal user', ctx.session.displayName),
            ],
          ),
        ),
      ),
    );
  }
}
