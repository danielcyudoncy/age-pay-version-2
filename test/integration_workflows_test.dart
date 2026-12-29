import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:cls/core/constants/enums.dart';
import 'package:cls/features/auth/models/user_model.dart';
import 'package:cls/features/auth/controllers/auth_provider.dart';
import 'package:cls/features/members/models/member_model.dart';
import 'package:cls/features/payments/models/payment_model.dart';
import 'package:cls/features/obligations/models/obligation_model.dart';
import 'package:cls/features/levies/models/levy_model.dart';
import 'package:cls/features/expenses/models/expense_model.dart';
import 'package:cls/features/receipts/models/receipt_model.dart';
import 'package:cls/features/members/repositories/member_repository.dart';
import 'package:cls/features/payments/repositories/payment_repository.dart';
import 'package:cls/features/obligations/repositories/obligation_repository.dart';
import 'package:cls/features/levies/repositories/levy_repository.dart';
import 'package:cls/features/expenses/repositories/expense_repository.dart';
import 'package:cls/features/receipts/repositories/receipt_repository.dart';
import 'package:cls/features/auth/services/auth_service.dart';
import 'package:cls/features/notifications/services/notification_service.dart';
import 'package:cls/features/dashboard/controllers/member_dashboard_provider.dart';
import 'package:cls/features/dashboard/controllers/treasurer_dashboard_provider.dart';
import 'package:cls/features/obligations/controllers/obligation_provider.dart';
import 'package:cls/features/levies/controllers/levy_provider.dart'
    as levy_provider;
import 'package:cls/features/expenses/controllers/expense_provider.dart';
import 'package:cls/features/receipts/controllers/receipt_provider.dart';
import 'package:cls/features/notifications/controllers/notification_provider.dart';
import 'package:cls/features/levies/views/create_levy_screen.dart';
import 'package:cls/features/expenses/views/expense_list_screen.dart';
import 'package:cls/features/reports/views/reports_screen.dart';
import 'package:cls/features/receipts/views/receipt_list_screen.dart';
import 'package:cls/features/notifications/views/notifications_screen.dart';
import 'package:cls/features/dashboard/views/home_router.dart';
import 'package:cls/features/dashboard/views/treasurer_dashboard.dart';
import 'package:cls/features/dashboard/views/president_dashboard.dart';
import 'package:cls/features/obligations/views/member_obligations_screen.dart';
import 'package:cls/features/payments/views/payment_history_screen.dart';
import 'package:cls/features/admin/controllers/admin_provider.dart';
import 'package:cls/features/national/controllers/national_provider.dart';

