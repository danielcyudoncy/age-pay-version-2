import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cls/features/admin/controllers/admin_provider.dart';
import 'package:cls/features/admin/models/branch_model.dart';
import 'package:cls/features/admin/models/organization_model.dart';
import 'package:cls/features/admin/widgets/organization_list_item.dart';

void main() {
  final testOrg = OrganizationModel(
    id: 'org-1',
    name: 'National Association of Academic Technologists',
    slug: 'naat-national',
    contactEmail: 'contact@naat.org',
    contactPhone: '+234 800 123 4567',
    address: 'Abuja, Nigeria',
    isActive: true,
    openForJoin: true,
    createdAt: DateTime(2025, 1, 1),
    updatedAt: DateTime(2025, 1, 1),
  );

  final testBranch = BranchModel(
    id: 'b-1',
    organizationId: 'org-1',
    name: 'Abuja Central Branch',
    city: 'Abuja',
    state: 'FCT',
    createdAt: DateTime(2025, 1, 1),
    updatedAt: DateTime(2025, 1, 1),
  );

  testWidgets(
      'OrganizationListItem is collapsed by default and lazy-loads details & branches on expand',
      (tester) async {
    bool toggledStatus = false;
    bool toggledJoin = false;
    bool edited = false;
    bool addedBranch = false;
    bool deleted = false;
    int branchStreamSubscriptions = 0;
    BranchModel? tappedBranch;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          branchesStreamFamily('org-1').overrideWith((ref) {
            branchStreamSubscriptions++;
            return Stream.value([testBranch]);
          }),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SizedBox(
                width: 360,
                child: OrganizationListItem(
                  organization: testOrg,
                  onToggleStatus: () => toggledStatus = true,
                  onToggleJoin: () => toggledJoin = true,
                  onEdit: () => edited = true,
                  onAddBranch: () => addedBranch = true,
                  onDelete: () => deleted = true,
                  onBranchTap: (b) => tappedBranch = b,
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // 1. Header pills & organization name are visible immediately
    expect(find.text('National Association of Academic Technologists'),
        findsOneWidget);
    expect(find.text('Active'), findsOneWidget);
    expect(find.text('Join Open'), findsOneWidget);
    expect(find.text('No Bank'), findsOneWidget);
    expect(find.text('@naat-national'), findsOneWidget);

    // 2. Metadata & branches are collapsed by default and stream is not opened yet
    expect(branchStreamSubscriptions, 0);
    expect(find.text('contact@naat.org'), findsNothing);
    expect(find.text('Abuja Central Branch'), findsNothing);

    // 3. Test Add Branch Tap even while collapsed
    await tester.tap(find.text('Add Branch'));
    await tester.pumpAndSettle();
    expect(addedBranch, isTrue);

    // 4. Expand Details & Branches dropdown
    await tester.tap(find.byKey(const ValueKey('toggle_branches_org-1')));
    await tester.pumpAndSettle();

    expect(branchStreamSubscriptions, 1);
    expect(find.text('contact@naat.org'), findsOneWidget);
    expect(find.text('+234 800 123 4567'), findsOneWidget);
    expect(find.text('Abuja, Nigeria'), findsOneWidget);
    expect(find.text('Abuja Central Branch'), findsOneWidget);
    expect(find.text('(Abuja)'), findsOneWidget);

    // 5. Test Branch Tap
    await tester.tap(find.text('Abuja Central Branch'));
    await tester.pumpAndSettle();
    expect(tappedBranch?.id, 'b-1');

    // 6. Test Popup Menu Button & Options
    final moreButton = find.byType(PopupMenuButton<String>);
    expect(moreButton, findsOneWidget);

    await tester.tap(moreButton);
    await tester.pumpAndSettle();

    expect(find.text('Edit details'), findsOneWidget);
    expect(find.text('Bank Account Setup'), findsOneWidget);
    expect(find.text('Close Join'), findsOneWidget);
    expect(find.text('Deactivate'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);

    await tester.tap(find.text('Edit details'));
    await tester.pumpAndSettle();
    expect(edited, isTrue);

    await tester.tap(moreButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Close Join'));
    await tester.pumpAndSettle();
    expect(toggledJoin, isTrue);

    await tester.tap(moreButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Deactivate'));
    await tester.pumpAndSettle();
    expect(toggledStatus, isTrue);

    await tester.tap(moreButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(deleted, isTrue);
  });

  testWidgets(
      'OrganizationListItem displays Inactive, Join Closed, and empty branches state when expanded',
      (tester) async {
    final inactiveOrg = testOrg.copyWith(
      isActive: false,
      openForJoin: false,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          branchesStreamFamily('org-1').overrideWith(
            (ref) => Stream.value([]),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 360,
              child: OrganizationListItem(
                organization: inactiveOrg,
                initiallyExpanded: true,
                onToggleStatus: () {},
                onToggleJoin: () {},
                onEdit: () {},
                onAddBranch: () {},
                onDelete: () {},
              ),
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Inactive'), findsOneWidget);
    expect(find.text('Join Closed'), findsOneWidget);
    expect(
      find.text('No branches registered yet under this organisation.'),
      findsOneWidget,
    );

    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();

    expect(find.text('Activate'), findsOneWidget);
    expect(find.text('Open Join'), findsOneWidget);
  });

  testWidgets(
      'OrganizationListItem displays bank details when expanded and bank pill when configured',
      (tester) async {
    final bankOrg = testOrg.copyWith(
      bankName: 'Zenith Bank',
      accountNumber: '1020304050',
      accountName: 'National Association Central Account',
      isBankVerified: true,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          branchesStreamFamily('org-1').overrideWith(
            (ref) => Stream.value([]),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 360,
              child: OrganizationListItem(
                organization: bankOrg,
                initiallyExpanded: true,
                onToggleStatus: () {},
                onToggleJoin: () {},
                onEdit: () {},
                onAddBranch: () {},
                onDelete: () {},
              ),
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Zenith Bank'), findsOneWidget);
    expect(
      find.text('Zenith Bank • 1020304050 (National Association Central Account)'),
      findsOneWidget,
    );
  });

  testWidgets(
      'OrganizationListItem shows inline branch filter for >8 branches and opens searchable sheet',
      (tester) async {
    final manyBranches = List.generate(
      12,
      (i) => BranchModel(
        id: 'b-$i',
        organizationId: 'org-1',
        name: i == 11 ? 'Lagos Island Branch' : 'Branch ${i + 1}',
        city: i == 11 ? 'Lagos' : 'City ${i + 1}',
        state: i == 11 ? 'Lagos' : 'State ${i + 1}',
        createdAt: DateTime(2025, 1, 1),
        updatedAt: DateTime(2025, 1, 1),
      ),
    );

    BranchModel? tappedBranch;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          branchesStreamFamily('org-1').overrideWith(
            (ref) => Stream.value(manyBranches),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SizedBox(
                width: 360,
                child: OrganizationListItem(
                  organization: testOrg,
                  initiallyExpanded: true,
                  onToggleStatus: () {},
                  onToggleJoin: () {},
                  onEdit: () {},
                  onAddBranch: () {},
                  onDelete: () {},
                  onBranchTap: (b) => tappedBranch = b,
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Inline search box appears when > 8 branches exist
    expect(find.text('Filter 12 branches...'), findsOneWidget);
    expect(find.text('View All'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Filter 12 branches...'),
      'Lagos',
    );
    await tester.pumpAndSettle();

    expect(find.text('Lagos Island Branch'), findsOneWidget);
    expect(find.text('Branch 1'), findsNothing);

    // Open full bottom sheet via View All
    await tester.tap(find.text('View All'));
    await tester.pumpAndSettle();

    expect(find.text('12 branches registered'), findsOneWidget);
    expect(
      find.text('Search branches by name, city, or state...'),
      findsOneWidget,
    );

    // Search inside the sheet and tap a branch
    await tester.enterText(
      find.widgetWithText(
          TextField, 'Search branches by name, city, or state...'),
      'Island',
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Lagos Island Branch').last);
    await tester.pumpAndSettle();
    expect(tappedBranch?.id, 'b-11');
  });
}
