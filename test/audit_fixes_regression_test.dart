import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cls/core/constants/enums.dart';
import 'package:cls/core/services/env_service.dart';
import 'package:cls/features/auth/repositories/co_founder_invitation_repository.dart';
import 'package:cls/features/expenses/models/expense_model.dart';
import 'package:cls/features/obligations/controllers/obligation_provider.dart';
import 'package:cls/features/obligations/models/obligation_model.dart';
import 'package:cls/features/payments/models/payment_model.dart';
import 'package:cls/features/receipts/models/receipt_model.dart';
import 'package:cls/features/reports/controllers/reports_provider.dart';
import 'package:cls/features/reports/widgets/expense_breakdown_report_widget.dart';
import 'package:cls/features/reports/widgets/financial_summary_report_widget.dart';

void main() {
  group('Multi-tenant financial models', () {
    test('PaymentModel stores and serializes organizationId and branchId', () {
      final payment = PaymentModel(
        id: 'p1',
        organizationId: 'org-alpha',
        branchId: 'branch-lagos',
        memberId: 'm1',
        amount: 5000,
        method: PaymentMethod.cash,
        status: PaymentStatus.approved,
        allocations: const [
          PaymentAllocationModel(obligationId: 'o1', amount: 5000),
        ],
        createdAt: DateTime(2026, 5, 1),
      );

      final map = payment.toFirestore();
      expect(map['organizationId'], 'org-alpha');
      expect(map['branchId'], 'branch-lagos');

      final updated = payment.copyWith(branchId: 'branch-abuja');
      expect(updated.organizationId, 'org-alpha');
      expect(updated.branchId, 'branch-abuja');
    });

    test('ReceiptModel stores and serializes organizationId and branchId', () {
      final receipt = ReceiptModel(
        id: 'r1',
        organizationId: 'org-alpha',
        branchId: 'branch-lagos',
        receiptNumber: 'RCP-100',
        paymentId: 'p1',
        memberId: 'm1',
        memberName: 'Ada Obi',
        amount: 5000,
        method: PaymentMethod.bankTransfer,
        paymentDate: DateTime(2026, 5, 1),
        allocatedObligations: const [],
        createdAt: DateTime(2026, 5, 1),
      );

      final map = receipt.toFirestore();
      expect(map['organizationId'], 'org-alpha');
      expect(map['branchId'], 'branch-lagos');
    });
  });

  group('ObligationFilterState & ObligationModel copyWith', () {
    test('ObligationFilterState preserves statusFilter and memberIdFilter across search updates', () {
      const initial = ObligationFilterState(
        statusFilter: ObligationStatus.unpaid,
        memberIdFilter: 'mem-1',
        searchQuery: '',
      );

      final searched = initial.copyWith(searchQuery: 'levy');
      expect(searched.statusFilter, ObligationStatus.unpaid);
      expect(searched.memberIdFilter, 'mem-1');
      expect(searched.searchQuery, 'levy');

      final clearedStatus = searched.copyWith(clearStatusFilter: true);
      expect(clearedStatus.statusFilter, isNull);
      expect(clearedStatus.memberIdFilter, 'mem-1');
    });

    test('ObligationModel.copyWith recalculates outstandingBalance and clears settledAt when unpaid', () {
      final paid = ObligationModel(
        id: 'o1',
        organizationId: 'org-1',
        memberId: 'm1',
        levyId: 'l1',
        type: ObligationType.monthlyDue,
        title: 'May Due',
        description: 'Monthly',
        amount: 10000,
        paidAmount: 10000,
        outstandingBalance: 0,
        status: ObligationStatus.paid,
        dueDate: DateTime(2026, 5, 1),
        createdAt: DateTime(2026, 5, 1),
        settledAt: DateTime(2026, 5, 2),
      );

      final partial = paid.copyWith(
        paidAmount: 4000,
        status: ObligationStatus.partial,
      );
      expect(partial.outstandingBalance, 6000);
      expect(partial.settledAt, isNull);
    });
  });

  group('Auth & Env utilities', () {
    test('normalizePhone strips 234 and 2340 prefixes accurately', () {
      expect(
        CoFounderInvitationRepository.normalizePhone('+234 0803 123 4567'),
        '08031234567',
      );
      expect(
        CoFounderInvitationRepository.normalizePhone('+2348031234567'),
        '08031234567',
      );
      expect(
        CoFounderInvitationRepository.normalizePhone('08031234567'),
        '08031234567',
      );
    });

    test('EnvService getters do not throw before dotenv initialization', () {
      expect(() => EnvService.firebaseApiKey, returnsNormally);
      expect(EnvService.zegoAppId, isA<int>());
    });
  });

  group('Report status filtering & integrity', () {
    final expenses = [
      ExpenseModel(
        id: 'e1',
        organizationId: 'org-1',
        title: 'Approved Generator Fuel',
        description: 'Fuel',
        amount: 12000,
        category: ExpenseCategory.administration,
        expenseDate: DateTime(2026, 5, 10),
        createdBy: 'u1',
        status: ExpenseStatus.approved,
        createdAt: DateTime(2026, 5, 10),
        updatedAt: DateTime(2026, 5, 10),
      ),
      ExpenseModel(
        id: 'e2',
        organizationId: 'org-1',
        title: 'Pending Hall Rent',
        description: 'Pending',
        amount: 99000,
        category: ExpenseCategory.events,
        expenseDate: DateTime(2026, 5, 11),
        createdBy: 'u1',
        status: ExpenseStatus.pendingApproval,
        createdAt: DateTime(2026, 5, 11),
        updatedAt: DateTime(2026, 5, 11),
      ),
      ExpenseModel(
        id: 'e3',
        organizationId: 'org-1',
        title: 'Rejected Catering',
        description: 'Rejected',
        amount: 55000,
        category: ExpenseCategory.meetingRefreshment,
        expenseDate: DateTime(2026, 5, 12),
        createdBy: 'u1',
        status: ExpenseStatus.rejected,
        createdAt: DateTime(2026, 5, 12),
        updatedAt: DateTime(2026, 5, 12),
      ),
    ];

    testWidgets('ExpenseBreakdownReportWidget only totals approved expenses', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ExpenseBreakdownReportWidget(
              request: ReportRequest(
                type: ReportType.expenseBreakdown,
                expenses: expenses,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('₦12,000'), findsWidgets);
      expect(find.text('Pending Hall Rent'), findsNothing);
      expect(find.text('Rejected Catering'), findsNothing);
    });

    testWidgets('FinancialSummaryReportWidget ignores unapproved expenses and does not fabricate cash', (tester) async {
      final paidWithoutPaymentObligation = ObligationModel(
        id: 'o-cleared',
        organizationId: 'org-1',
        memberId: 'm-1',
        levyId: 'l-1',
        type: ObligationType.monthlyDue,
        title: 'Cleared Arrears',
        description: 'Pre-system cleared',
        amount: 200000,
        paidAmount: 200000,
        outstandingBalance: 0,
        status: ObligationStatus.paid,
        dueDate: DateTime(2025, 1, 1),
        createdAt: DateTime(2025, 1, 1),
      );

      final approvedCashPayment = PaymentModel(
        id: 'p-real',
        organizationId: 'org-1',
        memberId: 'm-1',
        amount: 10000,
        method: PaymentMethod.cash,
        status: PaymentStatus.approved,
        allocations: const [],
        createdAt: DateTime(2026, 5, 10),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FinancialSummaryReportWidget(
              request: ReportRequest(
                type: ReportType.financialSummary,
                payments: [approvedCashPayment],
                expenses: expenses,
                obligations: [paidWithoutPaymentObligation],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Actual cash collection is ₦10,000 and approved expense is ₦12,000 (not ₦200k or ₦166k)
      expect(find.text('₦10,000'), findsWidgets);
      expect(find.text('₦12,000'), findsWidgets);
      expect(find.text('₦200,000'), findsNothing);
    });
  });
}
