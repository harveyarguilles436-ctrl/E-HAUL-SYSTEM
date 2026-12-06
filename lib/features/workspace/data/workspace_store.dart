import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'workspace_models.dart';

/// In-memory data + actions behind every dashboard.
///
/// ─────────────────────────────────────────────────────────────────────────
///  SAMPLE DATA. The Supabase tables for fleet, trips, finance and client
///  records don't exist yet, so this store seeds realistic records and keeps
///  changes for the current session only. When the tables are added, replace
///  the seeding with Supabase queries — the dashboards only talk to this
///  class's getters and action methods.
/// ─────────────────────────────────────────────────────────────────────────
class WorkspaceStore extends ChangeNotifier {
  WorkspaceStore() {
    _seed();
  }

  static const isSample = true;

  final trucks = <Truck>[];
  final drivers = <Driver>[];
  final clients = <Client>[];
  final requests = <HaulRequest>[];
  final trips = <Trip>[];
  final fuelPos = <FuelPo>[];
  final ltrClaims = <LtrClaim>[];
  final payroll = <PayrollLine>[];
  final invoices = <Invoice>[];
  final manifests = <Manifest>[];
  final staff = <StaffAccount>[];
  final audit = <AuditEvent>[];
  final maintenance = <MaintenanceItem>[];

  /// Monthly hauling revenue (₱), oldest → newest, last 6 months.
  final monthlyRevenue = <double>[];

  /// Monthly hazardous tonnage, last 6 months.
  final monthlyTons = <double>[];

  // ── Lookups ───────────────────────────────────────────────────────────

  Truck truck(int id) => trucks.firstWhere((t) => t.id == id);
  Driver driver(int id) => drivers.firstWhere((d) => d.id == id);
  Client client(int id) => clients.firstWhere((c) => c.id == id);
  HaulRequest request(int id) => requests.firstWhere((r) => r.id == id);
  Trip trip(int id) => trips.firstWhere((t) => t.id == id);

  List<Trip> get activeTrips => trips
      .where(
        (t) =>
            t.status != TripStatus.completed && t.status != TripStatus.flagged,
      )
      .toList();

  List<Trip> get fuelRedFlags => trips.where((t) => t.fuelRedFlag).toList();

  List<HaulRequest> get pendingRequests =>
      requests.where((r) => r.status == BookingStatus.pendingReview).toList();

  // ── B2 Balasa recommendation ──────────────────────────────────────────

  /// Recommends the fit driver for a request using the proportional
  /// Juicy Ratio: lucrative (juicy) routes go to the driver furthest below
  /// their fair share; hard routes to the one furthest above it.
  ({Driver driver, String reason})? recommend(HaulRequest r) {
    final fit = drivers
        .where((d) => d.fitForDuty && d.status == DriverStatus.available)
        .toList();
    if (fit.isEmpty) return null;
    // Fair share scales with how often the driver works (4×/wk vs 1×/wk).
    double equity(Driver d) =>
        d.juicyRatio / (d.daysPerWeek / 4).clamp(0.25, 1);
    fit.sort((a, b) => equity(a).compareTo(equity(b)));
    final pick = r.route == RouteClass.hardLongHaul ? fit.last : fit.first;
    final pct = (pick.juicyRatio * 100).round();
    final reason = switch (r.route) {
      RouteClass.hardLongHaul =>
        'Highest equity-adjusted Juicy Ratio ($pct%, ${pick.daysPerWeek}×/wk) '
            '— takes the hard route to balance. '
            'Rested ${pick.restHours.toStringAsFixed(1)} h.',
      _ =>
        'Lowest equity-adjusted Juicy Ratio ($pct%, ${pick.daysPerWeek}×/wk). '
            'Rested ${pick.restHours.toStringAsFixed(1)} h.',
    };
    return (driver: pick, reason: reason);
  }

  // ── Actions (session-only until Supabase tables exist) ────────────────

  int _nextTripId = 900;

