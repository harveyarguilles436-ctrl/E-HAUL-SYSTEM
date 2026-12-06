import 'package:flutter/material.dart';

import '../../../core/theme/brand_colors.dart';

/// Every call-to-action on the landing page funnels into one of these, so the
/// real modules can be wired in later from a single place
/// (see `LandingPage._handleAction`).
enum LandingAction {
  login,
  bookHaul,
  exploreSystem,
  dispatch,
  fleet,
  compliance,
  clientPortal,
  billing,
  requestService,
}

/// Nav anchors — order matches the sections on the page.
enum LandingSection {
  home('HOME'),
  about('ABOUT'),
  operations('OPERATIONS'),
  modules('MODULES'),
  services('SERVICES');

  const LandingSection(this.label);
  final String label;
}

class OperationStep {
  const OperationStep({
    required this.number,
    required this.title,
    required this.body,
    required this.metric,
    required this.metricLabel,
    required this.icon,
  });

  final String number;
  final String title;
  final String body;
  final String metric;
  final String metricLabel;
  final IconData icon;
}

class SystemModulePreview {
  const SystemModulePreview({
    required this.code,
    required this.title,
    required this.audience,
    required this.summary,
    required this.features,
    required this.icon,
    required this.accent,
    required this.action,
  });

  final String code;
  final String title;
  final String audience;
  final String summary;
  final List<String> features;
  final IconData icon;
  final Color accent;
  final LandingAction action;
}

class ServiceItem {
  const ServiceItem({
    required this.title,
    required this.summary,
    required this.points,
    required this.cta,
    required this.action,
  });

  final String title;
  final String summary;
  final List<String> points;
  final String cta;
  final LandingAction action;
}

abstract final class LandingContent {
  static const company = 'EXPRESS WASTE SOLUTIONS, INC.';
  static const tagline = 'WE TRANSPORT SOLUTIONS';
  static const system = 'E-HAUL-SYSTEM';

  static const operations = <OperationStep>[
    OperationStep(
      number: '01.',
      title: 'Automated Dispatch',
      body:
          'Haul requests become trip tickets automatically. The Balasa dispatch '
          'engine recommends the right truck, driver and route for every load.',
      metric: '4-STAGE',
      metricLabel: 'Trip ticket stepper',
      icon: Icons.alt_route_rounded,
    ),
    OperationStep(
      number: '02.',
      title: 'Smart Bin & Fleet Tracking',
      body:
          'Live trip progress, odometer and fuel snapshots from the driver app '
          'keep every truck, bin and kilometre visible to operations.',
      metric: 'LIVE',
      metricLabel: 'Fleet & haul visibility',
      icon: Icons.local_shipping_rounded,
    ),
    OperationStep(
      number: '03.',
      title: 'Sustainable Waste Recovery',
      body:
          'Waste is routed to the proper treatment and disposal facilities, '
          'with DENR manifests and certificates stored for every haul.',
      metric: 'DENR',
      metricLabel: 'Manifest & certificate vault',
      icon: Icons.recycling_rounded,
    ),
    OperationStep(
      number: '04.',
      title: 'Fuel & Cost Integrity',
      body:
          'Diesel POs, trip liquidations and anti-pilferage checks close the '
          'loop between the road, the fuel tank and the finance desk.',
      metric: '360°',
      metricLabel: 'Diesel audit trail',
      icon: Icons.local_gas_station_rounded,
    ),
  ];

  /// Module groups taken from the E-Haul-System modules specification.
  static const modules = <SystemModulePreview>[
    SystemModulePreview(
      code: 'B2 · B1',
      title: 'Dispatch & Routing',
      audience: 'OPERATIONS ADMIN',
      summary:
          'Balasa dispatch & route recommendation with a live operations '
          'dashboard.',
      features: [
        'Route recommendation',
        'Truck & driver assignment',
        'Operations dashboard',
      ],
      icon: Icons.route_rounded,
      accent: BrandColors.lime,
      action: LandingAction.dispatch,
    ),
    SystemModulePreview(
      code: 'E1 – E4',
      title: 'Client Portal',
      audience: 'B2B WEB PORTAL',
      summary:
          'Clients request hauls, track progress and download DENR '
          'manifests & certificates.',
      features: [
        'Waste hauling requests',
        'Haul progress tracking',
        'Certificate vault',
      ],
      icon: Icons.apartment_rounded,
      accent: BrandColors.electric,
      action: LandingAction.clientPortal,
    ),
    SystemModulePreview(
      code: 'B3 · B4 · D3',
      title: 'Fleet & GPS',
      audience: 'FLEET MANAGEMENT',
      summary:
          'Fleet records, maintenance schedules and live odometer & fuel '
          'camera capture.',
      features: [
        'Fleet management',
        'Truck maintenance',
        'Odometer & fuel camera',
      ],
      icon: Icons.gps_fixed_rounded,
      accent: BrandColors.lime,
      action: LandingAction.fleet,
    ),
    SystemModulePreview(
      code: 'C4 · A4',
      title: 'Billing & Analytics',
      audience: 'FINANCE',
      summary:
          'Client billing and invoicing with centralized reports across '
          'every haul.',
      features: [
        'Client invoicing',
        'Centralized reports',
        'Trip compensation & payroll',
      ],
      icon: Icons.insights_rounded,
      accent: BrandColors.electric,
      action: LandingAction.billing,
    ),
    SystemModulePreview(
      code: 'D1 – D5',
      title: 'Driver Mobile App',
      audience: 'DRIVERS',
      summary:
          'Trip tickets, expense submission and road-safety rest '
          'profiles in the driver\'s pocket.',
      features: [
        'Assigned trip tickets',
        'Mobile LTR expenses',
        'Rest & road safety',
      ],
      icon: Icons.phone_iphone_rounded,
      accent: BrandColors.lime,
      action: LandingAction.dispatch,
    ),
    SystemModulePreview(
      code: 'A1 – A3 · B6',
      title: 'Audit & Compliance',
      audience: 'SUPER ADMIN',
      summary:
          'Secure accounts, system-wide audit logs and diesel '
          'anti-pilferage investigations.',
      features: [
        'Role-based accounts',
        'System audit logs',
        'Anti-pilferage review',
      ],
      icon: Icons.verified_user_rounded,
      accent: BrandColors.electric,
      action: LandingAction.compliance,
    ),
  ];

  static const services = <ServiceItem>[
    ServiceItem(
      title: 'Commercial & Industrial Hauling',
      summary:
          'Dedicated trucks and trained crews for factories, warehouses, '
          'malls and construction sites — scheduled or on-call.',
      points: [
        'Bulk, industrial and construction waste',
        'Trip tickets and live haul tracking',
        'Accredited treatment & disposal partners',
      ],
      cta: 'BOOK HAUL',
      action: LandingAction.bookHaul,
    ),
    ServiceItem(
      title: 'Scheduled Waste Collection',
      summary:
          'Recurring pickups planned around your operations, with '
          'optimized routes that keep trucks on time.',
      points: [
        'Daily, weekly or custom schedules',
        'Route recommendations per pickup',
        'Request and track pickups online',
      ],
      cta: 'REQUEST PICKUP',
      action: LandingAction.requestService,
    ),
    ServiceItem(
      title: 'Recycling & Environmental Compliance',
      summary:
          'Recovery-first handling and complete documentation so every '
          'haul stays compliant with environmental regulations.',
      points: [
        'Segregation and material recovery',
        'DENR manifests & certificates of treatment',
        'Downloadable compliance records',
      ],
      cta: 'TALK TO COMPLIANCE',
      action: LandingAction.compliance,
    ),
  ];
}
