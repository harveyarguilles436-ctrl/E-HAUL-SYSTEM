import 'auth_models.dart';

/// ─────────────────────────────────────────────────────────────────────────
///  DEVELOPMENT SEED ACCOUNTS — used only by `DemoAuthRepository`.
///
///  These exist so the login flow can be tried before the backend is ready.
///  They are NOT real credentials. Delete this file (and switch
///  `AuthRepository.instance` to the API implementation) before release.
///
///  Access is attribute-based: each account only carries subject attributes;
///  the backend's ABAC policies decide what those attributes permit.
/// ─────────────────────────────────────────────────────────────────────────
class DemoAccount {
  const DemoAccount({
    required this.subjectId,
    required this.identifiers,
    required this.password,
    required this.displayName,
    required this.attributes,
  });

  final String subjectId;

  /// Accepted identifiers (case-insensitive): email and/or Employee ID.
  final List<String> identifiers;
  final String password;
  final String displayName;
  final Map<String, String> attributes;

  bool get active => attributes[SubjectAttr.status] != 'deactivated';
}

const List<DemoAccount> kDemoAccounts = [
  DemoAccount(
    subjectId: 'sub-0001',
    identifiers: ['superadmin@expresswaste.test', 'EWS-0001'],
    password: 'EwsDemo#Admin26',
    displayName: 'System Administrator',
    attributes: {
      SubjectAttr.userType: 'staff',
      SubjectAttr.department: 'administration',
      SubjectAttr.designation: 'Super Admin',
      SubjectAttr.status: 'active',
    },
  ),
  DemoAccount(
    subjectId: 'sub-0102',
    identifiers: ['ops@expresswaste.test', 'EWS-0102'],
    password: 'EwsDemo#Ops26',
    displayName: 'Operations Admin',
    attributes: {
      SubjectAttr.userType: 'staff',
      SubjectAttr.department: 'operations',
      SubjectAttr.designation: 'Operations Admin',
      SubjectAttr.status: 'active',
    },
  ),
  DemoAccount(
    subjectId: 'sub-0203',
    identifiers: ['finance@expresswaste.test', 'EWS-0203'],
    password: 'EwsDemo#Fin26',
    displayName: 'Finance Officer',
    attributes: {
      SubjectAttr.userType: 'staff',
      SubjectAttr.department: 'finance',
      SubjectAttr.designation: 'Finance Officer',
      SubjectAttr.status: 'active',
    },
  ),
  DemoAccount(
    subjectId: 'sub-0142',
    identifiers: ['DRV-0142'],
    password: 'EwsDemo#Drv26',
    displayName: 'Driver 0142',
    attributes: {
      SubjectAttr.userType: 'driver',
      SubjectAttr.department: 'fleet',
      SubjectAttr.designation: 'Field Driver',
      SubjectAttr.status: 'active',
    },
  ),
  DemoAccount(
    subjectId: 'sub-c001',
    identifiers: ['plant@client-demo.test'],
    password: 'EwsDemo#Client26',
    displayName: 'Plant Contact',
    attributes: {
      SubjectAttr.userType: 'client',
      SubjectAttr.organization: 'Demo Plant Co.',
      SubjectAttr.status: 'active',
    },
  ),
  DemoAccount(
    subjectId: 'sub-0999',
    identifiers: ['inactive@expresswaste.test', 'EWS-0999'],
    password: 'EwsDemo#Off26',
    displayName: 'Deactivated Staff',
    attributes: {
      SubjectAttr.userType: 'staff',
      SubjectAttr.department: 'operations',
      SubjectAttr.status: 'deactivated',
    },
  ),
];