  void confirmDispatch(
    HaulRequest r,
    Driver d, {
    required String supervisor,
    String? overrideReason,
  }) {
    final truck = trucks.firstWhere(
      (t) => t.status == TruckStatus.available,
      orElse: () => trucks.first,
    );
    r.status = BookingStatus.scheduled;
    d.status = DriverStatus.onTrip;
    truck.status = TruckStatus.onTrip;
    final id = _nextTripId++;
    trips.add(
      Trip(
        id: id,
        ticket: 'TT-${DateTime.now().year}-$id',
        requestId: r.id,
        truckId: truck.id,
        driverId: d.id,
        helper: 'Assigned at garage',
        dispatchedAt: DateTime.now(),
        stage: null,
        status: TripStatus.confirmed,
        kmTravelled: 0,
        litersPumped: 0,
      ),
    );
    _log(
      supervisor,
      overrideReason == null ? AuditKind.approval : AuditKind.override,
      overrideReason == null
          ? 'Confirmed Balasa dispatch: ${d.name} → request #${r.id}'
          : 'Override dispatch: ${d.name} → request #${r.id} · "$overrideReason"',
    );
    notifyListeners();
  }

  void authorizePo(FuelPo po, String actor) {
    po.status = PoStatus.authorized;
    po.poNumber =
        'PO-${po.id.toString().padLeft(5, '0')}-'
        '${(po.id * 7919 % 9000 + 1000)}';
    _log(actor, AuditKind.approval, 'Authorized diesel ${po.poNumber}');
    notifyListeners();
  }

  void rejectPo(FuelPo po, String actor) {
    po.status = PoStatus.rejected;
    _log(actor, AuditKind.update, 'Rejected diesel PO request #${po.id}');
    notifyListeners();
  }

  void clearLtr(LtrClaim c, String actor) {
    c.status = LtrStatus.cleared;
    _log(
      actor,
      AuditKind.approval,
      'Cleared LTR #${c.id} for trip #${c.tripId}',
    );
    notifyListeners();
  }

  void recordPayment(Invoice inv, double amount, String actor) {
    inv.paid = math.min(inv.amount, inv.paid + amount);
    _log(actor, AuditKind.update, 'Recorded payment on ${inv.number}');
    notifyListeners();
  }

  void setStaffActive(StaffAccount s, bool active, String actor) {
    s.active = active;
    _log(
      actor,
      AuditKind.update,
      '${active ? 'Activated' : 'Deactivated'} account ${s.email}',
    );
    notifyListeners();
  }

  /// D2 one-tap milestone progression.
  void advanceTrip(Trip t, String actor) {
    final next = t.stage == null ? 0 : t.stage!.index + 1;
    if (next >= Milestone.values.length) return;
    t.stage = Milestone.values[next];
    t.status = switch (t.stage!) {
      Milestone.dispatchedGarage => TripStatus.enRoute,
      Milestone.arrivedAtClient => TripStatus.atClient,
      Milestone.unloadingCompleted => TripStatus.unloading,
      Milestone.returnedGarage => TripStatus.completed,
    };
    if (t.status == TripStatus.completed) {
      driver(t.driverId)
        ..status = DriverStatus.restMandatory
        ..restHours = 0;
      truck(t.truckId).status = TruckStatus.available;
    }
    _log(actor, AuditKind.update, '${t.ticket}: ${t.stage!.label}');
    notifyListeners();
  }

  void reportIssue(Trip t, String actor, String issue) {
    _log(actor, AuditKind.alert, '${t.ticket}: driver reported "$issue"');
    notifyListeners();
  }

  void addExpense(LtrClaim c, String category, double amount) {
    c.receipts.add(LtrReceipt(category, amount));
    notifyListeners();
  }

  HaulRequest submitRequest({
    required int clientId,
    required WasteCategory category,
    required String container,
    required double tons,
    required DateTime pickupDate,
    required String window,
    required String actor,
  }) {
    final r = HaulRequest(
      id: requests.fold<int>(0, (m, r) => math.max(m, r.id)) + 1,
      clientId: clientId,
      category: category,
      container: container,
      tons: tons,
      route: RouteClass.regularMedium,
      pickupDate: pickupDate,
      window: window,
      status: BookingStatus.pendingReview,
    );
    requests.add(r);
    _log(actor, AuditKind.create, 'Hauling request #${r.id} submitted');
    notifyListeners();
    return r;
  }

