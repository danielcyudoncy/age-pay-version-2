// test/features/members/member_profile_screen_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cls/core/constants/enums.dart';
import 'package:cls/features/auth/controllers/auth_provider.dart';
import 'package:cls/features/auth/models/user_model.dart';
import 'package:cls/features/auth/services/auth_service.dart';
import 'package:cls/features/dashboard/controllers/treasurer_dashboard_provider.dart';
import 'package:cls/features/members/models/member_model.dart';
import 'package:cls/features/members/repositories/member_repository.dart';
import 'package:cls/features/members/views/member_profile_screen.dart';

class _MockAuthService implements AuthService {
  final UserModel? user;
  _MockAuthService(this.user);

  @override
  Future<UserModel?> getCurrentUser() async => user;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MockMemberRepo implements MemberRepository {
  final MemberModel? member;
  _MockMemberRepo(this.member);

  @override
  Future<MemberModel?> getMemberByUserId(String userId) async => member;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
    'MemberProfileScreen displays properly spaced role displayName under Account',
    (tester) async {
      final proUser = UserModel(
        uid: 'u-pro',
        organizationId: 'org-1',
        email: 'pro@agepay.org',
        displayName: 'Comrade PRO',
        phoneNumber: '+2348011223344',
        role: UserRole.publicRelationsOfficer,
        branchName: 'Lagos Branch',
        createdAt: DateTime(2026, 1, 1),
      );

      final member = MemberModel(
        id: 'm-1',
        userId: 'u-pro',
        fullName: 'Comrade PRO',
        email: 'pro@agepay.org',
        phoneNumber: '+2348011223344',
        dateOfBirth: DateTime(1990, 5, 1),
        joinedDate: DateTime(2026, 1, 1),
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authServiceProvider.overrideWith((ref) => _MockAuthService(proUser)),
            authProvider.overrideWith((ref) {
              final notifier = AuthNotifier(ref.watch(authServiceProvider));
              notifier.state = AsyncValue.data(proUser);
              return notifier;
            }),
            memberRepositoryProvider.overrideWith(
              (ref) => _MockMemberRepo(member),
            ),
            memberByUserIdProvider(proUser.uid).overrideWith(
              (ref) async => member,
            ),
          ],
          child: const MaterialApp(home: MemberProfileScreen()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Account'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(find.text('Account'), findsOneWidget);
      expect(find.text('Public Relations Officer'), findsOneWidget);
      expect(find.text('PUBLICRELATIONSOFFICER'), findsNothing);
    },
  );
}
