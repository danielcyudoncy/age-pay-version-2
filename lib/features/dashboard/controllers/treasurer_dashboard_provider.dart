import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cls/core/constants/enums.dart';
import 'package:cls/features/obligations/models/obligation_model.dart';
import 'package:cls/features/members/models/member_model.dart';
import 'package:cls/features/payments/models/payment_model.dart';
import 'package:cls/features/members/repositories/member_repository.dart';
import 'package:cls/features/dashboard/controllers/member_dashboard_provider.dart'
    show paymentRepositoryProvider;
import 'package:cls/features/obligations/controllers/obligation_provider.dart';
import 'package:cls/features/levies/controllers/levy_provider.dart'
    hide obligationRepositoryProvider;
import 'package:cls/features/expenses/controllers/expense_provider.dart';
import 'package:cls/features/auth/controllers/auth_provider.dart';
import 'package:cls/features/national/controllers/national_provider.dart';
import 'package:cls/features/financial_secretary/controllers/cash_handover_provider.dart';

// ---------------------------------------------------------------------------
// Repositories
// ---------------------------------------------------------------------------
final memberRepositoryProvider = Provider<MemberRepository>((ref) {
  return MemberRepository();
});

// ---------------------------------------------------------------------------
// Streams
// ---------------------------------------------------------------------------
final membersStreamProvider = StreamProvider.autoDispose<List<MemberModel>>((
  ref,
) {
  final user = ref.watch(authProvider).valueOrNull;
  if (user == null) return const Stream.empty();

  final activeScope = ref.watch(activeExecutiveScopeProvider);
  final isNationalScope = activeScope == ExecutiveScope.national &&
      (user.nationalRole != null || user.role == UserRole.superAdmin);
  final orgFilter =
      user.role == UserRole.superAdmin ? null : user.organizationId;

  return ref
      .watch(memberRepositoryProvider)
      .getMembers(organizationId: orgFilter)
      .map((members) {
    final orgScoped = user.role == UserRole.superAdmin
        ? members
        : members
            .where((m) =>
                (m.organizationId ?? '').isEmpty ||
                m.organizationId == user.organizationId)
            .toList();
    if (user.role == UserRole.superAdmin) {
      return orgScoped;
    }
    if (isNationalScope) {
      return orgScoped
          .where((m) =>
              m.isEnrolledInNational ||
              m.nationalRole != null ||
              m.branchId == 'national')
          .toList();
    }
    if (user.branchId != null && user.branchId!.isNotEmpty) {
      return orgScoped.where((m) => m.branchId == user.branchId).toList();
    }
    return orgScoped;
  });
});

final allPaymentsStreamProvider =
    StreamProvider.autoDispose<List<PaymentModel>>((ref) {
      final user = ref.watch(authProvider).valueOrNull;
      if (user == null) return const Stream.empty();

      final activeScope = ref.watch(activeExecutiveScopeProvider);
      final isNationalScope = activeScope == ExecutiveScope.national &&
          (user.nationalRole != null || user.role == UserRole.superAdmin);
      final orgFilter =
          user.role == UserRole.superAdmin ? null : user.organizationId;

      final paymentsStream = ref
          .watch(paymentRepositoryProvider)
          .getAllPayments(organizationId: orgFilter);

      if (isNationalScope ||
          user.role == UserRole.superAdmin ||
          user.branchId == null ||
          user.branchId!.isEmpty) {
        return paymentsStream;
      }

      final membersAsync = ref.watch(membersStreamProvider);
      final members = membersAsync.valueOrNull ?? [];
      final branchMemberIds = <String>{};
      for (final m in members) {
        if (m.branchId == user.branchId) {
          branchMemberIds.add(m.id);
          if (m.userId.isNotEmpty) branchMemberIds.add(m.userId);
        }
      }
      branchMemberIds.add(user.uid);

      return paymentsStream.map((payments) {
        return payments
            .where((p) => branchMemberIds.contains(p.memberId))
            .toList();
      });
    });

final memberByUserIdProvider = FutureProvider.autoDispose
    .family<MemberModel?, String>((ref, userId) {
      return ref.watch(memberRepositoryProvider).getMemberByUserId(userId);
    });

// ---------------------------------------------------------------------------
// Data models
// ---------------------------------------------------------------------------
class MemberArrears {
  final String memberId;
  final String memberName;
  final double totalOutstanding;
  final int unpaidCount;

