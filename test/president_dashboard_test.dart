// test/president_dashboard_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:cls/core/constants/enums.dart';
import 'package:cls/features/expenses/models/expense_model.dart';
import 'package:cls/features/levies/models/levy_model.dart';
import 'package:cls/features/members/models/member_model.dart';
import 'package:cls/features/obligations/models/obligation_model.dart';
import 'package:cls/features/payments/models/payment_model.dart';
import 'package:cls/features/expenses/repositories/expense_repository.dart';
import 'package:cls/features/levies/repositories/levy_repository.dart';
import 'package:cls/features/members/repositories/member_repository.dart';
import 'package:cls/features/obligations/repositories/obligation_repository.dart';
import 'package:cls/features/payments/repositories/payment_repository.dart';
import 'package:cls/features/auth/services/auth_service.dart';
import 'package:cls/features/auth/models/user_model.dart';
import 'package:cls/features/auth/controllers/auth_provider.dart';
import 'package:cls/features/dashboard/views/president_dashboard.dart';
import 'package:cls/features/dashboard/widgets/dashboard_app_bar_actions.dart';
import 'package:cls/features/expenses/controllers/expense_provider.dart';
import 'package:cls/features/levies/controllers/levy_provider.dart'
    hide obligationRepositoryProvider;
import 'package:cls/features/obligations/controllers/obligation_provider.dart';
import 'package:cls/features/dashboard/controllers/member_dashboard_provider.dart';
import 'package:cls/features/dashboard/controllers/treasurer_dashboard_provider.dart'
    hide
        LevyCollectionSummary,
        MemberArrears,
        RecentPaymentItem,
        TreasurerDashboardData;

class _MockAuthService implements AuthService {
  final UserModel? user;
  _MockAuthService(this.user);

  @override
  Future<UserModel?> getCurrentUser() async {
    if (user == null) throw Exception('Auth error');
    return user;
  }

