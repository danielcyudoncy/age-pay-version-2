import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cls/core/constants/enums.dart';
import 'package:cls/features/admin/controllers/admin_provider.dart';
import 'package:cls/features/admin/models/branch_model.dart';
import 'package:cls/features/admin/models/organization_model.dart';
import 'package:cls/features/admin/repositories/organization_repository.dart';
import 'package:cls/features/admin/widgets/edit_branch_bank_dialog.dart';
import 'package:cls/features/admin/widgets/organization_branches_sheet.dart';
import 'package:cls/features/auth/controllers/auth_provider.dart';
import 'package:cls/features/auth/models/user_model.dart';
import 'package:cls/features/auth/services/auth_service.dart';
import 'package:cls/features/settings/controllers/settings_provider.dart';
import 'package:cls/features/settings/models/app_settings_model.dart';
import 'package:cls/features/settings/views/settings_screen.dart';

class _SimpleAuthNotifier extends StateNotifier<AsyncValue<UserModel?>>
    implements AuthNotifier {
  _SimpleAuthNotifier(UserModel user) : super(AsyncValue.data(user));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _SimpleSettingsNotifier extends StateNotifier<AppSettings>
    implements SettingsNotifier {
  _SimpleSettingsNotifier() : super(const AppSettings());

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeOrganizationRepository implements OrganizationRepository {
  final Map<String, OrganizationModel> _orgs;

  _FakeOrganizationRepository(List<OrganizationModel> orgs)
      : _orgs = {for (final o in orgs) o.id: o};

  @override
  Future<OrganizationModel?> getOrganizationById(String id) async => _orgs[id];

  @override
  Stream<OrganizationModel?> streamOrganizationById(String id) =>
      Stream.value(_orgs[id]);

  @override
  Stream<List<OrganizationModel>> getOrganizations() =>
      Stream.value(_orgs.values.toList());

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAuthService implements AuthService {
  @override
  Future<String> getActiveOrganizationId() async => '';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final presidentUser = UserModel(
    uid: 'pres-1',
    displayName: 'Chief Emeka',
    email: 'president@udoka.org',
    phoneNumber: '+2348012345678',
    role: UserRole.president,
    organizationId: 'org-new',
    branchId: 'branch-1',
    branchName: 'Abuja Branch',
    createdAt: DateTime(2025, 1, 1),
  );

  final newOrgWithoutBank = OrganizationModel(
    id: 'org-new',
    name: 'Udoka Age Grade',
    slug: 'udoka-age-grade',
    createdAt: DateTime(2025, 1, 1),
    updatedAt: DateTime(2025, 1, 1),
  );

  final otherOrgWithBank = OrganizationModel(
    id: 'org-other',
    name: 'Other Union',
    slug: 'other-union',
    bankName: 'Zenith Bank',
    accountNumber: '1234567890',
    accountName: 'Other Union Central',
    createdAt: DateTime(2025, 1, 1),
    updatedAt: DateTime(2025, 1, 1),
  );

  final branchWithoutBank = BranchModel(
    id: 'branch-1',
    organizationId: 'org-new',
    name: 'Abuja Branch',
    city: 'Abuja',
    state: 'FCT',
    createdAt: DateTime(2025, 1, 1),
    updatedAt: DateTime(2025, 1, 1),
  );

  final branchWithBank = branchWithoutBank.copyWith(
    id: 'branch-2',
    name: 'Lagos Branch',
    bankName: 'Access Bank',
    accountNumber: '0987654321',
    accountName: 'Udoka Age Grade Lagos Branch',
  );

  test(
      'currentOrganizationProvider does not hijack to another org when user org has no bank yet',
      () async {
    final container = ProviderContainer(
      overrides: [
        authProvider.overrideWith((ref) => _SimpleAuthNotifier(presidentUser)),
        organizationIdProvider.overrideWith((ref) async => 'org-new'),
        organizationRepositoryProvider.overrideWithValue(
          _FakeOrganizationRepository([otherOrgWithBank, newOrgWithoutBank]),
        ),
        authServiceProvider.overrideWithValue(_FakeAuthService()),
      ],
    );
    addTearDown(container.dispose);

    final resolved = await container.read(currentOrganizationProvider.future);
    expect(resolved?.id, 'org-new');
    expect(resolved?.name, 'Udoka Age Grade');
  });

  testWidgets(
      'SettingsScreen displays Branch Receiving Bank for President and opens EditBranchBankDialog',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith((ref) => _SimpleAuthNotifier(presidentUser)),
          settingsProvider.overrideWith((ref) => _SimpleSettingsNotifier()),
          currentOrganizationProvider
              .overrideWith((ref) => Stream.value(newOrgWithoutBank)),
          currentBranchProvider
              .overrideWith((ref) => Stream.value(branchWithoutBank)),
        ],
        child: const MaterialApp(
          home: SettingsScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Branch Receiving Bank'), findsOneWidget);
    expect(find.text('Abuja Branch • Branch dues account'), findsOneWidget);
    expect(find.text('Configure Branch Bank Account'), findsOneWidget);

    await tester.tap(find.text('Configure Branch Bank Account'));
    await tester.pumpAndSettle();

    expect(find.byType(EditBranchBankDialog), findsOneWidget);
    expect(find.text('Abuja Branch Bank Details'), findsOneWidget);
  });

  testWidgets(
      'OrganizationBranchesSheet shows Bank Set and No Bank when org has no bank',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          branchesStreamFamily('org-new').overrideWith(
            (ref) => Stream.value([branchWithBank, branchWithoutBank]),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: OrganizationBranchesSheet(
              organization: newOrgWithoutBank,
              onAddBranch: () {},
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    expect(find.text('Bank Set'), findsOneWidget);
    expect(find.text('No Bank'), findsOneWidget);
  });

  testWidgets(
      'OrganizationBranchesSheet shows Org Bank fallback when org has bank configured',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          branchesStreamFamily('org-other').overrideWith(
            (ref) => Stream.value([branchWithoutBank]),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: OrganizationBranchesSheet(
              organization: otherOrgWithBank,
              onAddBranch: () {},
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    expect(find.text('Org Bank'), findsOneWidget);
    expect(find.text('No Bank'), findsNothing);
  });
}