  MemberArrears({
    required this.memberId,
    required this.memberName,
    required this.totalOutstanding,
    required this.unpaidCount,
  });
}

class LevyCollectionSummary {
  final String levyId;
  final String title;
  final double collected;
  final double target;
  final double percentage;
  final int memberCount;

  LevyCollectionSummary({
    required this.levyId,
    required this.title,
    required this.collected,
    required this.target,
    required this.percentage,
    required this.memberCount,
  });
}

class RecentPaymentItem {
  final PaymentModel payment;
  final String memberName;

  RecentPaymentItem({required this.payment, required this.memberName});
}

class TreasurerDashboardData {
  final double totalCollected;
  final double totalOutstanding;
  final double totalPending;
  final int totalMembers;
  final List<MemberArrears> memberArrears;
  final List<LevyCollectionSummary> levyCollection;
  final double expenseTotal;
  final double netPosition;
  final List<RecentPaymentItem> recentPayments;
  final double totalCashHandoverReceived;
  final double totalCashHandoverPending;

  TreasurerDashboardData({
    required this.totalCollected,
    required this.totalOutstanding,
    required this.totalPending,
    required this.totalMembers,
    required this.memberArrears,
    required this.levyCollection,
    required this.expenseTotal,
    required this.netPosition,
    required this.recentPayments,
    this.totalCashHandoverReceived = 0.0,
    this.totalCashHandoverPending = 0.0,
  });
}

// ---------------------------------------------------------------------------
// Helper
// ---------------------------------------------------------------------------
AsyncValue<T> _combine<T>(List<AsyncValue> inputs, T Function() build) {
  for (final input in inputs) {
    if (input is AsyncLoading) return const AsyncValue.loading();
  }
  for (final input in inputs) {
    if (input is AsyncError) {
      return AsyncValue.error(input.error, input.stackTrace);
    }
  }
  try {
    return AsyncValue.data(build());
  } catch (e, st) {
    return AsyncValue.error(e, st);
  }
}

// ---------------------------------------------------------------------------
// Metric providers
// ---------------------------------------------------------------------------
final totalCollectedProvider = Provider.autoDispose<AsyncValue<double>>((ref) {
  // Sum paidAmount from obligations directly, plus any approved upfront/advance payments
  final obligationsAsync = ref.watch(allObligationsProvider);
  final paymentsAsync = ref.watch(allPaymentsStreamProvider);
  return obligationsAsync.whenData((list) {
    final obligationsSum =
        list.fold<double>(0.0, (sum, o) => sum + o.paidAmount);
    final payments = paymentsAsync.valueOrNull ?? [];
    final advancePaymentsSum = payments
        .where(
          (p) =>
              p.status == PaymentStatus.approved && p.allocations.isEmpty,
        )
        .fold<double>(0.0, (sum, p) => sum + p.amount);
    return obligationsSum + advancePaymentsSum;
  });
});

final totalOutstandingProvider = Provider.autoDispose<AsyncValue<double>>((
  ref,
) {
  final arrearsAsync = ref.watch(memberArrearsProvider);
  return arrearsAsync.whenData(
    (list) => list.fold<double>(0.0, (sum, a) => sum + a.totalOutstanding),
  );
});

final totalPendingProvider = Provider.autoDispose<AsyncValue<double>>((ref) {
  final paymentsAsync = ref.watch(allPaymentsStreamProvider);
  return paymentsAsync.whenData(
    (list) => list
        .where((p) => p.status == PaymentStatus.pending)
        .fold<double>(0.0, (sum, p) => sum + p.amount),
  );
});

final totalMembersProvider = Provider.autoDispose<AsyncValue<int>>((ref) {
  final membersAsync = ref.watch(membersStreamProvider);
  return membersAsync.whenData((list) => list.length);
});

