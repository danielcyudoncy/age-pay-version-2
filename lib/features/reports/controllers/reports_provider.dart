import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../members/models/member_model.dart';
import '../../members/repositories/member_repository.dart';
import '../../levies/models/levy_model.dart';
import '../../levies/repositories/levy_repository.dart';
import '../../obligations/models/obligation_model.dart';
import '../../obligations/repositories/obligation_repository.dart';
import '../../payments/models/payment_model.dart';
import '../../payments/repositories/payment_repository.dart';
import '../../expenses/models/expense_model.dart';
import '../../expenses/repositories/expense_repository.dart';
import '../../fiscal_period/models/fiscal_period_model.dart';
import '../../fiscal_period/repositories/fiscal_period_repository.dart';
import '../../national/models/national_remittance_model.dart';
import '../../national/repositories/national_remittance_repository.dart';
import '../../meetings/models/meeting_model.dart';
import '../../meetings/repositories/meeting_repository.dart';
import '../../auth/controllers/auth_provider.dart';
import '../../national/controllers/national_provider.dart';
import '../../../core/constants/enums.dart';
import '../services/pdf_service.dart';

enum ReportType {
  memberStatement,
  levyReport,
  yearlySummary,
  expenseBreakdown,
  financialSummary,
  agmFinancialReport,
  secretariatAnnualReport,
}

final pdfServiceProvider = Provider<PdfService>((ref) => PdfService());

final selectedReportTypeProvider = StateProvider<ReportType?>((ref) => null);

final reportParamsProvider = StateProvider<Map<String, dynamic>>((ref) => {});

final reportsMemberRepositoryProvider = Provider<MemberRepository>((ref) {
  return MemberRepository();
});

final reportsLevyRepositoryProvider = Provider<LevyRepository>((ref) {
  return LevyRepository();
});

final reportsObligationRepositoryProvider = Provider<ObligationRepository>((ref) {
  return ObligationRepository();
});

final reportsPaymentRepositoryProvider = Provider<PaymentRepository>((ref) {
  return PaymentRepository();
});

final reportsExpenseRepositoryProvider = Provider<ExpenseRepository>((ref) {
  return ExpenseRepository();
});

final reportsRemittanceRepositoryProvider =
    Provider<NationalRemittanceRepository>((ref) {
  return NationalRemittanceRepository();
});

final reportsFiscalPeriodRepositoryProvider =
    Provider<FiscalPeriodRepository>((ref) {
  return FiscalPeriodRepository();
});

final reportsMembersStreamProvider =
    StreamProvider.autoDispose<List<MemberModel>>((ref) {
      final user = ref.watch(authProvider).valueOrNull;
      if (user == null) return const Stream.empty();
      final activeScope = ref.watch(activeExecutiveScopeProvider);
      final isNationalScope = activeScope == ExecutiveScope.national &&
          (user.nationalRole != null || user.role == UserRole.superAdmin);

      final orgFilter =
          user.role == UserRole.superAdmin ? null : user.organizationId;

      return ref
          .watch(reportsMemberRepositoryProvider)
          .getMembers(organizationId: orgFilter)
          .map((members) {
        final orgScoped = user.role == UserRole.superAdmin
            ? members
            : members
                .where((m) =>
                    (m.organizationId ?? '').isEmpty ||
                    m.organizationId == user.organizationId)
                .toList();
        if (isNationalScope) {
          return orgScoped
              .where((m) =>
                  m.isEnrolledInNational ||
                  m.nationalRole != null ||
                  m.branchId == 'national')
              .toList();
        }
        if (user.role == UserRole.superAdmin) {
          return orgScoped;
        }
        if (user.branchId != null && user.branchId!.isNotEmpty) {
          return orgScoped.where((m) => m.branchId == user.branchId).toList();
        }
        return orgScoped;
      });
    });

final reportsAllLeviesStreamProvider =
    StreamProvider.autoDispose<List<LevyModel>>((ref) {
      final user = ref.watch(authProvider).valueOrNull;
      if (user == null) return const Stream.empty();
      final activeScope = ref.watch(activeExecutiveScopeProvider);
      final isNationalScope = activeScope == ExecutiveScope.national &&
          (user.nationalRole != null || user.role == UserRole.superAdmin);

      final orgFilter =
          user.role == UserRole.superAdmin ? null : user.organizationId;

      return ref
          .watch(reportsLevyRepositoryProvider)
          .getAllLevies(organizationId: orgFilter)
          .map((levies) {
        return levies.where((l) {
          if (user.role != UserRole.superAdmin &&
              user.organizationId.isNotEmpty &&
              l.organizationId.isNotEmpty &&
              l.organizationId != user.organizationId) {
            return false;
          }
          if (isNationalScope) {
            return l.scope.trim().toLowerCase() == 'national';
          }
          if (user.role == UserRole.superAdmin) return true;
          if (l.scope.trim().toLowerCase() == 'national') return false;
          if (user.branchId != null &&
              user.branchId!.isNotEmpty &&
              l.branchId != null &&
              l.branchId!.isNotEmpty) {
            return l.branchId == user.branchId;
          }
          return true;
        }).toList();
      });
    });

