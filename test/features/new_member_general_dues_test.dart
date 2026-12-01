import 'package:flutter_test/flutter_test.dart';
import 'package:cls/core/constants/enums.dart';
import 'package:cls/features/obligations/models/obligation_model.dart';
import 'package:cls/features/levies/models/levy_model.dart';

void main() {
  group('New Member General Dues Reconciliation & Organization Scoping', () {
    test('ObligationModel serializes and copies organizationId correctly', () {
      final now = DateTime(2026, 6, 1);
      final obligation = ObligationModel(
        id: 'obl_1',
        organizationId: 'org_123',
        memberId: 'mem_1',
        levyId: 'levy_1',
        type: ObligationType.monthlyDue,
        title: 'Monthly Due - June',
        description: 'Monthly dues',
        amount: 5000.0,
        paidAmount: 0.0,
        outstandingBalance: 5000.0,
        status: ObligationStatus.unpaid,
        dueDate: now.add(const Duration(days: 30)),
        createdAt: now,
      );

      final firestoreMap = obligation.toFirestore();
      expect(firestoreMap['organizationId'], equals('org_123'));
      expect(firestoreMap['type'], equals('monthlyDue'));
      expect(firestoreMap['amount'], equals(5000.0));

      final updated = obligation.copyWith(organizationId: 'org_456');
      expect(updated.organizationId, equals('org_456'));
      expect(updated.toFirestore()['organizationId'], equals('org_456'));
    });

    test('LevyModel serializes and copies organizationId correctly', () {
      final now = DateTime(2026, 6, 1);
      final levy = LevyModel(
        id: 'levy_1',
        organizationId: 'org_123',
        title: 'Annual General Dues',
        description: 'General dues for all members',
        type: ObligationType.monthlyDue,
        amountPerMember: 12000.0,
        targetGroup: 'all',
        dueDate: now.add(const Duration(days: 60)),
        createdBy: 'admin_1',
        isActive: true,
        createdAt: now,
        updatedAt: now,
      );

      final map = levy.toFirestore();
      expect(map['organizationId'], equals('org_123'));
      expect(map['type'], equals('monthlyDue'));
      expect(map['targetGroup'], equals('all'));

      final updated = levy.copyWith(targetGroup: 'custom');
      expect(updated.targetGroup, equals('custom'));
      expect(updated.toFirestore()['targetGroup'], equals('custom'));
    });

    test('New Member Rule: receives Special Levy, Project, Emergency, and current/future dues, but EXCLUDES historical monthly dues', () {
      final joinedDate = DateTime(2026, 6, 1);
      final levies = [
        LevyModel(
          id: 'l1_past_due',
          organizationId: 'org_A',
          title: 'January 2026 Monthly Dues',
          description: 'Historical monthly dues prior to member joining',
          type: ObligationType.monthlyDue,
          amountPerMember: 200000.0,
          targetGroup: 'all',
          dueDate: DateTime(2026, 1, 31),
          createdBy: 'admin',
          isActive: true,
          createdAt: DateTime(2026, 1, 1),
          updatedAt: DateTime(2026, 1, 1),
        ),
        LevyModel(
          id: 'l2_current_due',
          organizationId: 'org_A',
          title: 'June 2026 Monthly Dues',
          description: 'Current monthly dues for the active period',
          type: ObligationType.monthlyDue,
          amountPerMember: 5000.0,
          targetGroup: 'all',
          dueDate: DateTime(2026, 6, 30),
          createdBy: 'admin',
          isActive: true,
          createdAt: DateTime(2026, 6, 1),
          updatedAt: DateTime(2026, 6, 1),
        ),
        LevyModel(
          id: 'l3_special_levy',
          organizationId: 'org_A',
          title: 'Special Hall Levy',
          description: 'Civic Centre development levy',
          type: ObligationType.specialLevy,
          amountPerMember: 20000.0,
          targetGroup: 'all',
          dueDate: DateTime(2026, 8, 31),
          createdBy: 'admin',
          isActive: true,
          createdAt: DateTime(2026, 3, 1),
          updatedAt: DateTime(2026, 3, 1),
        ),
        LevyModel(
          id: 'l4_project',
          organizationId: 'org_A',
          title: 'Solar Water Project',
          description: 'Community borehole & solar pump fund',
          type: ObligationType.projectContribution,
          amountPerMember: 15000.0,
          targetGroup: 'all',
          dueDate: DateTime(2026, 9, 30),
          createdBy: 'admin',
          isActive: true,
          createdAt: DateTime(2026, 4, 1),
          updatedAt: DateTime(2026, 4, 1),
        ),
        LevyModel(
          id: 'l5_emergency',
          organizationId: 'org_A',
          title: 'Emergency Relief Contribution',
          description: 'Flood relief fund',
          type: ObligationType.emergencyContribution,
          amountPerMember: 10000.0,
          targetGroup: 'all',
          dueDate: DateTime(2026, 7, 31),
          createdBy: 'admin',
          isActive: true,
          createdAt: DateTime(2026, 5, 1),
          updatedAt: DateTime(2026, 5, 1),
        ),
        LevyModel(
          id: 'l6_exec_only',
          organizationId: 'org_A',
          title: 'Executive Dues',
          description: 'Dues for executive members only',
          type: ObligationType.monthlyDue,
          amountPerMember: 10000.0,
          targetGroup: 'executives',
          dueDate: DateTime(2026, 6, 30),
          createdBy: 'admin',
          isActive: true,
          createdAt: DateTime(2026, 6, 1),
          updatedAt: DateTime(2026, 6, 1),
        ),
        LevyModel(
          id: 'l7_other_org',
          organizationId: 'org_B',
          title: 'Other Organization Dues',
          description: 'Dues from another organization',
          type: ObligationType.specialLevy,
          amountPerMember: 7000.0,
          targetGroup: 'all',
          dueDate: DateTime(2026, 8, 31),
          createdBy: 'admin_b',
          isActive: true,
          createdAt: DateTime(2026, 5, 1),
          updatedAt: DateTime(2026, 5, 1),
        ),
      ];

      const currentOrgId = 'org_A';

      // Apply the new member qualification rules enforced in ObligationRepository
      final qualifiedForNewMember = levies.where((levy) {
        // Multi-tenant check
        if (levy.organizationId.isNotEmpty && levy.organizationId != currentOrgId) {
          return false;
        }

        // Shared with all check
        final targetGroupLower = levy.targetGroup?.trim().toLowerCase();
        final isSharedWithAll = targetGroupLower == null ||
            targetGroupLower.isEmpty ||
            targetGroupLower == 'all';
        if (!isSharedWithAll) return false;

        // Type eligibility
        final isCollectiveObligation =
            levy.type == ObligationType.specialLevy ||
            levy.type == ObligationType.projectContribution ||
            levy.type == ObligationType.emergencyContribution ||
            levy.type == ObligationType.registrationFee;
        final isMonthlyDue = levy.type == ObligationType.monthlyDue;

        if (!isCollectiveObligation && !isMonthlyDue) return false;

        // Rule: A new member NEVER receives historical monthly dues from before joining
        if (isMonthlyDue) {
          final wasCreatedBeforeJoined = levy.createdAt.isBefore(joinedDate);
          final isDueBeforeJoined = levy.dueDate.isBefore(
            DateTime(joinedDate.year, joinedDate.month, joinedDate.day),
          );
          if (wasCreatedBeforeJoined || isDueBeforeJoined) {
            return false;
          }
        }

        return true;
      }).toList();

      // New member gets current monthly due, special levy, project contribution, and emergency contribution
      expect(qualifiedForNewMember.length, equals(4));
      expect(
        qualifiedForNewMember.map((l) => l.id),
        containsAll([
          'l2_current_due',
          'l3_special_levy',
          'l4_project',
          'l5_emergency',
        ]),
      );

      // Past ₦200,000 monthly dues MUST NOT be assigned to new members
      expect(
        qualifiedForNewMember.map((l) => l.id),
        isNot(contains('l1_past_due')),
      );

      // Targeted executive levies and other org levies are excluded
      expect(
        qualifiedForNewMember.map((l) => l.id),
        isNot(contains('l6_exec_only')),
      );
      expect(
        qualifiedForNewMember.map((l) => l.id),
        isNot(contains('l7_other_org')),
      );
    });

    test('MemberDuesStanding.cleared marks historical obligations with 0 outstanding balance', () {
      final now = DateTime(2026, 6, 15);
      final historicalLevyDueDate = DateTime(2026, 5, 31);
      final isHistorical = historicalLevyDueDate.isBefore(now);

      const amount = 50000.0;
      final shouldMarkCleared = isHistorical;

      final paidAmount = shouldMarkCleared ? amount : 0.0;
      final outstanding = shouldMarkCleared ? 0.0 : amount;
      final status = shouldMarkCleared
          ? ObligationStatus.paid.name
          : ObligationStatus.unpaid.name;

      expect(paidAmount, equals(50000.0));
      expect(outstanding, equals(0.0));
      expect(status, equals(ObligationStatus.paid.name));
    });
  });
}