final memberArrearsProvider =
    Provider.autoDispose<AsyncValue<List<MemberArrears>>>((ref) {
      final obligationsAsync = ref.watch(allObligationsProvider);
      final membersAsync = ref.watch(membersStreamProvider);

      return _combine<
        List<MemberArrears>
      >([obligationsAsync, membersAsync], () {
        final obligations = obligationsAsync.valueOrNull ?? [];
        final members = membersAsync.valueOrNull ?? [];

        // Build member lookup maps
        // memberByDocId: document ID -> MemberModel
        // memberByUserId: user ID -> document ID
        final memberByDocId = <String, MemberModel>{};
        final memberByUserId = <String, String>{};

        for (final m in members) {
          memberByDocId[m.id] = m;
          if (m.userId.isNotEmpty) {
            memberByUserId[m.userId] = m.id;
          }
        }

        // Group obligations by RESOLVED member document ID to prevent duplicates
        // (obligations may reference member by userId or by document ID)
        final memberObligations = <String, List<ObligationModel>>{};

        for (final o in obligations) {
          if (o.outstandingBalance <= 0) continue;

          // Resolve to document ID
          String resolvedMemberId = o.memberId;
          if (!memberByDocId.containsKey(o.memberId) &&
              memberByUserId.containsKey(o.memberId)) {
            // memberId is a userId, convert to document ID
            resolvedMemberId = memberByUserId[o.memberId]!;
          } else if (!memberByDocId.containsKey(o.memberId)) {
            // Unknown member, keep original ID
            resolvedMemberId = o.memberId;
          }

          (memberObligations[resolvedMemberId] ??= []).add(o);
        }

        // Build result with deduplication for each member
        final result = memberObligations.entries.map((e) {
          final member = memberByDocId[e.key];

          final deduplicated = <String, ObligationModel>{};
          for (final o in e.value) {
            final key = o.levyId.isNotEmpty
                ? 'levy_${o.levyId}'
                : 'title_${o.type.name}_${o.title.trim().toLowerCase()}';
            if (!deduplicated.containsKey(key)) {
              deduplicated[key] = o;
            } else {
              final existing = deduplicated[key]!;
              if (o.paidAmount > existing.paidAmount) {
                deduplicated[key] = o;
              }
            }
          }

          final uniqueObligations = deduplicated.values.toList();
          final totalOutstanding = uniqueObligations.fold<double>(
            0.0,
            (sum, o) => sum + o.outstandingBalance,
          );
          return MemberArrears(
            memberId: e.key,
            memberName: member?.fullName ?? 'Unknown',
            totalOutstanding: totalOutstanding,
            unpaidCount: uniqueObligations
                .where((o) => o.status != ObligationStatus.paid)
                .length,
          );
        }).toList();

        result.sort((a, b) => b.totalOutstanding.compareTo(a.totalOutstanding));
        return result;
      });
    });

final levyCollectionProvider =
    Provider.autoDispose<AsyncValue<List<LevyCollectionSummary>>>((ref) {
      final leviesAsync = ref.watch(activeLeviesProvider);
      final obligationsAsync = ref.watch(allObligationsProvider);

      return _combine<List<LevyCollectionSummary>>(
        [leviesAsync, obligationsAsync],
        () {
          final levies = leviesAsync.valueOrNull ?? [];
          final obligations = obligationsAsync.valueOrNull ?? [];

          final summaries = <LevyCollectionSummary>[];
          final accountedTitles = <String>{};

          for (final levy in levies) {
            accountedTitles.add(levy.title.trim().toLowerCase());
            final levyObligations = obligations
                .where((o) =>
                    o.levyId == levy.id ||
                    (o.levyId.isEmpty &&
                        o.title.trim().toLowerCase() ==
                            levy.title.trim().toLowerCase()))
                .toList();
            final target = levyObligations.fold<double>(
              0.0,
              (sum, o) => sum + o.amount,
            );
            final collected = levyObligations.fold<double>(
              0.0,
              (sum, o) => sum + o.paidAmount,
            );
            final percentage = target > 0
                ? (collected / target).clamp(0.0, 1.0)
                : 0.0;
            summaries.add(LevyCollectionSummary(
              levyId: levy.id,
              title: levy.title,
              collected: collected,
              target: target,
              percentage: percentage,
              memberCount: levyObligations.length,
            ));
          }

          final remainingObligations = obligations.where(
            (o) => !accountedTitles.contains(o.title.trim().toLowerCase()),
          );

          final grouped = <String, List<ObligationModel>>{};
          for (final o in remainingObligations) {
            final t = o.title.trim();
            if (t.isEmpty) continue;
            grouped.putIfAbsent(t, () => []).add(o);
          }

          for (final entry in grouped.entries) {
            final title = entry.key;
            final list = entry.value;
            final target = list.fold<double>(0.0, (sum, o) => sum + o.amount);
            final collected = list.fold<double>(0.0, (sum, o) => sum + o.paidAmount);
            final percentage = target > 0
                ? (collected / target).clamp(0.0, 1.0)
                : 0.0;

            summaries.add(LevyCollectionSummary(
              levyId: 'derived_$title',
              title: title,
              collected: collected,
              target: target,
              percentage: percentage,
              memberCount: list.length,
            ));
          }

          return summaries;
        },
      );
    });