final reportsAllObligationsStreamProvider =
    StreamProvider.autoDispose<List<ObligationModel>>((ref) {
      final user = ref.watch(authProvider).valueOrNull;
      if (user == null) return const Stream.empty();
      final activeScope = ref.watch(activeExecutiveScopeProvider);
      final isNationalScope = activeScope == ExecutiveScope.national &&
          (user.nationalRole != null || user.role == UserRole.superAdmin);

      final orgFilter =
          user.role == UserRole.superAdmin ? null : user.organizationId;

      return ref
          .watch(reportsObligationRepositoryProvider)
          .getAllObligations(organizationId: orgFilter)
          .map((obligations) {
        return obligations.where((o) {
          if (user.role != UserRole.superAdmin &&
              user.organizationId.isNotEmpty &&
              o.organizationId.isNotEmpty &&
              o.organizationId != user.organizationId) {
            return false;
          }
          if (isNationalScope) {
            return o.scope.trim().toLowerCase() == 'national';
          }
          if (user.role == UserRole.superAdmin) return true;
          if (o.scope.trim().toLowerCase() == 'national') return false;
          if (user.branchId != null &&
              user.branchId!.isNotEmpty &&
              o.branchId != null &&
              o.branchId!.isNotEmpty) {
            return o.branchId == user.branchId;
          }
          return true;
        }).toList();
      });
    });

final reportsAllPaymentsStreamProvider =
    StreamProvider.autoDispose<List<PaymentModel>>((ref) {
      final user = ref.watch(authProvider).valueOrNull;
      if (user == null) return const Stream.empty();
      final orgFilter =
          user.role == UserRole.superAdmin ? null : user.organizationId;

      return ref
          .watch(reportsPaymentRepositoryProvider)
          .getAllPayments(organizationId: orgFilter)
          .map((payments) {
        return payments.where((p) {
          if (user.role != UserRole.superAdmin &&
              user.organizationId.isNotEmpty &&
              p.organizationId.isNotEmpty &&
              p.organizationId != user.organizationId) {
            return false;
          }
          if (user.role != UserRole.superAdmin &&
              user.branchId != null &&
              user.branchId!.isNotEmpty &&
              p.branchId != null &&
              p.branchId!.isNotEmpty) {
            return p.branchId == user.branchId;
          }
          return true;
        }).toList();
      });
    });

final reportsAllExpensesStreamProvider =
    StreamProvider.autoDispose<List<ExpenseModel>>((ref) {
      final user = ref.watch(authProvider).valueOrNull;
      if (user == null) return const Stream.empty();
      final activeScope = ref.watch(activeExecutiveScopeProvider);
      final isNationalScope = activeScope == ExecutiveScope.national &&
          (user.nationalRole != null || user.role == UserRole.superAdmin);
      final orgFilter =
          user.role == UserRole.superAdmin ? null : user.organizationId;

      return ref
          .watch(reportsExpenseRepositoryProvider)
          .getExpenses(organizationId: orgFilter)
          .map((expenses) {
        return expenses.where((e) {
          if (user.role != UserRole.superAdmin &&
              user.organizationId.isNotEmpty &&
              e.organizationId.isNotEmpty &&
              e.organizationId != user.organizationId) {
            return false;
          }
          if (isNationalScope) {
            return e.branchId == 'national' ||
                ((user.branchId == null || user.branchId!.isEmpty) &&
                    (e.branchId == null || e.branchId!.isEmpty));
          }
          if (user.role == UserRole.superAdmin) return true;
          if (user.branchId != null &&
              user.branchId!.isNotEmpty &&
              e.branchId != null &&
              e.branchId!.isNotEmpty) {
            return e.branchId == user.branchId;
          }
          return true;
        }).toList();
      });
    });

final reportsMeetingRepositoryProvider = Provider<MeetingRepository>((ref) {
  return MeetingRepository();
});

