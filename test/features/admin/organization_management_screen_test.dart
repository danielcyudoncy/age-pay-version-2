import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cls/features/admin/controllers/admin_provider.dart';
import 'package:cls/features/admin/models/organization_model.dart';
import 'package:cls/features/admin/views/organization_management_screen.dart';

void main() {
  final orgActive = OrganizationModel(
    id: 'org-1',
    name: 'Alpha Union',
    slug: 'alpha-union',
    isActive: true,
    verificationStatus: 'verified',
    subscriptionStatus: 'active',
    createdAt: DateTime(2025, 1, 1),
    updatedAt: DateTime(2025, 1, 1),
  );

  final orgPendingReview = OrganizationModel(
    id: 'org-2',
    name: 'Beta Club',
    slug: 'beta-club',
    isActive: true,
    verificationStatus: 'pending_verification',
    subscriptionStatus: 'active',
    createdAt: DateTime(2025, 1, 2),
    updatedAt: DateTime(2025, 1, 2),
  );

  final orgLicensePending = OrganizationModel(
    id: 'org-3',
    name: 'Gamma Association',
    slug: 'gamma-assoc',
    isActive: true,
    verificationStatus: 'verified',
    subscriptionStatus: 'pending_verification',
    createdAt: DateTime(2025, 1, 3),
    updatedAt: DateTime(2025, 1, 3),
  );

  final orgInactive = OrganizationModel(
    id: 'org-4',
    name: 'Delta Society',
    slug: 'delta-society',
    isActive: false,
    verificationStatus: 'verified',
    subscriptionStatus: 'active',
    createdAt: DateTime(2025, 1, 4),
    updatedAt: DateTime(2025, 1, 4),
  );

  testWidgets(
      'OrganizationManagementScreen filters by status chips and search query',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          organizationsStreamProvider.overrideWith(
            (ref) => Stream.value(
              [orgActive, orgPendingReview, orgLicensePending, orgInactive],
            ),
          ),
        ],
        child: const MaterialApp(
          home: OrganizationManagementScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // All 4 organizations visible initially
    expect(find.text('All (4)'), findsOneWidget);
    expect(find.text('Pending Review (1)'), findsOneWidget);
    expect(find.text('License Pending (1)'), findsOneWidget);
    expect(find.text('Active (3)'), findsOneWidget);
    expect(find.text('Inactive (1)'), findsOneWidget);
    expect(find.text('Alpha Union'), findsOneWidget);
    expect(find.text('Beta Club'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Delta Society'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Delta Society'), findsOneWidget);

    // Filter by Pending Review
    await tester.tap(find.text('Pending Review (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Beta Club'), findsOneWidget);
    expect(find.text('Alpha Union'), findsNothing);

    // Filter by License Pending
    await tester.tap(find.text('License Pending (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Gamma Association'), findsOneWidget);
    expect(find.text('Beta Club'), findsNothing);

    // Filter by Inactive
    await tester.ensureVisible(find.text('Inactive (1)'));
    await tester.tap(find.text('Inactive (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Delta Society'), findsOneWidget);
    expect(find.text('Gamma Association'), findsNothing);

    // Search while Inactive is selected -> no match, reset filters works
    await tester.enterText(
      find.widgetWithText(TextField, 'Search organisations...'),
      'Alpha',
    );
    await tester.pumpAndSettle();
    expect(find.text('No organisations found'), findsOneWidget);
    expect(find.text('Reset filters'), findsOneWidget);

    await tester.tap(find.text('Reset filters'));
    await tester.pumpAndSettle();
    expect(find.text('Alpha Union'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Delta Society'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Delta Society'), findsOneWidget);
  });
}
