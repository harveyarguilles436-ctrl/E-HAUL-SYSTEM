// Data shapes for the workspace dashboards. Field names follow the 18-table
// schema in E_HAUL_SYSTEM_MODULES_SPECIFICATION.pdf so a Supabase-backed
// store can fill them directly.

enum TruckStatus { available, onTrip, underMaintenance, outOfService }

enum DriverStatus { available, onTrip, restMandatory, suspended }

enum WasteCategory {
  hazardous,
  infectious,
  toxicChemical,
  solidMunicipal,
  sludge,
}

enum RouteClass { juicyShort, regularMedium, hardLongHaul }

/// D2 4-stage stepper.
enum Milestone {
  dispatchedGarage,
  arrivedAtClient,
  unloadingCompleted,
  returnedGarage,
}

enum TripStatus { confirmed, enRoute, atClient, unloading, completed, flagged }

enum PoStatus { requested, authorized, rejected }

enum LtrStatus { pending, cleared }

enum InvoiceStatus { unpaid, partial, paid, overdue }

enum BookingStatus { pendingReview, scheduled, cancelled, completed }

extension WasteCategoryLabel on WasteCategory {
  String get label => switch (this) {
    WasteCategory.hazardous => 'Hazardous',
    WasteCategory.infectious => 'Pathological / Infectious',
    WasteCategory.toxicChemical => 'Toxic Chemical',
    WasteCategory.solidMunicipal => 'Solid',
    WasteCategory.sludge => 'Sludge',
  };
}

extension RouteClassLabel on RouteClass {
  String get label => switch (this) {
    RouteClass.juicyShort => 'Juicy · Short',
    RouteClass.regularMedium => 'Regular · Medium',
    RouteClass.hardLongHaul => 'Hard · Long-haul',
  };
}

extension MilestoneLabel on Milestone {
  String get label => switch (this) {
    Milestone.dispatchedGarage => 'Dispatched from garage',
    Milestone.arrivedAtClient => 'Arrived at client',
    Milestone.unloadingCompleted => 'Unloading at facility',
    Milestone.returnedGarage => 'Garage return completed',
  };
  String get short => switch (this) {
    Milestone.dispatchedGarage => 'Dispatched',
    Milestone.arrivedAtClient => 'At client',
    Milestone.unloadingCompleted => 'Unloading',
    Milestone.returnedGarage => 'Returned',
  };
}

class Truck {
  Truck({
    required this.id,
    required this.plate,
    required this.bodyType,
    required this.capacityTons,
    required this.baselineKml,
    required this.odometer,
    required this.status,
    required this.nextPmsKm,
  });

  final int id;
  final String plate;
  final String bodyType;
  final double capacityTons;
  final double baselineKml;
  int odometer;
  TruckStatus status;

  /// Odometer reading at which the next PMS is due (B4).
  final int nextPmsKm;

  int get kmToPms => nextPmsKm - odometer;
}

class Driver {
  Driver({
    required this.id,
    required this.code,
    required this.name,
    required this.licenseExpiry,
    required this.status,
    required this.restHours,
    required this.juicyTrips,
    required this.totalTrips,
    required this.daysPerWeek,
  });

  final int id;
  final String code;
  final String name;
  final DateTime licenseExpiry;
  DriverStatus status;
  double restHours;
  int juicyTrips;
  int totalTrips;

  /// Active (4×/week) vs part-time (1×/week) — Balasa proportionality.
  final int daysPerWeek;

  double get juicyRatio => totalTrips == 0 ? 0 : juicyTrips / totalTrips;
  int get licenseDaysLeft => licenseExpiry.difference(DateTime.now()).inDays;
  bool get licenseExpired => licenseDaysLeft < 0;

  /// B2: ≥ 8 h continuous rest required before the next dispatch.
  bool get fitForDuty =>
      restHours >= 8 && !licenseExpired && status != DriverStatus.suspended;
}

class Client {
  const Client({
    required this.id,
    required this.name,
    required this.hwgId,
    required this.contact,
    required this.plantAddress,
  });

  final int id;
  final String name;
  final String hwgId;
  final String contact;
  final String plantAddress;
}

class HaulRequest {
  HaulRequest({
    required this.id,
    required this.clientId,
    required this.category,
    required this.container,
    required this.tons,
    required this.route,
    required this.pickupDate,
    required this.window,
    required this.status,
  });

  final int id;
  final int clientId;
  final WasteCategory category;
  final String container;
  final double tons;
  final RouteClass route;
  final DateTime pickupDate;
  final String window;
  BookingStatus status;
}

