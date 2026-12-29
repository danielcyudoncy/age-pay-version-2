import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/enums.dart';
import '../../auth/controllers/auth_provider.dart';
import '../../national/controllers/national_provider.dart';
import '../models/meeting_model.dart';
import '../repositories/meeting_repository.dart';

final meetingRepositoryProvider = Provider<MeetingRepository>(
  (ref) => MeetingRepository(),
);

final meetingsStreamProvider =
    StreamProvider.autoDispose<List<MeetingModel>>((ref) {
      final user = ref.watch(authProvider).valueOrNull;
      if (user == null) return const Stream.empty();

      final activeScope = ref.watch(activeExecutiveScopeProvider);
      final isNationalScope = activeScope == ExecutiveScope.national &&
          (user.nationalRole != null || user.role == UserRole.superAdmin);
      final orgFilter =
          user.role == UserRole.superAdmin ? null : user.organizationId;

      return ref
          .watch(meetingRepositoryProvider)
          .getMeetings(organizationId: orgFilter)
          .map((meetings) {
        final orgScoped = user.role == UserRole.superAdmin
            ? meetings
            : meetings
                .where((m) =>
                    m.organizationId.isEmpty ||
                    m.organizationId == user.organizationId)
                .toList();
        if (isNationalScope) {
          // In national scope, show national-tier meetings and conventions
          return orgScoped
              .where((m) => m.scope == 'national' || m.branchId == 'national')
              .toList();
        }
        if (user.branchId != null && user.branchId!.isNotEmpty) {
          return orgScoped
              .where(
                (m) =>
                    (m.branchId == user.branchId && m.scope != 'national') ||
                    (m.scope == 'national' && m.targetAudience == 'all'),
              )
              .toList();
        }
        if (user.role == UserRole.superAdmin) {
          return orgScoped;
        }
        // If user has no branch assignment, only show national meetings so branch meetings remain private
        return orgScoped
            .where((m) => m.scope == 'national' || m.branchId == 'national')
            .toList();
      });
    });

final singleMeetingStreamProvider =
    StreamProvider.autoDispose.family<MeetingModel?, String>((ref, meetingId) {
      return ref.watch(meetingRepositoryProvider).getMeetingStream(meetingId);
    });

final meetingControllerProvider = Provider<MeetingController>((ref) {
  return MeetingController(ref.watch(meetingRepositoryProvider));
});

class MeetingController {
  final MeetingRepository _repository;

  MeetingController(this._repository);

  Future<MeetingModel?> getMeetingById(String id) {
    return _repository.getMeetingById(id);
  }

  Future<String> createMeeting({
    required String title,
    String? venue,
    String? organizationId,
    required DateTime meetingDate,
    required String createdBy,
    String targetAudience = 'all',
    String scope = 'branch',
    String? branchId,
    double sittingDuesAmount = 0.0,
  }) {
    return _repository.createMeeting(
      title: title,
      venue: venue,
      organizationId: organizationId,
      meetingDate: meetingDate,
      createdBy: createdBy,
      targetAudience: targetAudience,
      scope: scope,
      branchId: branchId,
      sittingDuesAmount: sittingDuesAmount,
    );
  }

  Future<void> updateMeeting(MeetingModel meeting) {
    return _repository.updateMeeting(meeting);
  }

  Future<void> deleteMeeting(String id) {
    return _repository.deleteMeeting(id);
  }

  Future<Map<String, String>> uploadMinutesFile(
    String meetingId,
    File file,
    String fileName,
  ) {
    return _repository.uploadMinutesFile(meetingId, file, fileName);
  }
}
