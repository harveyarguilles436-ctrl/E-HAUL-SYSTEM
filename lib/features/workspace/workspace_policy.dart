import 'package:flutter/material.dart';

import '../auth/data/auth_models.dart';
import 'data/workspace_store.dart';

/// Which workspace a subject's attributes open (client-side ABAC).
///
/// This only decides what the UI shows. The database must enforce the same
/// rules with Row Level Security (see supabase/migrations), because anything
/// in the app can be bypassed by calling the API directly.
enum WorkspaceKind {
  superAdmin('Super Admin', Icons.admin_panel_settings_rounded),
  operations('Operations', Icons.local_shipping_rounded),
  finance('Finance', Icons.account_balance_wallet_rounded),
  driver('Driver', Icons.badge_rounded),
  client('Client Portal', Icons.apartment_rounded);

  const WorkspaceKind(this.label, this.icon);
  final String label;
  final IconData icon;
}

abstract final class WorkspacePolicy {
  /// Null → the account has no workspace (show "no access").
  static WorkspaceKind? resolve(Map<String, String> attrs) {
    if (attrs[SubjectAttr.status] == 'deactivated') return null;
    final type = attrs[SubjectAttr.userType];
    final dept = attrs[SubjectAttr.department];
    return switch (type) {
      'staff' => switch (dept) {
        'administration' => WorkspaceKind.superAdmin,
        'operations' || 'fleet' => WorkspaceKind.operations,
        'finance' => WorkspaceKind.finance,
        _ => null,
      },
      'driver' => WorkspaceKind.driver,
      'client' => WorkspaceKind.client,
      _ => null,
    };
  }

  /// The Super Admin may preview every workspace (read-only intent).
  static List<WorkspaceKind> previewable(WorkspaceKind home) =>
      home == WorkspaceKind.superAdmin ? WorkspaceKind.values : [home];
}

/// Everything a dashboard view needs.
class WorkspaceContext {
  const WorkspaceContext({
    required this.store,
    required this.session,
    required this.kind,
  });

  final WorkspaceStore store;
  final AuthSession session;
  final WorkspaceKind kind;

  /// Name written to the audit log for actions.
  String get actor => session.displayName;

  /// Client company for the client portal (matches `organization`).
  int get clientId {
    final org = session[SubjectAttr.organization];
    final match = store.clients.where((c) => c.name == org);
    return match.isEmpty ? store.clients.first.id : match.first.id;
  }

  /// The driver record for the driver app.
  int get driverId => store.drivers.first.id;
}

/// One page in a workspace's navigation.
class WorkspaceView {
  const WorkspaceView({
    required this.label,
    required this.icon,
    required this.code,
    required this.builder,
  });

  final String label;
  final IconData icon;

  /// Spec module code(s), e.g. "B1".
  final String code;
  final Widget Function(BuildContext context, WorkspaceContext ctx) builder;
}