void main() {
  final now = DateTime.now();

  final testMember = MemberModel(
    id: 'member-1',
    userId: 'user-1',
    fullName: 'Test Member',
    email: 'member@test.com',
    phoneNumber: '08012345678',
    dateOfBirth: DateTime(1990, 1, 1),
    joinedDate: DateTime(2020, 1, 1),
    createdAt: now,
    updatedAt: now,
  );

  final memberUser = UserModel(
    uid: 'user-1',
    organizationId: 'user-1',
    email: 'member@test.com',
    displayName: 'Test Member',
    phoneNumber: '08012345678',
    role: UserRole.member,
    createdAt: now,
  );

  final treasurerUser = UserModel(
    uid: 'user-2',
    organizationId: 'user-2',
    email: 'treas@test.com',
    displayName: 'Test Treasurer',
    phoneNumber: '08012345678',
    role: UserRole.treasurer,
    createdAt: now,
  );

  final presidentUser = UserModel(
    uid: 'user-3',
    organizationId: 'user-3',
    email: 'pres@test.com',
    displayName: 'Test President',
    phoneNumber: '08012345678',
    role: UserRole.president,
    createdAt: now,
  );

  final testPayment = PaymentModel(
    id: 'pay-1',
    memberId: 'user-1',
    amount: 5000,
    method: PaymentMethod.cash,
    status: PaymentStatus.approved,
    allocations: const [],
    createdAt: now,
  );

  final testObligation = ObligationModel(
    id: 'obl-1',
    memberId: 'user-1',
    levyId: 'levy-1',
    type: ObligationType.monthlyDue,
    title: 'Monthly Due',
    description: 'Test obligation',
    amount: 10000,
    paidAmount: 5000,
    outstandingBalance: 5000,
    status: ObligationStatus.partial,
    dueDate: now.add(const Duration(days: 30)),
    createdAt: now,
  );

  final testLevy = LevyModel(
    id: 'levy-1',
    title: 'Monthly Due',
    description: 'Test levy',
    type: ObligationType.monthlyDue,
    amountPerMember: 10000,
    dueDate: now.add(const Duration(days: 30)),
    createdBy: 'user-2',
    createdAt: now,
    updatedAt: now,
  );

  final testExpense = ExpenseModel(
    id: 'exp-1',
    title: 'Office Rent',
    description: 'Test expense',
    amount: 2000,
    category: ExpenseCategory.administration,
    createdBy: 'user-2',
    expenseDate: now,
    createdAt: now,
    updatedAt: now,
  );

  final testReceipt = ReceiptModel(
    id: 'rec-1',
    receiptNumber: 'REC-001',
    paymentId: 'pay-1',
    memberId: 'user-1',
    memberName: 'Test Member',
    amount: 5000,
    method: PaymentMethod.cash,
    paymentDate: now,
    allocatedObligations: const [],
    createdAt: now,
  );

  List<Override> buildOverrides(UserModel? user) => [
    authServiceProvider.overrideWithValue(_MockAuth(user)),
    authProvider.overrideWith((ref) {
      final notifier = AuthNotifier(ref.watch(authServiceProvider));
      notifier.state = AsyncValue.data(user);
      return notifier;
    }),
    currentOrganizationProvider.overrideWith((ref) => Stream.value(null)),
    activeExecutiveScopeProvider.overrideWith((ref) => ExecutiveScope.branch),
    memberRepositoryProvider.overrideWithValue(_MockMemberRepo(testMember)),
    paymentRepositoryProvider.overrideWithValue(_MockPaymentRepo(testPayment)),
    obligationRepositoryProvider.overrideWithValue(
      _MockObligationRepo(testObligation),
    ),
    levy_provider.obligationRepositoryProvider.overrideWithValue(
      _MockObligationRepo(testObligation),
    ),
    levy_provider.levyRepositoryProvider.overrideWithValue(
      _MockLevyRepo(testLevy),
    ),
    levy_provider.levyCreationProvider.overrideWith(
      (ref) => _MockLevyCreationNotifier(),
    ),
    expenseRepositoryProvider.overrideWithValue(_MockExpenseRepo(testExpense)),
    receiptRepositoryProvider.overrideWithValue(_MockReceiptRepo(testReceipt)),
    notificationServiceProvider.overrideWithValue(_MockNotificationService()),
  ];

  Future<void> pumpApp(WidgetTester tester, UserModel? user) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: buildOverrides(user),
        child: const MaterialApp(
          home: HomeRouter(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  testWidgets('member end-to-end flow', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1080, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await pumpApp(tester, memberUser);

    expect(find.text('Dashboard'), findsOneWidget);
    expect(find.text('Total Paid'), findsOneWidget);
    expect(find.text('Total Outstanding'), findsOneWidget);

    // Scroll the list to reveal quick actions
    await tester.fling(
      find.byType(ListView).first,
      const Offset(0, -300),
      1000,
    );
    await tester.pumpAndSettle();

    final quickAction = find.text('View Obligations').first;
    await tester.ensureVisible(quickAction);
    await tester.pumpAndSettle();
    await tester.tap(quickAction);
    await tester.pumpAndSettle();

    expect(find.byType(MemberObligationsScreen), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.fling(
      find.byType(ListView).first,
      const Offset(0, -300),
      1000,
    );
    await tester.pumpAndSettle();

    final historyAction = find.text('View History').first;
    await tester.ensureVisible(historyAction);
    await tester.pumpAndSettle();
    await tester.tap(historyAction);
    await tester.pumpAndSettle();

    expect(find.byType(PaymentHistoryScreen), findsOneWidget);
  });

  testWidgets('treasurer end-to-end flow', (WidgetTester tester) async {
    await pumpApp(tester, treasurerUser);

    expect(find.byType(TreasurerDashboard), findsOneWidget);
    expect(find.text('Total Collected'), findsOneWidget);
    expect(find.text('Total Outstanding'), findsOneWidget);

    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(
      MaterialPageRoute(
        builder: (_) => CreateLevyScreen(
          creatorId: treasurerUser.uid,
          memberIds: const ['member-1'],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Create New Levy'), findsOneWidget);

    navigator.push(
      MaterialPageRoute(
        builder: (_) => ExpenseListScreen(currentUserId: treasurerUser.uid),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Expenses'), findsOneWidget);
    expect(find.text('Add Expense'), findsOneWidget);
  });

  testWidgets('president end-to-end flow', (WidgetTester tester) async {
    await pumpApp(tester, presidentUser);

    expect(find.byType(PresidentDashboard), findsOneWidget);

    await tester.fling(
      find.byType(ListView).first,
      const Offset(0, -800),
      1000,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    final allTexts = tester.allWidgets
        .whereType<Text>()
        .map((w) => w.data ?? '')
        .toList();
    expect(
      allTexts.any(
        (t) =>
            t.contains('Revenue by Payment Method') ||
            t.contains('Collections by Method') ||
            t.contains('Monthly Collections') ||
            t.contains('Treasury & Membership Health'),
      ),
      isTrue,
    );

    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(MaterialPageRoute(builder: (_) => const ReportsScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Reports'), findsOneWidget);
    expect(find.text('Member Statement'), findsOneWidget);
  });

  testWidgets('reports and receipts flow', (WidgetTester tester) async {
    await pumpApp(tester, memberUser);

    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(MaterialPageRoute(builder: (_) => const ReportsScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Reports'), findsOneWidget);

    navigator.push(
      MaterialPageRoute(
        builder: (_) => const ReceiptListScreen(memberId: 'member-1'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('My Receipts'), findsOneWidget);
  });

  testWidgets('notifications screen', (WidgetTester tester) async {
    await pumpApp(tester, memberUser);

    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(
      MaterialPageRoute(
        builder: (_) => NotificationsScreen(currentUser: memberUser),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Notifications'), findsOneWidget);
    expect(find.text('No notifications yet'), findsOneWidget);
  });
}

// ---------------------------------------------------------------------------
// Mocks
// ---------------------------------------------------------------------------

class _MockAuth implements AuthService {
  final UserModel? _user;
  _MockAuth(this._user);

  @override
  Future<UserModel?> getCurrentUser() async => _user;

  @override
  Future<void> signOut() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MockLevyCreationNotifier
    extends StateNotifier<levy_provider.LevyCreationState>
    implements levy_provider.LevyCreationNotifier {
  _MockLevyCreationNotifier()
      : super(const levy_provider.LevyCreationState());

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MockMemberRepo implements MemberRepository {
  final MemberModel _member;
  _MockMemberRepo(this._member);

  @override
  Stream<List<MemberModel>> getMembers({String? organizationId}) =>
      Stream.value([_member]);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MockPaymentRepo implements PaymentRepository {
  final PaymentModel _payment;
  _MockPaymentRepo(this._payment);

  @override
  Stream<List<PaymentModel>> getMemberPayments(String memberId) =>
      Stream.value([_payment]);

  @override
  Stream<List<PaymentModel>> getPendingPayments({String? organizationId}) =>
      Stream.value([]);

  @override
  Stream<List<PaymentModel>> getAllPayments({String? organizationId}) =>
      Stream.value([_payment]);

  @override
  Future<PaymentModel?> getPaymentById(String id) async => _payment;

  @override
  Future<String> createPayment(PaymentModel payment) async => 'pay-1';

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
  final ObligationModel _obligation;
  _MockObligationRepo(this._obligation);

  @override
  Stream<List<ObligationModel>> getAllObligations({String? organizationId}) =>
      Stream.value([_obligation]);

  @override
  Stream<List<ObligationModel>> getMemberObligations(String memberId) =>
      Stream.value([_obligation]);

  @override
  Stream<List<ObligationModel>> getMemberActiveObligations(String memberId) =>
      Stream.value([_obligation]);

  @override
  Stream<List<ObligationModel>> getLevyObligations(String levyId) =>
      Stream.value([_obligation]);

  @override
  Future<ObligationModel?> getObligationById(String id) async => _obligation;

  @override
  Future<String> createObligation(ObligationModel obligation) async => 'obl-1';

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
  final LevyModel _levy;
  _MockLevyRepo(this._levy);

  @override
  Stream<List<LevyModel>> getActiveLevies({String? organizationId}) =>
      Stream.value([_levy]);

  @override
  Stream<List<LevyModel>> getAllLevies({String? organizationId}) =>
      Stream.value([_levy]);

  @override
  Future<LevyModel?> getLevyById(String id) async => _levy;

  @override
  Future<String> createLevy(LevyModel levy) async => 'levy-1';

  @override
  Future<void> updateLevy(LevyModel levy) async {}

  @override
  Future<void> deactivateLevy(String id) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MockExpenseRepo implements ExpenseRepository {
  final ExpenseModel _expense;
  _MockExpenseRepo(this._expense);

  @override
  Stream<List<ExpenseModel>> getExpenses({String? organizationId}) =>
      Stream.value([_expense]);

  @override
  Stream<List<ExpenseModel>> getExpensesByDateRange(
    DateTime start,
    DateTime end, {
    String? organizationId,
  }) => Stream.value([_expense]);

  @override
  Future<ExpenseModel?> getExpenseById(String id) async => _expense;

  @override
  Future<String> createExpense(ExpenseModel expense) async => 'exp-1';

  @override
  Future<void> updateExpense(ExpenseModel expense) async {}

  @override
  Future<void> deleteExpense(String id) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MockReceiptRepo implements ReceiptRepository {
  final ReceiptModel _receipt;
  _MockReceiptRepo(this._receipt);

  @override
  Stream<List<ReceiptModel>> getMemberReceipts(String memberId) =>
      Stream.value([_receipt]);

  @override
  Stream<List<ReceiptModel>> getReceiptsByDateRange(
    DateTime start,
    DateTime end, {
    String? organizationId,
  }) => Stream.value([_receipt]);

  @override
  Future<ReceiptModel?> getReceiptById(String id) async => _receipt;

  @override
  Future<ReceiptModel?> getReceiptByPaymentId(String paymentId) async =>
      _receipt;

  @override
  Future<String> createReceipt(ReceiptModel receipt) async => 'rec-1';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MockNotificationService implements NotificationService {
  @override
  Stream<RemoteMessage> get onForegroundMessage =>
      const Stream<RemoteMessage>.empty();

  @override
  Stream<RemoteMessage> get onMessageOpenedApp =>
      const Stream<RemoteMessage>.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