  @override
  Stream<List<UserModel>> getPendingRegistrations(
    String organizationId, {
    String? branchId,
    bool isNationalExecutive = false,
  }) =>
      Stream.value([]);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MockPaymentRepo implements PaymentRepository {
  final List<PaymentModel> payments;
  final bool shouldThrow;

  _MockPaymentRepo({this.payments = const [], this.shouldThrow = false});

  @override
  Stream<List<PaymentModel>> getAllPayments({String? organizationId}) {
    if (shouldThrow) return Stream.error(Exception('Payment error'));
    return Stream.value(payments);
  }

  @override
  Stream<List<PaymentModel>> getMemberPayments(String memberId) =>
      Stream.value(payments.where((p) => p.memberId == memberId).toList());

  @override
  Stream<List<PaymentModel>> getPendingPayments({String? organizationId}) =>
      Stream.value(
        payments.where((p) => p.status == PaymentStatus.pending).toList(),
      );

  @override
  Future<String> createPayment(PaymentModel p) async => 'p1';

  @override
  Future<PaymentModel?> getPaymentById(String id) async => null;

  @override
  Future<void> updatePaymentStatus(
    String id, {
    required PaymentStatus status,
    String? verifiedBy,
    DateTime? verifiedAt,
    String? receiptUrl,
  }) async {}

  @override
  Future<void> updatePaymentAllocations(
    String id,
    List<PaymentAllocationModel> allocations,
  ) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MockObligationRepo implements ObligationRepository {
  final List<ObligationModel> obligations;
  final bool shouldThrow;

  _MockObligationRepo({this.obligations = const [], this.shouldThrow = false});

  @override
  Stream<List<ObligationModel>> getAllObligations({String? organizationId}) {
    if (shouldThrow) return Stream.error(Exception('Obligation error'));
    return Stream.value(obligations);
  }

  @override
  Stream<List<ObligationModel>> getMemberObligations(String memberId) =>
      Stream.value(obligations.where((o) => o.memberId == memberId).toList());

  @override
  Stream<List<ObligationModel>> getMemberActiveObligations(String memberId) =>
      Stream.value(
        obligations
            .where(
              (o) =>
                  o.memberId == memberId &&
                  (o.status == ObligationStatus.unpaid ||
                      o.status == ObligationStatus.partial),
            )
            .toList(),
      );

  @override
  Stream<List<ObligationModel>> getLevyObligations(String levyId) =>
      Stream.value(obligations.where((o) => o.levyId == levyId).toList());

  @override
  Future<ObligationModel?> getObligationById(String id) async => null;

  @override
  Future<String> createObligation(ObligationModel obligation) async => '';

  @override
  Future<void> updateObligationStatus(
    String id, {
    double? paidAmount,
    double? outstandingBalance,
    ObligationStatus? status,
    DateTime? settledAt,
  }) async {}

  @override
  Future<void> batchCreateObligations(
    List<ObligationModel> obligations,
  ) async {}

  @override
  Future<void> batchCreateFromMaps(List<Map<String, dynamic>> maps) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MockLevyRepo implements LevyRepository {
  final List<LevyModel> levies;
  final bool shouldThrow;

  _MockLevyRepo({this.levies = const [], this.shouldThrow = false});

  @override
  Stream<List<LevyModel>> getActiveLevies({String? organizationId}) {
    if (shouldThrow) return Stream.error(Exception('Levy error'));
    return Stream.value(levies.where((l) => l.isActive).toList());
  }

  @override
  Stream<List<LevyModel>> getAllLevies({String? organizationId}) =>
      Stream.value(levies);

  @override
  Future<LevyModel?> getLevyById(String id) async => null;

  @override
  Future<String> createLevy(LevyModel levy) async => '';

  @override
  Future<void> updateLevy(LevyModel levy) async {}

  @override
  Future<void> deactivateLevy(String id) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MockExpenseRepo implements ExpenseRepository {
  final List<ExpenseModel> expenses;
  final bool shouldThrow;

  _MockExpenseRepo({this.expenses = const [], this.shouldThrow = false});

  @override
  Stream<List<ExpenseModel>> getExpenses({String? organizationId}) {
    if (shouldThrow) return Stream.error(Exception('Expense error'));
    return Stream.value(expenses);
  }

  @override
  Stream<List<ExpenseModel>> getExpensesByDateRange(
    DateTime start,
    DateTime end, {
    String? organizationId,
  }) => Stream.value(expenses);

  @override
  Future<ExpenseModel?> getExpenseById(String id) async => null;

  @override
  Future<String> createExpense(ExpenseModel expense) async => '';

  @override
  Future<void> updateExpense(ExpenseModel expense) async {}

  @override
  Future<void> deleteExpense(String id) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MockMemberRepo implements MemberRepository {
  final List<MemberModel> members;
  final bool shouldThrow;

  _MockMemberRepo({this.members = const [], this.shouldThrow = false});

  @override
  Stream<List<MemberModel>> getMembers({String? organizationId}) {
    if (shouldThrow) return Stream.error(Exception('Member error'));
    return Stream.value(members);
  }

  @override
  Future<MemberModel?> getMemberById(String id) async => null;

  @override
  Future<MemberModel?> getMemberByUserId(String userId) async => null;

  @override
  Future<String> createMember(MemberModel member) async => '';

  @override
  Future<void> updateMember(MemberModel member) async {}

  @override
  Future<void> deleteMember(String id) async {}

  @override
  Future<List<MemberModel>> searchMembers(
    String query, {
    String? organizationId,
  }) async => [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final testUser = UserModel(
    uid: 'p1',
    organizationId: 'p1',
    email: 'president@test.com',
    displayName: 'Test President',
    phoneNumber: '08000000000',
    role: UserRole.president,
    createdAt: DateTime.now(),
  );

  final testDate = DateTime(2026, 6, 15);

  final testMembers = [
    MemberModel(
      id: 'mem1',
      userId: 'm1',
      fullName: 'John Doe',
      email: 'john@test.com',
      phoneNumber: '0801',
      dateOfBirth: DateTime(1990),
      joinedDate: DateTime(2020),
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    ),
    MemberModel(
      id: 'mem2',
      userId: 'm2',
      fullName: 'Jane Smith',
      email: 'jane@test.com',
      phoneNumber: '0802',
      dateOfBirth: DateTime(1995),
      joinedDate: DateTime(2021),
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    ),
  ];

  final testPayments = [
    PaymentModel(
      id: 'p1',
      memberId: 'm1',
      amount: 5000,
      method: PaymentMethod.cash,
      status: PaymentStatus.approved,
      allocations: [],
      createdAt: DateTime(2026, 6, 10),
    ),
    PaymentModel(
      id: 'p2',
      memberId: 'm2',
      amount: 10000,
      method: PaymentMethod.online,
      status: PaymentStatus.approved,
      allocations: [],
      createdAt: DateTime(2026, 6, 5),
    ),
    PaymentModel(
      id: 'p3',
      memberId: 'm1',
      amount: 3000,
      method: PaymentMethod.bankTransfer,
      status: PaymentStatus.pending,
      allocations: [],
      createdAt: DateTime(2026, 5, 20),
    ),
  ];

  final testObligations = [
    ObligationModel(
      id: 'o1',
      memberId: 'm1',
      levyId: 'l1',
      type: ObligationType.monthlyDue,
      title: 'June Monthly Due',
      description: '',
      amount: 5000,
      paidAmount: 5000,
      outstandingBalance: 0,
      status: ObligationStatus.paid,
      dueDate: testDate,
      createdAt: DateTime.now(),
    ),
    ObligationModel(
      id: 'o2',
      memberId: 'm1',
      levyId: 'l2',
      type: ObligationType.specialLevy,
      title: 'Project Fund',
      description: '',
      amount: 10000,
      paidAmount: 5000,
      outstandingBalance: 5000,
      status: ObligationStatus.partial,
      dueDate: testDate,
      createdAt: DateTime.now(),
    ),
    ObligationModel(
      id: 'o3',
      memberId: 'm2',
      levyId: 'l1',
      type: ObligationType.monthlyDue,
      title: 'June Monthly Due',
      description: '',
      amount: 5000,
      paidAmount: 0,
      outstandingBalance: 5000,
      status: ObligationStatus.unpaid,
      dueDate: testDate,
      createdAt: DateTime.now(),
    ),
  ];

  final testLevies = [
    LevyModel(
      id: 'l1',
      title: 'June Monthly Due',
      description: '',
      type: ObligationType.monthlyDue,
      amountPerMember: 5000,
      dueDate: testDate,
      createdBy: 'admin',
      isActive: true,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    ),
    LevyModel(
      id: 'l2',
      title: 'Project Fund',
      description: '',
      type: ObligationType.specialLevy,
      amountPerMember: 10000,
      dueDate: testDate,
      createdBy: 'admin',
      isActive: true,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    ),
  ];

  final testExpenses = [
    ExpenseModel(
      id: 'e1',
      title: 'Stationery',
      description: '',
      amount: 2000,
      category: ExpenseCategory.administration,
      createdBy: 't1',
      expenseDate: testDate,
      status: ExpenseStatus.approved,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    ),
    ExpenseModel(
      id: 'e2',
      title: 'Party Supplies',
      description: '',
      amount: 5000,
      category: ExpenseCategory.events,
      createdBy: 't1',
      expenseDate: testDate.subtract(const Duration(days: 2)),
      status: ExpenseStatus.approved,
      createdAt: DateTime.now().subtract(const Duration(days: 2)),
      updatedAt: DateTime.now().subtract(const Duration(days: 2)),
    ),
    ExpenseModel(
      id: 'e3',
      title: 'Pending Laptop Requisition',
      description: 'Pending requisition awaiting sign-offs',
      amount: 50000,
      category: ExpenseCategory.projects,
      createdBy: 't1',
      expenseDate: testDate,
      status: ExpenseStatus.pendingApproval,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    ),
  ];

  Widget buildDashboard({
    List<PaymentModel> payments = const [],
    List<ObligationModel> obligations = const [],
    List<LevyModel> levies = const [],
    List<ExpenseModel> expenses = const [],
    List<MemberModel> members = const [],
    bool paymentThrow = false,
    bool obligationThrow = false,
    bool levyThrow = false,
    bool expenseThrow = false,
    bool memberThrow = false,
    bool authThrow = false,
    AsyncValue<UserModel?>? authState,
  }) {
    final mockPaymentRepo = _MockPaymentRepo(
      payments: payments,
      shouldThrow: paymentThrow,
    );
    final mockObligationRepo = _MockObligationRepo(
      obligations: obligations,
      shouldThrow: obligationThrow,
    );
    final mockLevyRepo = _MockLevyRepo(levies: levies, shouldThrow: levyThrow);
    final mockExpenseRepo = _MockExpenseRepo(
      expenses: expenses,
      shouldThrow: expenseThrow,
    );
    final mockMemberRepo = _MockMemberRepo(
      members: members,
      shouldThrow: memberThrow,
    );
    final mockAuthService = _MockAuthService(authThrow ? null : testUser);

    return ProviderScope(
      overrides: [
        authServiceProvider.overrideWith((ref) => mockAuthService),
        authProvider.overrideWith((ref) {
          final notifier = AuthNotifier(ref.watch(authServiceProvider));
          if (authState != null) {
            notifier.state = authState;
          } else if (authThrow) {
            notifier.state = AsyncValue.error(
              Exception('Auth error'),
              StackTrace.current,
            );
          } else {
            notifier.state = AsyncValue.data(testUser);
          }
          return notifier;
        }),
        paymentRepositoryProvider.overrideWith((ref) => mockPaymentRepo),
        obligationRepositoryProvider.overrideWith((ref) => mockObligationRepo),
        levyRepositoryProvider.overrideWith((ref) => mockLevyRepo),
        expenseRepositoryProvider.overrideWith((ref) => mockExpenseRepo),
        memberRepositoryProvider.overrideWith((ref) => mockMemberRepo),
      ],
      child: MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(size: Size(800, 1200)),
          child: const PresidentDashboard(),
        ),
      ),
    );
  }

  group('PresidentDashboard', () {
    testWidgets('renders title and overview cards with correct totals', (
      tester,
    ) async {
      await tester.pumpWidget(
        buildDashboard(
          payments: testPayments,
          obligations: testObligations,
          levies: testLevies,
          expenses: testExpenses,
          members: testMembers,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(PresidentDashboard), findsOneWidget);
      expect(find.text('Total Members'), findsOneWidget);
      expect(find.text('Total Collections'), findsOneWidget);
      expect(find.text('Total Disbursed'), findsOneWidget);
      expect(find.text('Net Balance'), findsOneWidget);

      final allTexts = tester.allWidgets
          .whereType<Text>()
          .map((w) => w.data ?? '')
          .toList();
      expect(allTexts, contains('2'));
      expect(allTexts, contains('₦15,000'));
      expect(allTexts, contains('₦7,000'));
      expect(allTexts, contains('₦8,000'));
    });

    testWidgets(
      'unapproved/pending expenses are not counted as disbursed and do not reduce net balance',
      (tester) async {
        final onlyPendingExpenses = [
          ExpenseModel(
            id: 'exp_pending',
            title: 'Pending 57k Request',
            description: 'Awaiting executive sign-offs',
            amount: 57000,
            category: ExpenseCategory.administration,
            createdBy: 't1',
            expenseDate: testDate,
            status: ExpenseStatus.pendingApproval,
            createdAt: DateTime.now(),
            updatedAt: DateTime.now(),
          ),
        ];

        await tester.pumpWidget(
          buildDashboard(
            payments: [],
            obligations: [],
            levies: [],
            expenses: onlyPendingExpenses,
            members: testMembers,
          ),
        );
        await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

        final allTexts = tester.allWidgets
            .whereType<Text>()
            .map((w) => w.data ?? '')
            .toList();
        // Total Disbursed should be 0, Net Balance should be 0 (not -57,000)
        expect(allTexts, contains('₦0'));
        expect(allTexts, isNot(contains('-₦57,000')));
        expect(
          find.descendant(
            of: find.widgetWithText(Card, 'Total Disbursed'),
            matching: find.text('₦0'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.widgetWithText(Card, 'Net Balance'),
            matching: find.text('₦0'),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets('shows monthly collections list (ListView widget present)', (
      tester,
    ) async {
      await tester.pumpWidget(
        buildDashboard(
          payments: testPayments,
          obligations: testObligations,
          levies: testLevies,
          expenses: testExpenses,
          members: testMembers,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(ListView), findsWidgets);
      expect(find.text('Monthly Collections (Last 12 Months)'), findsNothing);
    });

    testWidgets('shows collections by method chart (PieChart widget present)', (
      tester,
    ) async {
      await tester.pumpWidget(
        buildDashboard(
          payments: testPayments,
          obligations: testObligations,
          levies: testLevies,
          expenses: testExpenses,
          members: testMembers,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // Scroll down to bring pie chart into viewport
      await tester.drag(find.byType(ListView), const Offset(0, -1000));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(PieChart), findsOneWidget);
      expect(find.text('Revenue by Payment Method'), findsOneWidget);
    });

    testWidgets('shows active levies list with progress bars', (tester) async {
      await tester.pumpWidget(
        buildDashboard(
          payments: testPayments,
          obligations: testObligations,
          levies: testLevies,
          expenses: testExpenses,
          members: testMembers,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // Scroll down to bring active levies into viewport
      await tester.drag(find.byType(ListView), const Offset(0, -800));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Active Levies & Projects'), findsOneWidget);
      expect(find.text('June Monthly Due'), findsOneWidget);
      expect(find.text('Project Fund'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsWidgets);
      expect(find.textContaining('%'), findsWidgets);
    });

    testWidgets('shows recent expenses list', (tester) async {
      await tester.pumpWidget(
        buildDashboard(
          payments: testPayments,
          obligations: testObligations,
          levies: testLevies,
          expenses: testExpenses,
          members: testMembers,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // Scroll down to bring recent expenses into viewport
      await tester.drag(find.byType(ListView), const Offset(0, -1000));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Recent Disbursed Expenses'), findsOneWidget);

      final allTexts = tester.allWidgets
          .whereType<Text>()
          .map((w) => w.data ?? '')
          .toList();
      expect(allTexts, contains('Stationery'));
      expect(allTexts, contains('Party Supplies'));
      expect(allTexts.any((t) => t.contains('₦2,000')), isTrue);
      expect(allTexts.any((t) => t.contains('₦5,000')), isTrue);
    });

    testWidgets('shows view reports option in quick actions dropdown', (tester) async {
      await tester.pumpWidget(
        buildDashboard(
          payments: testPayments,
          obligations: testObligations,
          levies: testLevies,
          expenses: testExpenses,
          members: testMembers,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // Open the Executive Quick Actions dropdown menu
      await tester.tap(find.text('Executive Quick Actions'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Reports'), findsOneWidget);
    });

    testWidgets('shows loading state initially', (tester) async {
      await tester.pumpWidget(
        buildDashboard(authState: const AsyncValue.loading()),
      );
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('shows error state with retry button', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authServiceProvider.overrideWith((ref) => _MockAuthService(null)),
            authProvider.overrideWith((ref) {
              final notifier = AuthNotifier(ref.watch(authServiceProvider));
              notifier.state = AsyncValue.error(
                Exception('Auth error'),
                StackTrace.current,
              );
              return notifier;
            }),
            paymentRepositoryProvider.overrideWith((ref) => _MockPaymentRepo()),
            obligationRepositoryProvider.overrideWith(
              (ref) => _MockObligationRepo(),
            ),
            levyRepositoryProvider.overrideWith((ref) => _MockLevyRepo()),
            expenseRepositoryProvider.overrideWith((ref) => _MockExpenseRepo()),
            memberRepositoryProvider.overrideWith((ref) => _MockMemberRepo()),
          ],
          child: MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(size: Size(800, 1200)),
              child: const PresidentDashboard(),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.textContaining('Auth error'), findsOneWidget);
      expect(find.widgetWithText(ElevatedButton, 'Retry'), findsOneWidget);
    });

    testWidgets('switches to Members tab with properly aligned scope title and members list', (
      tester,
    ) async {
      await tester.pumpWidget(
        buildDashboard(
          payments: testPayments,
          obligations: testObligations,
          levies: testLevies,
          expenses: testExpenses,
          members: testMembers,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // Tap Members on BottomNavigationBar
      await tester.tap(find.text('Members'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // Verify that DashboardScopeTitle is shown in the AppBar (clean executive title)
      expect(find.byType(DashboardScopeTitle), findsOneWidget);

      // Verify redundant/small text 'Members Directory' is NOT present
      expect(find.text('Members Directory'), findsNothing);

      // Verify the search field is present and aligned
      expect(
        find.widgetWithText(TextField, 'Search members by name or email...'),
        findsOneWidget,
      );

      // Verify member count label is displayed
      expect(find.text('All Registered Members (2)'), findsOneWidget);

      // Verify both members are rendered in list
      expect(find.text('John Doe'), findsOneWidget);
      expect(find.text('Jane Smith'), findsOneWidget);

      // Test searching
      await tester.enterText(
        find.byType(TextField),
        'jane',
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Search Results (1)'), findsOneWidget);
      expect(find.text('Total: 2'), findsOneWidget);
      expect(find.text('Jane Smith'), findsOneWidget);
      expect(find.text('John Doe'), findsNothing);
    });
  });
}