  void _log(String actor, AuditKind kind, String detail) {
    audit.insert(
      0,
      AuditEvent(
        at: DateTime.now(),
        actor: actor,
        kind: kind,
        detail: detail,
        ip: '—',
      ),
    );
  }

  // ── Seed ──────────────────────────────────────────────────────────────

  void _seed() {
    final now = DateTime.now();
    DateTime ago({int d = 0, int h = 0, int m = 0}) =>
        now.subtract(Duration(days: d, hours: h, minutes: m));

    trucks.addAll([
      Truck(
        id: 1,
        plate: 'NBC 4821',
        bodyType: 'Dump truck',
        capacityTons: 12,
        baselineKml: 4.5,
        odometer: 182340,
        status: TruckStatus.onTrip,
        nextPmsKm: 185000,
      ),
      Truck(
        id: 2,
        plate: 'NAQ 1190',
        bodyType: 'Hook-lift',
        capacityTons: 10,
        baselineKml: 4.2,
        odometer: 96410,
        status: TruckStatus.onTrip,
        nextPmsKm: 96900,
      ),
      Truck(
        id: 3,
        plate: 'CAV 7732',
        bodyType: 'Vacuum tanker',
        capacityTons: 8,
        baselineKml: 3.8,
        odometer: 143200,
        status: TruckStatus.available,
        nextPmsKm: 150000,
      ),
      Truck(
        id: 4,
        plate: 'NFE 3056',
        bodyType: 'Wing van',
        capacityTons: 9,
        baselineKml: 5.0,
        odometer: 210880,
        status: TruckStatus.underMaintenance,
        nextPmsKm: 210000,
      ),
      Truck(
        id: 5,
        plate: 'NDT 8814',
        bodyType: 'Dump truck',
        capacityTons: 12,
        baselineKml: 4.5,
        odometer: 64120,
        status: TruckStatus.available,
        nextPmsKm: 70000,
      ),
      Truck(
        id: 6,
        plate: 'CBQ 2207',
        bodyType: 'Hook-lift',
        capacityTons: 10,
        baselineKml: 4.2,
        odometer: 118560,
        status: TruckStatus.onTrip,
        nextPmsKm: 120000,
      ),
    ]);

    drivers.addAll([
      Driver(
        id: 1,
        code: 'DRV-0142',
        name: 'Juan Dela Cruz',
        licenseExpiry: now.add(const Duration(days: 410)),
        status: DriverStatus.onTrip,
        restHours: 9.5,
        juicyTrips: 6,
        totalTrips: 18,
        daysPerWeek: 4,
      ),
      Driver(
        id: 2,
        code: 'DRV-0157',
        name: 'Ramon Bautista',
        licenseExpiry: now.add(const Duration(days: 22)),
        status: DriverStatus.available,
        restHours: 12.0,
        juicyTrips: 3,
        totalTrips: 16,
        daysPerWeek: 4,
      ),
      Driver(
        id: 3,
        code: 'DRV-0163',
        name: 'Mario Santos',
        licenseExpiry: now.add(const Duration(days: 5)),
        status: DriverStatus.available,
        restHours: 10.5,
        juicyTrips: 7,
        totalTrips: 15,
        daysPerWeek: 4,
      ),
      Driver(
        id: 4,
        code: 'DRV-0171',
        name: 'Pedro Reyes',
        licenseExpiry: now.add(const Duration(days: 300)),
        status: DriverStatus.restMandatory,
        restHours: 4.0,
        juicyTrips: 5,
        totalTrips: 17,
        daysPerWeek: 4,
      ),
      Driver(
        id: 5,
        code: 'DRV-0188',
        name: 'Andres Villanueva',
        licenseExpiry: now.add(const Duration(days: 180)),
        status: DriverStatus.available,
        restHours: 14.0,
        juicyTrips: 1,
        totalTrips: 4,
        daysPerWeek: 1,
      ),
      Driver(
        id: 6,
        code: 'DRV-0195',
        name: 'Carlo Mendoza',
        licenseExpiry: now.subtract(const Duration(days: 3)),
        status: DriverStatus.suspended,
        restHours: 20.0,
        juicyTrips: 4,
        totalTrips: 12,
        daysPerWeek: 4,
      ),
      Driver(
        id: 7,
        code: 'DRV-0203',
        name: 'Jose Garcia',
        licenseExpiry: now.add(const Duration(days: 520)),
        status: DriverStatus.onTrip,
        restHours: 8.5,
        juicyTrips: 5,
        totalTrips: 14,
        daysPerWeek: 4,
      ),
    ]);

    clients.addAll(const [
      Client(
        id: 1,
        name: 'Sample Plant Co.',
        hwgId: 'HWG-R4A-2019-0381',
        contact: 'Engr. L. Navarro',
        plantAddress: 'Lot 12, LISP II, Calamba, Laguna',
      ),
      Client(
        id: 2,
        name: 'Metro Pharma Labs',
        hwgId: 'HWG-NCR-2021-1144',
        contact: 'Ms. A. Ramos',
        plantAddress: '88 Industrial Ave, Taguig City',
      ),
      Client(
        id: 3,
        name: 'Cavite Coatings Inc.',
        hwgId: 'HWG-R4A-2020-0752',
        contact: 'Mr. B. Cruz',
        plantAddress: 'Blk 5, CEPZ, Rosario, Cavite',
      ),
    ]);

    requests.addAll([
      HaulRequest(
        id: 101,
        clientId: 1,
        category: WasteCategory.toxicChemical,
        container: 'Drums',
        tons: 6.5,
        route: RouteClass.juicyShort,
        pickupDate: now,
        window: '08:00–11:00',
        status: BookingStatus.scheduled,
      ),
      HaulRequest(
        id: 102,
        clientId: 2,
        category: WasteCategory.infectious,
        container: 'IBC',
        tons: 3.2,
        route: RouteClass.regularMedium,
        pickupDate: now,
        window: '09:00–12:00',
        status: BookingStatus.scheduled,
      ),
      HaulRequest(
        id: 103,
        clientId: 3,
        category: WasteCategory.sludge,
        container: 'Bulk / loose',
        tons: 9.0,
        route: RouteClass.hardLongHaul,
        pickupDate: now,
        window: '06:00–09:00',
        status: BookingStatus.scheduled,
      ),
      HaulRequest(
        id: 104,
        clientId: 1,
        category: WasteCategory.hazardous,
        container: 'Drums',
        tons: 4.0,
        route: RouteClass.juicyShort,
        pickupDate: now.add(const Duration(days: 1)),
        window: '07:00–10:00',
        status: BookingStatus.pendingReview,
      ),
      HaulRequest(
        id: 105,
        clientId: 2,
        category: WasteCategory.solidMunicipal,
        container: 'Dump bins',
        tons: 11.0,
        route: RouteClass.hardLongHaul,
        pickupDate: now.add(const Duration(days: 1)),
        window: '13:00–16:00',
        status: BookingStatus.pendingReview,
      ),
      HaulRequest(
        id: 106,
        clientId: 3,
        category: WasteCategory.toxicChemical,
        container: 'IBC',
        tons: 5.5,
        route: RouteClass.regularMedium,
        pickupDate: now.add(const Duration(days: 2)),
        window: '08:00–12:00',
        status: BookingStatus.pendingReview,
      ),
      HaulRequest(
        id: 98,
        clientId: 1,
        category: WasteCategory.sludge,
        container: 'IBC',
        tons: 7.0,
        route: RouteClass.regularMedium,
        pickupDate: now.subtract(const Duration(days: 6)),
        window: '08:00–11:00',
        status: BookingStatus.completed,
      ),
    ]);

    trips.addAll([
      Trip(
        id: 501,
        ticket: 'TT-${now.year}-501',
        requestId: 101,
        truckId: 1,
        driverId: 1,
        helper: 'R. Aquino',
        dispatchedAt: ago(h: 3),
        stage: Milestone.arrivedAtClient,
        status: TripStatus.atClient,
        kmTravelled: 64,
        litersPumped: 15,
        eta: now.add(const Duration(minutes: 35)),
      ),
      Trip(
        id: 502,
        ticket: 'TT-${now.year}-502',
        requestId: 102,
        truckId: 2,
        driverId: 7,
        helper: 'M. Lim',
        dispatchedAt: ago(h: 2),
        stage: Milestone.dispatchedGarage,
        status: TripStatus.enRoute,
        kmTravelled: 41,
        litersPumped: 18,
        eta: now.add(const Duration(minutes: 50)),
      ),
      Trip(
        id: 503,
        ticket: 'TT-${now.year}-503',
        requestId: 103,
        truckId: 6,
        driverId: 4,
        helper: 'J. Torres',
        dispatchedAt: ago(h: 9),
        stage: Milestone.unloadingCompleted,
        status: TripStatus.unloading,
        kmTravelled: 212,
        litersPumped: 52,
        eta: now.add(const Duration(hours: 2)),
      ),
      Trip(
        id: 488,
        ticket: 'TT-${now.year}-488',
        requestId: 98,
        truckId: 3,
        driverId: 3,
        helper: 'P. Cruz',
        dispatchedAt: ago(d: 6),
        stage: Milestone.returnedGarage,
        status: TripStatus.completed,
        kmTravelled: 148,
        litersPumped: 36,
        eta: null,
      ),
      Trip(
        id: 476,
        ticket: 'TT-${now.year}-476',
        requestId: 98,
        truckId: 5,
        driverId: 2,
        helper: 'R. Aquino',
        dispatchedAt: ago(d: 9),
        stage: Milestone.returnedGarage,
        status: TripStatus.completed,
        kmTravelled: 96,
        litersPumped: 41,
        eta: null,
      ),
    ]);

    fuelPos.addAll([
      FuelPo(
        id: 3101,
        tripId: 502,
        station: 'Petron SLEX Southbound',
        liters: 60,
        pricePerLiter: 58.4,
        requestedAt: ago(m: 18),
        odometerPhotoOk: true,
      ),
      FuelPo(
        id: 3102,
        tripId: 503,
        station: 'Shell Batangas Port',
        liters: 80,
        pricePerLiter: 59.1,
        requestedAt: ago(m: 42),
        odometerPhotoOk: true,
      ),
      FuelPo(
        id: 3103,
        tripId: 501,
        station: 'Petron Calamba',
        liters: 45,
        pricePerLiter: 58.4,
        requestedAt: ago(h: 1, m: 5),
        odometerPhotoOk: false,
      ),
      FuelPo(
        id: 3088,
        tripId: 488,
        station: 'Shell Rosario',
        liters: 70,
        pricePerLiter: 57.9,
        requestedAt: ago(d: 6),
        odometerPhotoOk: true,
        status: PoStatus.authorized,
        poNumber: 'PO-03088-4412',
      ),
    ]);

    ltrClaims.addAll([
      LtrClaim(
        id: 71,
        tripId: 488,
        driverId: 3,
        cashAdvance: 3000,
        receipts: [
          const LtrReceipt('Tollway (RFID)', 1245),
          const LtrReceipt('Truck scale', 300),
          const LtrReceipt('Parking', 120),
        ],
      ),
      LtrClaim(
        id: 72,
        tripId: 476,
        driverId: 2,
        cashAdvance: 2500,
        receipts: [
          const LtrReceipt('Tollway (RFID)', 1880),
          const LtrReceipt('Truck scale', 450),
          const LtrReceipt('Parking', 260),
        ],
      ),
      LtrClaim(
        id: 73,
        tripId: 501,
        driverId: 1,
        cashAdvance: 2000,
        receipts: [const LtrReceipt('Tollway (Cash)', 412)],
      ),
      LtrClaim(
        id: 69,
        tripId: 470,
        driverId: 7,
        cashAdvance: 2500,
        receipts: [const LtrReceipt('Tollway (RFID)', 2210)],
        status: LtrStatus.cleared,
      ),
    ]);

    payroll.addAll(const [
      PayrollLine(
        driverId: 1,
        trips: 5,
        basePay: 7500,
        hazardPay: 1850,
        deductions: 0,
      ),
      PayrollLine(
        driverId: 2,
        trips: 4,
        basePay: 6400,
        hazardPay: 900,
        deductions: 90,
      ),
      PayrollLine(
        driverId: 3,
        trips: 5,
        basePay: 7900,
        hazardPay: 2200,
        deductions: 0,
      ),
      PayrollLine(
        driverId: 4,
        trips: 4,
        basePay: 8800,
        hazardPay: 1400,
        deductions: 0,
      ),
      PayrollLine(
        driverId: 5,
        trips: 1,
        basePay: 1500,
        hazardPay: 350,
        deductions: 0,
      ),
      PayrollLine(
        driverId: 7,
        trips: 4,
        basePay: 6200,
        hazardPay: 1600,
        deductions: 0,
      ),
    ]);

    invoices.addAll([
      Invoice(
        number: 'INV-24081',
        clientId: 1,
        manifestNo: 'MNF-R4A-24-0912',
        amount: 86500,
        paid: 86500,
        dueDate: ago(d: 20),
      ),
      Invoice(
        number: 'INV-24092',
        clientId: 2,
        manifestNo: 'MNF-NCR-24-1180',
        amount: 54200,
        paid: 20000,
        dueDate: now.add(const Duration(days: 9)),
      ),
      Invoice(
        number: 'INV-24097',
        clientId: 3,
        manifestNo: 'MNF-R4A-24-0955',
        amount: 128900,
        paid: 0,
        dueDate: ago(d: 38),
      ),
      Invoice(
        number: 'INV-24103',
        clientId: 1,
        manifestNo: 'MNF-R4A-24-0971',
        amount: 72300,
        paid: 0,
        dueDate: now.add(const Duration(days: 21)),
      ),
      Invoice(
        number: 'INV-24088',
        clientId: 2,
        manifestNo: 'MNF-NCR-24-1162',
        amount: 41750,
        paid: 0,
        dueDate: ago(d: 12),
      ),
    ]);

    manifests.addAll([
      Manifest(
        number: 'MNF-R4A-24-0971',
        clientId: 1,
        category: WasteCategory.sludge,
        tons: 7.0,
        date: ago(d: 6),
        hasCertificate: false,
      ),
      Manifest(
        number: 'MNF-R4A-24-0912',
        clientId: 1,
        category: WasteCategory.toxicChemical,
        tons: 5.8,
        date: ago(d: 34),
        hasCertificate: true,
      ),
      Manifest(
        number: 'MNF-R4A-24-0866',
        clientId: 1,
        category: WasteCategory.hazardous,
        tons: 4.1,
        date: ago(d: 61),
        hasCertificate: true,
      ),
      Manifest(
        number: 'MNF-R4A-24-0801',
        clientId: 1,
        category: WasteCategory.toxicChemical,
        tons: 6.3,
        date: ago(d: 95),
        hasCertificate: true,
      ),
      Manifest(
        number: 'MNF-NCR-24-1180',
        clientId: 2,
        category: WasteCategory.infectious,
        tons: 2.9,
        date: ago(d: 15),
        hasCertificate: true,
      ),
      Manifest(
        number: 'MNF-R4A-24-0955',
        clientId: 3,
        category: WasteCategory.sludge,
        tons: 8.8,
        date: ago(d: 44),
        hasCertificate: true,
      ),
    ]);

    staff.addAll([
      StaffAccount(
        name: 'System Administrator',
        email: 'admin@expresswaste.ph',
        employeeId: 'EWS-0001',
        userType: 'staff',
        department: 'administration',
        designation: 'Super Admin',
        lastLogin: ago(m: 2),
      ),
      StaffAccount(
        name: 'Darly Sarmiento',
        email: 'darly@expresswaste.ph',
        employeeId: 'EWS-0102',
        userType: 'staff',
        department: 'operations',
        designation: 'VP for Operations',
        lastLogin: ago(h: 1),
      ),
      StaffAccount(
        name: 'Ronald Pascual',
        email: 'ronald@expresswaste.ph',
        employeeId: 'EWS-0103',
        userType: 'staff',
        department: 'operations',
        designation: 'Operations Admin',
        lastLogin: ago(h: 3),
      ),
      StaffAccount(
        name: 'Liza Fernandez',
        email: 'finance@expresswaste.ph',
        employeeId: 'EWS-0203',
        userType: 'staff',
        department: 'finance',
        designation: 'Finance Officer',
        lastLogin: ago(d: 1),
      ),
      for (final d in drivers)
        StaffAccount(
          name: d.name,
          email: '${d.code.toLowerCase()}@employees.e-haul.internal',
          employeeId: d.code,
          userType: 'driver',
          department: 'fleet',
          designation: 'Field Driver',
          lastLogin: ago(h: d.id * 5),
          active: d.status != DriverStatus.suspended,
        ),
    ]);

    audit.addAll([
      AuditEvent(
        at: ago(m: 2),
        actor: 'admin@expresswaste.ph',
        kind: AuditKind.login,
        detail: 'Signed in',
        ip: '112.198.64.21',
      ),
      AuditEvent(
        at: ago(m: 26),
        actor: 'ronald@expresswaste.ph',
        kind: AuditKind.override,
        detail: 'Override Balasa recommendation on request #99 · "Driver familiar with plant gate protocol"',
        ip: '112.198.64.40',
      ),
      AuditEvent(
        at: ago(h: 1),
        actor: 'darly@expresswaste.ph',
        kind: AuditKind.approval,
        detail: 'Authorized diesel PO-03088-4412',
        ip: '112.198.64.38',
      ),
      AuditEvent(
        at: ago(h: 2),
        actor: 'system',
        kind: AuditKind.alert,
        detail: 'Fuel red flag: TT-${now.year}-476 recorded 2.34 km/L',
        ip: '—',
      ),
      AuditEvent(
        at: ago(h: 5),
        actor: 'finance@expresswaste.ph',
        kind: AuditKind.approval,
        detail: 'Cleared LTR #69',
        ip: '49.145.12.7',
      ),
      AuditEvent(
        at: ago(h: 7),
        actor: 'unknown',
        kind: AuditKind.alert,
        detail: '6 failed sign-ins for EWS-0103 within 4 minutes',
        ip: '180.190.3.88',
      ),
      AuditEvent(
        at: ago(d: 1),
        actor: 'admin@expresswaste.ph',
        kind: AuditKind.update,
        detail: 'Deactivated account drv-0195 (license expired)',
        ip: '112.198.64.21',
      ),
      AuditEvent(
        at: ago(d: 1, h: 3),
        actor: 'admin@expresswaste.ph',
        kind: AuditKind.create,
        detail: 'Created account drv-0203',
        ip: '112.198.64.21',
      ),
    ]);

    maintenance.addAll([
      MaintenanceItem(
        truckId: 4,
        type: 'Brake overhaul',
        date: ago(d: 1),
        cost: 38500,
      ),
      MaintenanceItem(
        truckId: 2,
        type: 'PMS · 96,000 km',
        date: ago(d: 14),
        cost: 12800,
      ),
      MaintenanceItem(
        truckId: 1,
        type: 'Tire replacement ×4',
        date: ago(d: 30),
        cost: 64000,
      ),
    ]);

    monthlyRevenue.addAll([612000, 655400, 598300, 702900, 744100, 689500]);
    monthlyTons.addAll([182, 195, 171, 214, 229, 207]);
  }
}
