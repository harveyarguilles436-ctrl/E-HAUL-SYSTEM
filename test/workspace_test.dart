import 'package:e_haul_system/core/theme/app_theme.dart';
import 'package:e_haul_system/features/auth/data/auth_models.dart';
import 'package:e_haul_system/features/workspace/data/workspace_models.dart';
import 'package:e_haul_system/features/workspace/data/workspace_store.dart';
import 'package:e_haul_system/features/workspace/workspace_page.dart';
import 'package:e_haul_system/features/workspace/workspace_policy.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

AuthSession _session(Map<String, String> attrs) => AuthSession(
  subjectId: 'test',
  displayName: 'Test User',
  attributes: attrs,
  token: 't',
  expiresAt: DateTime.now().add(const Duration(hours: 1)),
  persistent: false,
);

const _attrs = <WorkspaceKind, Map<String, String>>{
  WorkspaceKind.superAdmin: {
    SubjectAttr.userType: 'staff',
    SubjectAttr.department: 'administration',
    SubjectAttr.designation: 'Super Admin',
  },
  WorkspaceKind.operations: {
    SubjectAttr.userType: 'staff',
    SubjectAttr.department: 'operations',
    SubjectAttr.designation: 'Operations Admin',
  },
  WorkspaceKind.finance: {
    SubjectAttr.userType: 'staff',
    SubjectAttr.department: 'finance',
    SubjectAttr.designation: 'Finance Officer',
  },
  WorkspaceKind.driver: {
    SubjectAttr.userType: 'driver',
    SubjectAttr.department: 'fleet',
    SubjectAttr.designation: 'Field Driver',
  },
  WorkspaceKind.client: {
    SubjectAttr.userType: 'client',
    SubjectAttr.organization: 'Sample Plant Co.',
    SubjectAttr.designation: 'Plant Manager',
  },
};

void main() {
  group('WorkspacePolicy', () {
    test('maps attributes to the right workspace', () {
      for (final e in _attrs.entries) {
        expect(WorkspacePolicy.resolve(e.value), e.key);
      }
      expect(
        WorkspacePolicy.resolve({
          SubjectAttr.userType: 'staff',
          SubjectAttr.department: 'fleet',
        }),
        WorkspaceKind.operations,
      );
    });

    test('no workspace for deactivated or unknown subjects', () {
      expect(
        WorkspacePolicy.resolve({
          ..._attrs[WorkspaceKind.finance]!,
          SubjectAttr.status: 'deactivated',
        }),
        isNull,
      );
      expect(WorkspacePolicy.resolve({}), isNull);
      expect(
        WorkspacePolicy.resolve({
          SubjectAttr.userType: 'staff',
          SubjectAttr.department: 'marketing',
        }),
        isNull,
      );
    });

    test('only the Super Admin may preview other workspaces', () {
      expect(
        WorkspacePolicy.previewable(WorkspaceKind.superAdmin),
        WorkspaceKind.values,
      );
      expect(WorkspacePolicy.previewable(WorkspaceKind.finance), [
        WorkspaceKind.finance,
      ]);
    });
  });

  group('WorkspaceStore', () {
    test('flags trips at or below 2.5 km/L', () {
      final s = WorkspaceStore();
      expect(s.fuelRedFlags.map((t) => t.id), containsAll([476, 502]));
      expect(s.fuelRedFlags.every((t) => t.kml <= 2.5), isTrue);
    });

    test('Balasa only recommends rested, licensed, available drivers', () {
      final s = WorkspaceStore();
      for (final r in s.pendingRequests) {
        final rec = s.recommend(r)!;
        expect(rec.driver.restHours, greaterThanOrEqualTo(8));
        expect(rec.driver.licenseExpired, isFalse);
        expect(rec.driver.status, DriverStatus.available);
      }
    });

    test('dispatch, trip progress and mandatory rest', () {
      final s = WorkspaceStore();
      final r = s.pendingRequests.first;
      final d = s.recommend(r)!.driver;
      s.confirmDispatch(r, d, supervisor: 'tester');
      final trip = s.trips.last;
      expect(r.status, BookingStatus.scheduled);
      expect(d.status, DriverStatus.onTrip);
      for (var i = 0; i < Milestone.values.length; i++) {
        s.advanceTrip(trip, 'tester');
      }
      expect(trip.status, TripStatus.completed);
      expect(d.status, DriverStatus.restMandatory);
      expect(d.fitForDuty, isFalse);
      expect(s.audit.first.detail, contains('Garage return'));
    });

    test('LTR balance is cash advance minus receipts', () {
      final c = WorkspaceStore().ltrClaims.firstWhere((c) => c.id == 71);
      expect(c.balance, 3000 - 1245 - 300 - 120);
    });
  });

  for (final size in const [Size(1440, 900), Size(390, 844)]) {
    final label = size.width > 1000 ? 'desktop' : 'phone';
    for (final kind in WorkspaceKind.values) {
      testWidgets('${kind.label}: every view renders on $label', (
        tester,
      ) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: WorkspacePage(session: _session(_attrs[kind]!)),
          ),
        );
        await tester.pumpAndSettle();

        final views = viewsFor(kind);
        for (var i = 0; i < views.length; i++) {
          if (i > 0) {
            if (size.width < 1000) {
              await tester.tap(find.byTooltip('Menu'));
              await tester.pumpAndSettle();
            }
            await tester.tap(find.text(views[i].label).last);
            await tester.pumpAndSettle();
          }
          expect(
            tester.takeException(),
            isNull,
            reason: '${views[i].label} on $label',
          );
          expect(find.text(views[i].label), findsWidgets);
        }
      });
    }
  }

  testWidgets('accounts without attributes see the no-access screen', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: WorkspacePage(session: _session(const {}))),
    );
    expect(find.text('No workspace assigned yet'), findsOneWidget);
  });
}