final expenseTotalProvider = Provider.autoDispose<AsyncValue<double>>((ref) {
  final expensesAsync = ref.watch(expensesStreamProvider);
  return expensesAsync.whenData((list) {
    return list
        .where((e) => e.status == ExpenseStatus.approved)
        .fold<double>(0.0, (sum, e) => sum + e.amount);
  });
});

final pendingExpenseTotalProvider =
    Provider.autoDispose<AsyncValue<double>>((ref) {
      final expensesAsync = ref.watch(expensesStreamProvider);
      return expensesAsync.whenData((list) {
        return list
            .where((e) => e.status == ExpenseStatus.pendingApproval)
            .fold<double>(0.0, (sum, e) => sum + e.amount);
      });
    });

final treasurerFinancialSummaryProvider =
    Provider.autoDispose<AsyncValue<double>>((ref) {
      final collectedAsync = ref.watch(totalCollectedProvider);
      final expenseAsync = ref.watch(expenseTotalProvider);

      return _combine<double>([collectedAsync, expenseAsync], () {
        final collected = collectedAsync.valueOrNull ?? 0.0;
        final expenses = expenseAsync.valueOrNull ?? 0.0;
        return collected - expenses;
      });
    });

// ---------------------------------------------------------------------------
// Main dashboard provider
// ---------------------------------------------------------------------------
final treasurerDashboardProvider =
    Provider.autoDispose<AsyncValue<TreasurerDashboardData>>((ref) {
      final collectedAsync = ref.watch(totalCollectedProvider);
      final outstandingAsync = ref.watch(totalOutstandingProvider);
      final pendingAsync = ref.watch(totalPendingProvider);
      final membersCountAsync = ref.watch(totalMembersProvider);
      final arrearsAsync = ref.watch(memberArrearsProvider);
      final levyAsync = ref.watch(levyCollectionProvider);
      final expenseAsync = ref.watch(expenseTotalProvider);
      final netAsync = ref.watch(treasurerFinancialSummaryProvider);
      final paymentsAsync = ref.watch(allPaymentsStreamProvider);
      final membersAsync = ref.watch(membersStreamProvider);
      final handovers = ref.watch(cashHandoversStreamProvider).valueOrNull ?? [];
      final handoverReceived = handovers
          .where((h) => h.status == CashHandoverStatus.accepted)
          .fold<double>(0.0, (sum, h) => sum + h.amount);
      final handoverPending = handovers
          .where((h) => h.status == CashHandoverStatus.pending)
          .fold<double>(0.0, (sum, h) => sum + h.amount);

      return _combine<TreasurerDashboardData>(
        [
          collectedAsync,
          outstandingAsync,
          pendingAsync,
          membersCountAsync,
          arrearsAsync,
          levyAsync,
          expenseAsync,
          netAsync,
          paymentsAsync,
          membersAsync,
        ],
        () {
          final payments = paymentsAsync.valueOrNull ?? [];
          final members = membersAsync.valueOrNull ?? [];
          final sorted = [...payments]
            ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
          final recent = sorted.take(5).map((p) {
            final member = members.firstWhere(
              (m) => m.userId == p.memberId || m.id == p.memberId,
              orElse: () => MemberModel(
                id: p.memberId,
                userId: p.memberId,
                fullName: 'Unknown',
                email: '',
                phoneNumber: '',
                dateOfBirth: DateTime(2000),
                joinedDate: DateTime(2000),
                createdAt: DateTime(2000),
                updatedAt: DateTime(2000),
              ),
            );
            return RecentPaymentItem(payment: p, memberName: member.fullName);
          }).toList();

          return TreasurerDashboardData(
            totalCollected: collectedAsync.valueOrNull ?? 0.0,
            totalOutstanding: outstandingAsync.valueOrNull ?? 0.0,
            totalPending: pendingAsync.valueOrNull ?? 0.0,
            totalMembers: membersCountAsync.valueOrNull ?? 0,
            memberArrears: arrearsAsync.valueOrNull ?? [],
            levyCollection: levyAsync.valueOrNull ?? [],
            expenseTotal: expenseAsync.valueOrNull ?? 0.0,
            netPosition: netAsync.valueOrNull ?? 0.0,
            recentPayments: recent,
            totalCashHandoverReceived: handoverReceived,
            totalCashHandoverPending: handoverPending,
          );
        },
      );
    });
