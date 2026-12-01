import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cls/core/constants/enums.dart';
import 'package:cls/features/admin/controllers/admin_provider.dart';
import 'package:cls/features/admin/models/license_payment_model.dart';
import 'package:cls/features/admin/models/organization_model.dart';
import 'package:cls/features/admin/models/system_settings_model.dart';
import 'package:cls/features/admin/views/admin_dashboard.dart';
import 'package:cls/features/admin/widgets/license_verification_dialog.dart';
import 'package:cls/features/auth/controllers/auth_provider.dart';
import 'package:cls/features/auth/models/user_model.dart';
import 'package:cls/features/auth/services/auth_service.dart';
import 'package:cls/features/notifications/models/notification_model.dart';
import 'package:cls/features/notifications/repositories/notification_repository.dart';
import 'package:cls/features/settings/views/annual_license_screen.dart';
import 'package:cls/features/settings/widgets/license_status_banner.dart';
import 'package:cls/features/dashboard/controllers/treasurer_dashboard_provider.dart'
    show allPaymentsStreamProvider;

class _MockAuthService implements AuthService {
  final UserModel? user;
  _MockAuthService(this.user);

  @override
  Future<UserModel?> getCurrentUser() async => user;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Override _authOverride(UserModel user) {
  return authProvider.overrideWith((ref) {
    final notifier = AuthNotifier(_MockAuthService(user));
    notifier.state = AsyncValue.data(user);
    return notifier;
  });
}

void main() {
  group('OrganizationModel License Rejection & Audit Fields', () {
    test('isLicenseRejected is true only when rejected after submission/approval', () {
      final t1 = DateTime(2026, 6, 1, 10, 0);
      final t2 = DateTime(2026, 6, 1, 12, 0);
      final t3 = DateTime(2026, 6, 2, 9, 0);

      final rejectedOrg = OrganizationModel(
        id: 'org-r1',
        name: 'Rejected Org',
        slug: 'rejected-org',
        subscriptionStatus: 'expired',
        licenseSubmittedAt: t1,
        licenseRejectedAt: t2,
        licenseRejectionReason: 'Blurred transfer slip',
        licenseRejectedBy: 'admin@agepay.com',
        createdAt: t1,
        updatedAt: t2,
      );

      expect(rejectedOrg.isLicenseRejected, isTrue);

      // Re-submitted after rejection -> no longer rejected
      final resubmittedOrg = rejectedOrg.copyWith(
        subscriptionStatus: 'pending_verification',
        licenseSubmittedAt: t3,
      );
      expect(resubmittedOrg.isLicenseRejected, isFalse);

      // Approved after rejection -> no longer rejected
      final approvedOrg = rejectedOrg.copyWith(
        subscriptionStatus: 'active',
        licenseApprovedAt: t3,
      );
      expect(approvedOrg.isLicenseRejected, isFalse);
    });

    test('toFirestore serializes new license audit fields cleanly', () {
      final now = DateTime(2026, 6, 15);
      final org = OrganizationModel(
        id: 'org-s1',
        name: 'Serial Org',
        slug: 'serial-org',
        subscriptionStatus: 'expired',
        licenseSubmittedBy: 'treasurer@org.com',
        licenseApprovedAt: now,
        licenseRejectionReason: 'Amount mismatch',
        licenseRejectedBy: 'superadmin@agepay.com',
        licenseRejectedAt: now,
        createdAt: now,
        updatedAt: now,
      );

      final map = org.toFirestore();
      expect(map['licenseSubmittedBy'], 'treasurer@org.com');
      expect(map['licenseRejectionReason'], 'Amount mismatch');
      expect(map['licenseRejectedBy'], 'superadmin@agepay.com');
      expect(map['licenseApprovedAt'], isA<Timestamp>());
      expect(map['licenseRejectedAt'], isA<Timestamp>());
    });
  });

  group('LicensePaymentModel', () {
    test('tracks status helpers and includes required Firestore standard fields', () {
      final now = DateTime(2026, 6, 15);
      final record = LicensePaymentModel(
        id: 'lp-1',
        organizationId: 'org-1',
        organizationName: 'Abiriba Union',
        amount: 35000,
        bankName: 'GTBank',
        reference: 'TRF-2026-001',
        proofUrl: 'https://example.com/slip.jpg',
        status: 'pending',
        submittedBy: 'pres@abiriba.org',
        createdBy: 'uid-pres',
        createdAt: now,
        updatedAt: now,
      );

      expect(record.isPending, isTrue);
      expect(record.isApproved, isFalse);
      expect(record.isRejected, isFalse);

      final map = record.toFirestore();
      expect(map['id'], 'lp-1');
      expect(map['organizationId'], 'org-1');
      expect(map['createdBy'], 'uid-pres');
      expect(map['createdAt'], isA<Timestamp>());
      expect(map['updatedAt'], isA<Timestamp>());
    });
  });

  group('NotificationRepository superAdmin targetRole isolation', () {
    test('only UserRole.superAdmin receives superAdmin-targeted notifications', () {
      final repo = NotificationRepository();
      final notif = NotificationModel(
        id: 'n1',
        title: 'License Payment Submitted',
        body: 'Org submitted payment proof',
        type: 'license_payment',
        organizationId: 'org-1',
        targetRole: 'superAdmin',
        receivedAt: DateTime.now(),
      );

      expect(repo.isNotificationForUser(notif, 'u-sa', UserRole.superAdmin), isTrue);
      expect(repo.isNotificationForUser(notif, 'u-pres', UserRole.president), isFalse);
      expect(repo.isNotificationForUser(notif, 'u-sec', UserRole.secretary), isFalse);
      expect(repo.isNotificationForUser(notif, 'u-mem', UserRole.member), isFalse);
    });
  });

  group('License UI & SuperAdmin Alerts', () {
    testWidgets('LicenseStatusBanner displays rejection reason for executives', (tester) async {
      final now = DateTime.now();
      final org = OrganizationModel(
        id: 'org-rej',
        name: 'Rejected Test Org',
        slug: 'rejected-test',
        subscriptionStatus: 'expired',
        subscriptionExpiresAt: now.subtract(const Duration(days: 3)),
        licenseSubmittedAt: now.subtract(const Duration(days: 1)),
        licenseRejectedAt: now,
        licenseRejectionReason: 'Transfer reference not found',
        createdAt: now.subtract(const Duration(days: 70)),
        updatedAt: now,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LicenseStatusBanner(org: org, isExecutive: true),
          ),
        ),
      );

      expect(find.text('License Payment Proof Rejected'), findsOneWidget);
      expect(find.textContaining('Transfer reference not found'), findsOneWidget);
      expect(find.text('Re-upload Proof'), findsOneWidget);
    });

    testWidgets('AdminDashboard shows pending license review alert and navigates to License Pending', (tester) async {
      final now = DateTime.now();
      final superAdmin = UserModel(
        uid: 'sa-1',
        organizationId: 'org-home',
        email: 'danielcyudoncy@gmail.com',
        displayName: 'Super Admin',
        phoneNumber: '08000000000',
        role: UserRole.superAdmin,
        createdAt: now,
      );
      final pendingOrg = OrganizationModel(
        id: 'org-pending-lic',
        name: 'Awaiting Activation Union',
        slug: 'awaiting-union',
        isActive: true,
        verificationStatus: 'verified',
        subscriptionStatus: 'pending_verification',
        licenseProofUrl: 'https://example.com/receipt.jpg',
        createdAt: now,
        updatedAt: now,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authServiceProvider.overrideWithValue(_MockAuthService(superAdmin)),
            _authOverride(superAdmin),
            organizationsStreamProvider.overrideWith((ref) => Stream.value([pendingOrg])),
            allUsersStreamProvider.overrideWith((ref) => Stream.value([superAdmin])),
            allPaymentsStreamProvider.overrideWith((ref) => Stream.value(const [])),
            currentOrganizationProvider.overrideWith((ref) => Stream.value(pendingOrg)),
          ],
          child: const MaterialApp(
            home: AdminDashboard(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('1 License Payment Pending Review'), findsOneWidget);
      expect(find.text('Review & Activate'), findsOneWidget);

      await tester.tap(find.text('Review & Activate'));
      await tester.pumpAndSettle();

      expect(find.text('Organisations'), findsOneWidget);
      expect(find.text('Awaiting Activation Union'), findsOneWidget);
    });

    testWidgets('AnnualLicenseScreen hides payment form for regular members and shows executive guidance', (tester) async {
      final now = DateTime.now();
      final regularMember = UserModel(
        uid: 'mem-1',
        organizationId: 'org-1',
        email: 'member@org.com',
        displayName: 'Regular Member',
        phoneNumber: '08011112222',
        role: UserRole.member,
        createdAt: now,
      );
      final org = OrganizationModel(
        id: 'org-1',
        name: 'Member Org',
        slug: 'member-org',
        subscriptionStatus: 'expired',
        subscriptionExpiresAt: now.subtract(const Duration(days: 20)),
        createdAt: now.subtract(const Duration(days: 90)),
        updatedAt: now,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authServiceProvider.overrideWithValue(_MockAuthService(regularMember)),
            _authOverride(regularMember),
            organizationByIdStreamProvider('org-1').overrideWith((ref) => Stream.value(org)),
            systemSettingsStreamProvider.overrideWith((ref) => Stream.value(SystemSettingsModel.defaults())),
            orgLicensePaymentsStreamProvider('org-1').overrideWith((ref) => Stream.value(const [])),
          ],
          child: const MaterialApp(
            home: AnnualLicenseScreen(organizationId: 'org-1'),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Submit License Payment Proof'), findsNothing);
      expect(find.textContaining('Only organisation executives'), findsOneWidget);
    });

    testWidgets('AnnualLicenseScreen hides SuperAdmin review card once license is approved/active', (tester) async {
      final now = DateTime.now();
      final superAdmin = UserModel(
        uid: 'sa-1',
        organizationId: 'org-1',
        email: 'danielcyudoncy@gmail.com',
        displayName: 'Super Admin',
        phoneNumber: '08000000000',
        role: UserRole.superAdmin,
        createdAt: now,
      );
      final activeOrg = OrganizationModel(
        id: 'org-1',
        name: 'Active Org',
        slug: 'active-org',
        subscriptionStatus: 'active',
        subscriptionTier: 'pro',
        subscriptionExpiresAt: now.add(const Duration(days: 365)),
        licenseProofUrl: 'https://example.com/old-slip.jpg',
        createdAt: now,
        updatedAt: now,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authServiceProvider.overrideWithValue(_MockAuthService(superAdmin)),
            _authOverride(superAdmin),
            organizationByIdStreamProvider('org-1').overrideWith((ref) => Stream.value(activeOrg)),
            systemSettingsStreamProvider.overrideWith((ref) => Stream.value(SystemSettingsModel.defaults())),
            orgLicensePaymentsStreamProvider('org-1').overrideWith((ref) => Stream.value(const [])),
          ],
          child: const MaterialApp(
            home: AnnualLicenseScreen(organizationId: 'org-1'),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('SuperAdmin Review Panel'), findsNothing);
      expect(find.text('Software License Active'), findsOneWidget);
    });

    testWidgets('LicenseVerificationDialog shows Not specified and configured fee instead of hardcoded 35000', (tester) async {
      final now = DateTime.now();
      final orgNoAmount = OrganizationModel(
        id: 'org-no-amt',
        name: 'Fee Check Org',
        slug: 'fee-check',
        subscriptionStatus: 'pending_verification',
        createdAt: now,
        updatedAt: now,
      );
      final customSettings = SystemSettingsModel(
        annualLicenseFee: 50000,
        updatedAt: now,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            systemSettingsStreamProvider.overrideWith((ref) => Stream.value(customSettings)),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: LicenseVerificationDialog(organization: orgNoAmount),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Not specified'), findsWidgets);
      expect(find.text('₦50,000'), findsOneWidget);
      expect(find.text('₦35,000'), findsNothing);
    });

    testWidgets('AnnualLicenseScreen pre-fills live configured fee rather than locking default 35000 while loading', (tester) async {
      final now = DateTime.now();
      final president = UserModel(
        uid: 'pres-1',
        organizationId: 'org-fee',
        email: 'pres@org.com',
        displayName: 'Org President',
        phoneNumber: '08011112222',
        role: UserRole.president,
        createdAt: now,
      );
      final org = OrganizationModel(
        id: 'org-fee',
        name: 'Live Fee Org',
        slug: 'live-fee-org',
        subscriptionStatus: 'active',
        createdAt: now,
        updatedAt: now,
      );
      final customSettings = SystemSettingsModel(
        annualLicenseFee: 60000,
        updatedAt: now,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authServiceProvider.overrideWithValue(_MockAuthService(president)),
            _authOverride(president),
            organizationByIdStreamProvider('org-fee').overrideWith((ref) => Stream.value(org)),
            systemSettingsStreamProvider.overrideWith((ref) async* {
              await Future<void>.delayed(const Duration(milliseconds: 20));
              yield customSettings;
            }),
            orgLicensePaymentsStreamProvider('org-fee').overrideWith((ref) => Stream.value(const [])),
          ],
          child: const MaterialApp(
            home: AnnualLicenseScreen(organizationId: 'org-fee'),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();

      expect(find.text('₦60,000 / Year'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, '60000'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, '35000'), findsNothing);
    });
  });
}