final reportsAllMeetingsStreamProvider =
    StreamProvider.autoDispose<List<MeetingModel>>((ref) {
      final user = ref.watch(authProvider).valueOrNull;
      if (user == null) return const Stream.empty();
      final activeScope = ref.watch(activeExecutiveScopeProvider);
      final isNationalScope = activeScope == ExecutiveScope.national &&
          (user.nationalRole != null || user.role == UserRole.superAdmin);

      final orgFilter =
          user.role == UserRole.superAdmin ? null : user.organizationId;

      return ref
          .watch(reportsMeetingRepositoryProvider)
          .getMeetings(organizationId: orgFilter)
          .map((meetings) {
        return meetings.where((m) {
          if (user.role != UserRole.superAdmin &&
              user.organizationId.isNotEmpty &&
              m.organizationId.isNotEmpty &&
              m.organizationId != user.organizationId) {
            return false;
          }
          if (isNationalScope) {
            return m.scope.trim().toLowerCase() == 'national';
          }
          if (user.role == UserRole.superAdmin) return true;
          if (m.scope.trim().toLowerCase() == 'national') return false;
          if (user.branchId != null &&
              user.branchId!.isNotEmpty &&
              m.branchId != null &&
              m.branchId!.isNotEmpty) {
            return m.branchId == user.branchId;
          }
          return true;
        }).toList();
      });
    });

final pdfGenerationProvider = FutureProvider.family<Uint8List, ReportRequest>((
  ref,
  request,
) async {
  final pdfService = ref.read(pdfServiceProvider);

  switch (request.type) {
    case ReportType.memberStatement:
      return pdfService.generateMemberStatement(
        member: request.member!,
        obligations: request.obligations,
        payments: request.payments,
        reportDate: request.reportDate ?? DateTime.now(),
        organizationName: request.organizationName,
      );
    case ReportType.levyReport:
      return pdfService.generateLevyReport(
        levy: request.levy!,
        obligations: request.obligations,
        payments: request.payments,
        totalMembers: request.totalMembers ?? 0,
        members: request.members,
        organizationName: request.organizationName,
      );
    case ReportType.yearlySummary:
      return pdfService.generateYearlySummary(
        year: request.year ?? DateTime.now().year,
        payments: request.payments,
        expenses: request.expenses,
        obligations: request.obligations,
        organizationName: request.organizationName,
      );
    case ReportType.expenseBreakdown:
      return pdfService.generateExpenseBreakdown(
        expenses: request.expenses,
        startDate: request.startDate,
        endDate: request.endDate,
        organizationName: request.organizationName,
      );
    case ReportType.financialSummary:
      return pdfService.generateFinancialSummary(
        payments: request.payments,
        expenses: request.expenses,
        members: request.members,
        obligations: request.obligations,
        startDate: request.startDate,
        endDate: request.endDate,
        organizationName: request.organizationName,
      );
    case ReportType.agmFinancialReport:
      return pdfService.generateAgmFinancialReport(
        fiscalPeriod: request.fiscalPeriod,
        startDate: request.startDate,
        endDate: request.endDate,
        payments: request.payments,
        expenses: request.expenses,
        remittances: request.remittances,
        obligations: request.obligations,
        organizationName: request.organizationName,
        branchName: request.branchName,
      );
    case ReportType.secretariatAnnualReport:
      return pdfService.generateSecretariatAnnualReport(
        year: request.year ?? DateTime.now().year,
        meetings: request.meetings,
        members: request.members,
        organizationName: request.organizationName,
        branchName: request.branchName,
      );
  }
});

class ReportRequest {
  final ReportType type;
  final MemberModel? member;
  final LevyModel? levy;
  final List<ObligationModel> obligations;
  final List<PaymentModel> payments;
  final List<ExpenseModel> expenses;
  final List<MemberModel> members;
  final List<MeetingModel> meetings;
  final List<NationalRemittanceModel> remittances;
  final FiscalPeriodModel? fiscalPeriod;
  final DateTime? reportDate;
  final DateTime? startDate;
  final DateTime? endDate;
  final int? year;
  final int? totalMembers;
  final String? organizationName;
  final String? branchName;

  const ReportRequest({
    required this.type,
    this.member,
    this.levy,
    this.obligations = const [],
    this.payments = const [],
    this.expenses = const [],
    this.members = const [],
    this.meetings = const [],
    this.remittances = const [],
    this.fiscalPeriod,
    this.reportDate,
    this.startDate,
    this.endDate,
    this.year,
    this.totalMembers,
    this.organizationName,
    this.branchName,
  });
}