class Trip {
  Trip({
    required this.id,
    required this.ticket,
    required this.requestId,
    required this.truckId,
    required this.driverId,
    required this.helper,
    required this.dispatchedAt,
    required this.stage,
    required this.status,
    required this.kmTravelled,
    required this.litersPumped,
    this.eta,
  });

  final int id;
  final String ticket;
  final int requestId;
  final int truckId;
  final int driverId;
  final String helper;
  final DateTime dispatchedAt;

  /// Last milestone reached, or null when not yet departed.
  Milestone? stage;
  TripStatus status;
  final int kmTravelled;
  final double litersPumped;
  final DateTime? eta;

  /// B6: km/L = (end odo − start odo) / liters pumped.
  double get kml => litersPumped == 0 ? 0 : kmTravelled / litersPumped;

  /// Red flag at ≤ 2.5 km/L.
  bool get fuelRedFlag => litersPumped > 0 && kml <= 2.5;
}

class FuelPo {
  FuelPo({
    required this.id,
    required this.tripId,
    required this.station,
    required this.liters,
    required this.pricePerLiter,
    required this.requestedAt,
    required this.odometerPhotoOk,
    this.status = PoStatus.requested,
    this.poNumber,
  });

  final int id;
  final int tripId;
  final String station;
  final double liters;
  final double pricePerLiter;
  final DateTime requestedAt;

  /// C1: start-odometer photo verified before releasing the PO.
  final bool odometerPhotoOk;
  PoStatus status;
  String? poNumber;

  double get amount => liters * pricePerLiter;
}

class LtrReceipt {
  const LtrReceipt(this.category, this.amount);
  final String category;
  final double amount;
}

class LtrClaim {
  LtrClaim({
    required this.id,
    required this.tripId,
    required this.driverId,
    required this.cashAdvance,
    required this.receipts,
    this.status = LtrStatus.pending,
  });

  final int id;
  final int tripId;
  final int driverId;
  final double cashAdvance;
  final List<LtrReceipt> receipts;
  LtrStatus status;

  double get validated => receipts.fold(0, (s, r) => s + r.amount);

  /// C2: positive → driver returns excess cash; negative → reimbursement.
  double get balance => cashAdvance - validated;
}

class PayrollLine {
  const PayrollLine({
    required this.driverId,
    required this.trips,
    required this.basePay,
    required this.hazardPay,
    required this.deductions,
  });

  final int driverId;
  final int trips;
  final double basePay;
  final double hazardPay;
  final double deductions;
  double get net => basePay + hazardPay - deductions;
}

class Invoice {
  Invoice({
    required this.number,
    required this.clientId,
    required this.manifestNo,
    required this.amount,
    required this.paid,
    required this.dueDate,
  });

  final String number;
  final int clientId;
  final String manifestNo;
  final double amount;
  double paid;
  final DateTime dueDate;

  InvoiceStatus get status {
    if (paid >= amount) return InvoiceStatus.paid;
    if (DateTime.now().isAfter(dueDate)) return InvoiceStatus.overdue;
    return paid > 0 ? InvoiceStatus.partial : InvoiceStatus.unpaid;
  }

  int get daysOverdue => status == InvoiceStatus.paid
      ? 0
      : DateTime.now().difference(dueDate).inDays;
}

class Manifest {
  const Manifest({
    required this.number,
    required this.clientId,
    required this.category,
    required this.tons,
    required this.date,
    required this.hasCertificate,
  });

  final String number;
  final int clientId;
  final WasteCategory category;
  final double tons;
  final DateTime date;
  final bool hasCertificate;
}

class StaffAccount {
  StaffAccount({
    required this.name,
    required this.email,
    required this.employeeId,
    required this.userType,
    required this.department,
    required this.designation,
    required this.lastLogin,
    this.active = true,
  });

  final String name;
  final String email;
  final String employeeId;
  final String userType;
  final String department;
  final String designation;
  final DateTime? lastLogin;
  bool active;
}

enum AuditKind {
  login,
  logout,
  create,
  update,
  delete,
  override,
  approval,
  alert,
}

class AuditEvent {
  const AuditEvent({
    required this.at,
    required this.actor,
    required this.kind,
    required this.detail,
    required this.ip,
  });

  final DateTime at;
  final String actor;
  final AuditKind kind;
  final String detail;
  final String ip;
}

class MaintenanceItem {
  const MaintenanceItem({
    required this.truckId,
    required this.type,
    required this.date,
    required this.cost,
  });

  final int truckId;
  final String type;
  final DateTime date;
  final double cost;
}
