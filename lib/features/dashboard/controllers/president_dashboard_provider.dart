import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cls/core/constants/enums.dart';
import 'package:cls/features/payments/models/payment_model.dart';
import 'package:cls/features/expenses/models/expense_model.dart';
import 'package:cls/features/members/models/member_model.dart';
import 'package:cls/features/dashboard/controllers/member_dashboard_provider.dart';
import 'package:cls/features/obligations/controllers/obligation_provider.dart';
import 'package:cls/features/obligations/models/obligation_model.dart';
import 'package:cls/features/levies/models/levy_model.dart';
import 'package:cls/features/levies/controllers/levy_provider.dart'
    hide obligationRepositoryProvider;
import 'package:cls/features/expenses/controllers/expense_provider.dart';
import 'package:cls/features/dashboard/controllers/treasurer_dashboard_provider.dart';
import 'package:cls/features/auth/controllers/auth_provider.dart';
import 'package:cls/features/auth/models/user_model.dart';
import 'package:cls/features/national/controllers/national_provider.dart';

bool _isNationalScope(ExecutiveScope activeScope, UserModel user) {
  return activeScope == ExecutiveScope.national &&
      (user.nationalRole != null || user.role == UserRole.superAdmin);
}

// ---------------------------------------------------------------------------
// Stream providers
// ---------------------------------------------------------------------------
final presidentMembersStreamProvider =
    StreamProvider.autoDispose<List<MemberModel>>((ref) {
      final auth = ref.watch(authProvider);
      if (auth is AsyncError) {
        return Stream.error(auth.error!, auth.stackTrace);
      }
      final user = auth.valueOrNull;
      if (user == null) return const Stream.empty();

      final activeScope = ref.watch(activeExecutiveScopeProvider);
      final isNationalScope = _isNationalScope(activeScope, user);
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

final presidentAllPaymentsStreamProvider =
    StreamProvider.autoDispose<List<PaymentModel>>((ref) {
      final auth = ref.watch(authProvider);
      if (auth is AsyncError) {
        return Stream.error(auth.error!, auth.stackTrace);
      }
      final user = auth.valueOrNull;
      if (user == null) return const Stream.empty();

      final activeScope = ref.watch(activeExecutiveScopeProvider);
      final isNationalScope = _isNationalScope(activeScope, user);
      final orgFilter =
          user.role == UserRole.superAdmin ? null : user.organizationId;

      final paymentsStream = ref
          .watch(paymentRepositoryProvider)
          .getAllPayments(organizationId: orgFilter);

      if (isNationalScope) {
        final obligationsAsync = ref.watch(presidentObligationsStreamProvider);
        final nationalObligations = obligationsAsync.valueOrNull ?? [];
        final nationalObligationIds = nationalObligations.map((o) => o.id).toSet();

        return paymentsStream.map((payments) {
          return payments.where((p) {
            if (p.allocations.isNotEmpty) {
              return p.allocations.any(
                (a) => nationalObligationIds.contains(a.obligationId),
              );
            }
            final note = (p.notes ?? '').toLowerCase();
            return note.contains('national');
          }).toList();
        });
      }

      if (user.role == UserRole.superAdmin ||
          user.branchId == null ||
          user.branchId!.isEmpty) {
        return paymentsStream;
      }

      final membersAsync = ref.watch(presidentMembersStreamProvider);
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

final presidentExpensesStreamProvider =
    StreamProvider.autoDispose<List<ExpenseModel>>((ref) {
      final auth = ref.watch(authProvider);
      if (auth is AsyncError) {
        return Stream.error(auth.error!, auth.stackTrace);
      }
      final user = auth.valueOrNull;
      if (user == null) return const Stream.empty();

      final activeScope = ref.watch(activeExecutiveScopeProvider);
      final isNationalScope = _isNationalScope(activeScope, user);
      final orgFilter =
          user.role == UserRole.superAdmin ? null : user.organizationId;

      return ref
          .watch(expenseRepositoryProvider)
          .getExpenses(organizationId: orgFilter)
          .map((expenses) {
        final orgScoped = user.role == UserRole.superAdmin
            ? expenses
            : expenses
                .where((e) =>
                    e.organizationId.isEmpty ||
                    e.organizationId == user.organizationId)
                .toList();
        if (isNationalScope) {
          return orgScoped.where((e) {
            return e.branchId == 'national' ||
                ((user.branchId == null || user.branchId!.isEmpty) &&
                    (e.branchId == null || e.branchId!.isEmpty));
          }).toList();
        }
        if (user.role == UserRole.superAdmin) {
          return orgScoped;
        }
        if (user.branchId != null && user.branchId!.isNotEmpty) {
          return orgScoped.where((e) {
            if (e.branchId != null && e.branchId!.isNotEmpty) {
              return e.branchId == user.branchId;
            }
            return e.createdBy == user.uid;
          }).toList();
        }
        return orgScoped;
      });
    });

final presidentObligationsStreamProvider =
    StreamProvider.autoDispose<List<ObligationModel>>((ref) {
      final auth = ref.watch(authProvider);
      if (auth is AsyncError) {
        return Stream.error(auth.error!, auth.stackTrace);
      }
      final user = auth.valueOrNull;
      if (user == null) return const Stream.empty();

      final activeScope = ref.watch(activeExecutiveScopeProvider);
      final isNationalScope = _isNationalScope(activeScope, user);
      final orgFilter =
          user.role == UserRole.superAdmin ? null : user.organizationId;

      final obligationsStream = ref
          .watch(obligationRepositoryProvider)
          .getAllObligations(organizationId: orgFilter);

      if (isNationalScope) {
        return obligationsStream.map((obligations) {
          return obligations.where((o) => o.scope == 'national').toList();
        });
      }

      if (user.role == UserRole.superAdmin ||
          user.branchId == null ||
          user.branchId!.isEmpty) {
        return obligationsStream;
      }

      final membersAsync = ref.watch(presidentMembersStreamProvider);
      final members = membersAsync.valueOrNull ?? [];
      final branchMemberIds = <String>{};
      for (final m in members) {
        if (m.branchId == user.branchId) {
          branchMemberIds.add(m.id);
          if (m.userId.isNotEmpty) branchMemberIds.add(m.userId);
        }
      }
      branchMemberIds.add(user.uid);

      return obligationsStream.map((obligations) {
        return obligations.where((o) {
          if (o.branchId != null && o.branchId!.isNotEmpty) {
            return o.branchId == user.branchId;
          }
          return branchMemberIds.contains(o.memberId);
        }).toList();
      });
    });

final presidentLeviesStreamProvider =
    StreamProvider.autoDispose<List<LevyModel>>((ref) {
      final auth = ref.watch(authProvider);
      if (auth is AsyncError) {
        return Stream.error(auth.error!, auth.stackTrace);
      }
      final user = auth.valueOrNull;
      if (user == null) return const Stream.empty();

      final activeScope = ref.watch(activeExecutiveScopeProvider);
      final isNationalScope = _isNationalScope(activeScope, user);
      final orgFilter =
          user.role == UserRole.superAdmin ? null : user.organizationId;

      return ref
          .watch(levyRepositoryProvider)
          .getActiveLevies(organizationId: orgFilter)
          .map((levies) {
        final orgScoped = user.role == UserRole.superAdmin
            ? levies
            : levies
                .where((l) =>
                    l.organizationId.isEmpty ||
                    l.organizationId == user.organizationId)
                .toList();
        if (isNationalScope) {
          return orgScoped.where((l) => l.scope == 'national').toList();
        }
        if (user.role == UserRole.superAdmin) {
          return orgScoped;
        }
        if (user.branchId != null && user.branchId!.isNotEmpty) {
          return orgScoped.where((l) {
            return l.scope == 'national' || l.branchId == user.branchId;
          }).toList();
        }
        return orgScoped;
      });
    });

// ---------------------------------------------------------------------------
// Data models
// ---------------------------------------------------------------------------
class MonthlyCollection {
  final String monthLabel;
  final double amount;

  MonthlyCollection({required this.monthLabel, required this.amount});
}

class MemberCollectionSummary {
  final String memberId;
  final String fullName;
  final double totalAmount;

  MemberCollectionSummary({
    required this.memberId,
    required this.fullName,
    required this.totalAmount,
  });
}

class ActiveLevySummary {
  final String title;
  final double totalCollected;
  final double totalTarget;
  final double percentage;
  final int memberCount;

  ActiveLevySummary({
    required this.title,
    required this.totalCollected,
    required this.totalTarget,
    required this.percentage,
    required this.memberCount,
  });
}

class PresidentDashboardData {
  final int totalMembers;
  final double totalCollections;
  final double totalOutstandingLevies;
  final List<MonthlyCollection> monthlyCollections;
  final Map<PaymentMethod, double> collectionsByMethod;
  final List<ActiveLevySummary> activeLeviesSummary;
  final List<ExpenseModel> recentExpenses;
  final double totalExpenses;
  final double netPosition;
  final List<MemberCollectionSummary> memberCollectionSummary;

  PresidentDashboardData({
    required this.totalMembers,
    required this.totalCollections,
    required this.totalOutstandingLevies,
    required this.monthlyCollections,
    required this.collectionsByMethod,
    required this.activeLeviesSummary,
    required this.recentExpenses,
    required this.totalExpenses,
    required this.netPosition,
    required this.memberCollectionSummary,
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

String _monthLabel(DateTime date) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${months[date.month - 1]} ${date.year}';
}

// ---------------------------------------------------------------------------
// Metric providers
// ---------------------------------------------------------------------------
final totalMembersProvider = Provider.autoDispose<AsyncValue<int>>((ref) {
  final membersAsync = ref.watch(presidentMembersStreamProvider);
  return membersAsync.whenData((list) => list.length);
});

final totalCollectionsProvider = Provider.autoDispose<AsyncValue<double>>((
  ref,
) {
  final paymentsAsync = ref.watch(presidentAllPaymentsStreamProvider);
  final obligationsAsync = ref.watch(presidentObligationsStreamProvider);

  return _combine<double>([paymentsAsync, obligationsAsync], () {
    final payments = paymentsAsync.valueOrNull ?? [];
    final obligations = obligationsAsync.valueOrNull ?? [];

    final paymentsSum = payments
        .where((p) => p.status == PaymentStatus.approved)
        .fold<double>(0.0, (sum, p) => sum + p.amount);

    final obligationsSum = obligations.fold<double>(
      0.0,
      (sum, o) => sum + o.paidAmount,
    );

    return paymentsSum > obligationsSum ? paymentsSum : obligationsSum;
  });
});

final totalOutstandingLeviesProvider = Provider.autoDispose<AsyncValue<double>>(
  (ref) {
    final obligationsAsync = ref.watch(presidentObligationsStreamProvider);
    return obligationsAsync.whenData(
      (list) => list
          .where(
            (o) => o.status != ObligationStatus.paid,
          )
          .fold<double>(0.0, (sum, o) => sum + o.outstandingBalance),
    );
  },
);

final monthlyCollectionsProvider =
    Provider.autoDispose<AsyncValue<List<MonthlyCollection>>>((ref) {
      final paymentsAsync = ref.watch(presidentAllPaymentsStreamProvider);
      return paymentsAsync.whenData((list) {
        final now = DateTime.now();
        final approved = list
            .where((p) => p.status == PaymentStatus.approved)
            .toList();

        final result = <MonthlyCollection>[];
        for (int i = 11; i >= 0; i--) {
          final date = DateTime(now.year, now.month - i, 1);
          final label = _monthLabel(date);
          final keyYear = date.year;
          final keyMonth = date.month;
          final amount = approved
              .where(
                (p) =>
                    p.createdAt.year == keyYear &&
                    p.createdAt.month == keyMonth,
              )
              .fold<double>(0.0, (sum, p) => sum + p.amount);
          result.add(MonthlyCollection(monthLabel: label, amount: amount));
        }
        return result;
      });
    });

final collectionsByMethodProvider =
    Provider.autoDispose<AsyncValue<Map<PaymentMethod, double>>>((ref) {
      final paymentsAsync = ref.watch(presidentAllPaymentsStreamProvider);
      final obligationsAsync = ref.watch(presidentObligationsStreamProvider);

      return _combine<Map<PaymentMethod, double>>(
        [paymentsAsync, obligationsAsync],
        () {
          final payments = paymentsAsync.valueOrNull ?? [];
          final obligations = obligationsAsync.valueOrNull ?? [];

          final result = <PaymentMethod, double>{};
          for (final method in PaymentMethod.values) {
            result[method] = 0.0;
          }
          for (final payment in payments.where(
            (p) => p.status == PaymentStatus.approved,
          )) {
            result[payment.method] =
                (result[payment.method] ?? 0.0) + payment.amount;
          }

          final obligationsPaid = obligations.fold<double>(
            0.0,
            (sum, o) => sum + o.paidAmount,
          );
          final paymentsTotal = result.values.fold<double>(
            0.0,
            (sum, v) => sum + v,
          );

          if (obligationsPaid > paymentsTotal) {
            result[PaymentMethod.cash] =
                (result[PaymentMethod.cash] ?? 0.0) +
                (obligationsPaid - paymentsTotal);
          }

          return result;
        },
      );
    });

final memberCollectionSummaryProvider =
    Provider.autoDispose<AsyncValue<List<MemberCollectionSummary>>>((ref) {
      final paymentsAsync = ref.watch(presidentAllPaymentsStreamProvider);
      final membersAsync = ref.watch(presidentMembersStreamProvider);

      return _combine<List<MemberCollectionSummary>>(
        [paymentsAsync, membersAsync],
        () {
          final payments = paymentsAsync.valueOrNull ?? [];
          final members = membersAsync.valueOrNull ?? [];

          final now = DateTime.now();
          final twelveMonthsAgo = DateTime(now.year, now.month - 12, now.day);

          final approvedInPeriod = payments.where((p) {
            return p.status == PaymentStatus.approved &&
                p.createdAt.isAfter(twelveMonthsAgo);
          }).toList();

          final memberTotals = <String, double>{};
          for (final payment in approvedInPeriod) {
            memberTotals[payment.memberId] =
                (memberTotals[payment.memberId] ?? 0.0) + payment.amount;
          }

          final summaries = members.map((member) {
            final fromDocId = memberTotals[member.id] ?? 0.0;
            final fromUserId = member.userId.isNotEmpty
                ? (memberTotals[member.userId] ?? 0.0)
                : 0.0;
            return MemberCollectionSummary(
              memberId: member.id,
              fullName: member.fullName,
              totalAmount: fromDocId + fromUserId,
            );
          }).toList();

          summaries.sort((a, b) => b.totalAmount.compareTo(a.totalAmount));

          return summaries;
        },
      );
    });

final activeLeviesSummaryProvider =
    Provider.autoDispose<AsyncValue<List<ActiveLevySummary>>>((ref) {
      final leviesAsync = ref.watch(presidentLeviesStreamProvider);
      final obligationsAsync = ref.watch(presidentObligationsStreamProvider);

      return _combine<List<ActiveLevySummary>>(
        [leviesAsync, obligationsAsync],
        () {
          final levies = leviesAsync.valueOrNull ?? [];
          final obligations = obligationsAsync.valueOrNull ?? [];

          final summaries = <ActiveLevySummary>[];
          final accountedTitles = <String>{};

          // 1. Process explicit levies from levies collection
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
            summaries.add(
              ActiveLevySummary(
                title: levy.title,
                totalCollected: collected,
                totalTarget: target,
                percentage: percentage,
                memberCount: levyObligations.length,
              ),
            );
          }

          // 2. Identify active levies / projects from obligations not tied to an explicit levy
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

            summaries.add(
              ActiveLevySummary(
                title: title,
                totalCollected: collected,
                totalTarget: target,
                percentage: percentage,
                memberCount: list.length,
              ),
            );
          }

          return summaries;
        },
      );
    });

final recentExpensesProvider =
    Provider.autoDispose<AsyncValue<List<ExpenseModel>>>((ref) {
      final expensesAsync = ref.watch(presidentExpensesStreamProvider);
      return expensesAsync.whenData((list) {
        final approved = list
            .where((e) => e.status == ExpenseStatus.approved)
            .toList();
        final sorted = [...approved]
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        return sorted.take(10).toList();
      });
    });

final financialOverviewProvider =
    Provider.autoDispose<AsyncValue<Map<String, double>>>((ref) {
      final collectionsAsync = ref.watch(totalCollectionsProvider);
      final expensesAsync = ref.watch(presidentExpensesStreamProvider);

      return _combine<Map<String, double>>(
        [collectionsAsync, expensesAsync],
        () {
          final collections = collectionsAsync.valueOrNull ?? 0.0;
          final allExpenses = expensesAsync.valueOrNull ?? [];
          final approvedExpenses = allExpenses
              .where((e) => e.status == ExpenseStatus.approved)
              .toList();
          final totalExpenses = approvedExpenses.fold<double>(
            0.0,
            (sum, e) => sum + e.amount,
          );
          return {
            'totalCollections': collections,
            'totalExpenses': totalExpenses,
            'netPosition': collections - totalExpenses,
          };
        },
      );
    });

// ---------------------------------------------------------------------------
// Main dashboard provider
// ---------------------------------------------------------------------------
final presidentDashboardProvider =
    Provider.autoDispose<AsyncValue<PresidentDashboardData>>((ref) {
      final membersAsync = ref.watch(totalMembersProvider);
      final collectionsAsync = ref.watch(totalCollectionsProvider);
      final outstandingAsync = ref.watch(totalOutstandingLeviesProvider);
      final monthlyAsync = ref.watch(monthlyCollectionsProvider);
      final methodAsync = ref.watch(collectionsByMethodProvider);
      final leviesAsync = ref.watch(activeLeviesSummaryProvider);
      final recentExpensesAsync = ref.watch(recentExpensesProvider);
      final financialAsync = ref.watch(financialOverviewProvider);
      final memberSummaryAsync = ref.watch(memberCollectionSummaryProvider);

      return _combine<PresidentDashboardData>(
        [
          membersAsync,
          collectionsAsync,
          outstandingAsync,
          monthlyAsync,
          methodAsync,
          leviesAsync,
          recentExpensesAsync,
          financialAsync,
          memberSummaryAsync,
        ],
        () {
          final financial =
              financialAsync.valueOrNull ??
              {
                'totalCollections': 0.0,
                'totalExpenses': 0.0,
                'netPosition': 0.0,
              };
          return PresidentDashboardData(
            totalMembers: membersAsync.valueOrNull ?? 0,
            totalCollections: collectionsAsync.valueOrNull ?? 0.0,
            totalOutstandingLevies: outstandingAsync.valueOrNull ?? 0.0,
            monthlyCollections: monthlyAsync.valueOrNull ?? [],
            collectionsByMethod: methodAsync.valueOrNull ?? {},
            activeLeviesSummary: leviesAsync.valueOrNull ?? [],
            recentExpenses: recentExpensesAsync.valueOrNull ?? [],
            totalExpenses: financial['totalExpenses'] ?? 0.0,
            netPosition: financial['netPosition'] ?? 0.0,
            memberCollectionSummary: memberSummaryAsync.valueOrNull ?? [],
          );
        },
      );
    });
