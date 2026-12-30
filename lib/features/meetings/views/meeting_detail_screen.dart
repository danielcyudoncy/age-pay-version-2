import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:cls/core/constants/enums.dart';
import 'package:cls/core/theme/app_theme.dart';
import 'package:cls/features/admin/controllers/admin_provider.dart';
import 'package:cls/features/auth/controllers/auth_provider.dart';
import 'package:cls/features/meetings/controllers/meeting_provider.dart';
import 'package:cls/features/meetings/models/meeting_model.dart';
import 'package:cls/features/meetings/models/meeting_resolution_model.dart';
import 'package:cls/features/national/controllers/national_provider.dart';
import 'package:cls/features/notifications/controllers/notification_provider.dart';
import 'package:cls/features/notifications/models/notification_model.dart';
import 'package:cls/features/secretary/controllers/secretary_dashboard_provider.dart';
import 'package:cls/features/secretary/models/announcement_model.dart';
import 'package:cls/features/settings/widgets/read_only_license_dialog.dart';
import 'meeting_minutes_reader_screen.dart';
import '../widgets/meeting_rsvp_card.dart';
import '../widgets/meeting_excuses_section.dart';
import 'package:cls/features/financial_secretary/controllers/sitting_collection_provider.dart';
import 'package:cls/features/financial_secretary/widgets/sitting_readout_sheet.dart';
import 'package:cls/features/payments/views/make_payment_screen.dart';
import 'package:cls/features/payments/views/cash_payment_screen.dart';
import 'package:cls/features/dashboard/controllers/member_dashboard_provider.dart'
    show memberPaymentsStreamProvider;
import 'package:cls/features/payments/models/payment_model.dart';

class MeetingDetailScreen extends ConsumerStatefulWidget {
  final MeetingModel? meeting;
  final bool readOnly;

  const MeetingDetailScreen({super.key, this.meeting, this.readOnly = false});

  @override
  ConsumerState<MeetingDetailScreen> createState() =>
      _MeetingDetailScreenState();
}

class _MeetingDetailScreenState extends ConsumerState<MeetingDetailScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _venueController = TextEditingController();
  final _minutesController = TextEditingController();
  final _sittingDuesController = TextEditingController();
  final _picker = ImagePicker();

  DateTime? _selectedDate;
  File? _pickedFile;
  String? _pickedFileName;
  bool _removeFile = false;
  bool _isSaving = false;
  String? _error;
  String _targetAudience = 'all';
  MeetingModel? _currentMeeting;

  bool get _isNew => widget.meeting == null;

  @override
  void initState() {
    super.initState();
    _currentMeeting = widget.meeting;
    final meeting = widget.meeting;
    if (meeting != null) {
      _titleController.text = meeting.title;
      _venueController.text = meeting.venue;
      _minutesController.text = meeting.minutesText ?? '';
      _selectedDate = meeting.meetingDate;
      _targetAudience = meeting.targetAudience;
      if (meeting.sittingDuesAmount > 0) {
        _sittingDuesController.text =
            meeting.sittingDuesAmount.toStringAsFixed(0);
      }
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _venueController.dispose();
    _minutesController.dispose();
    _sittingDuesController.dispose();
    super.dispose();
  }

  Future<void> _pickDateTime() async {
    final now = DateTime.now();
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? now,
      firstDate: DateTime(2000),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (pickedDate != null && mounted) {
      final initialTime = _selectedDate != null
          ? TimeOfDay.fromDateTime(_selectedDate!)
          : const TimeOfDay(hour: 10, minute: 0);
      final pickedTime = await showTimePicker(
        context: context,
        initialTime: initialTime,
      );
      if (pickedTime != null) {
        setState(() {
          _selectedDate = DateTime(
            pickedDate.year,
            pickedDate.month,
            pickedDate.day,
            pickedTime.hour,
            pickedTime.minute,
          );
        });
      } else {
        setState(() => _selectedDate = pickedDate);
      }
    }
  }

  Future<void> _pickMinutesFile() async {
    final picked = await _picker.pickImage(source: ImageSource.gallery);
    if (picked != null) {
      setState(() {
        _pickedFile = File(picked.path);
        _pickedFileName = picked.name;
        _removeFile = false;
      });
    }
  }

  Future<void> _showAdoptionDialog() async {
    final movedByController = TextEditingController();
    final secondedByController = TextEditingController();
    final notesController = TextEditingController();
    final formKey = GlobalKey<FormState>();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.verified, color: Colors.green, size: 28),
        title: const Text('Adopt Meeting Minutes', textAlign: TextAlign.center),
        content: SingleChildScrollView(
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Record the formal motion and seconding to adopt these minutes as true proceedings of the assembly.',
                  style: TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: movedByController,
                  decoration: const InputDecoration(
                    labelText: 'Motion Moved By (Proposer) *',
                    hintText: 'e.g. Chief Okoro, Bro Emeka',
                    prefixIcon: Icon(Icons.person),
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Proposer is required' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: secondedByController,
                  decoration: const InputDecoration(
                    labelText: 'Seconded By *',
                    hintText: 'e.g. Elder Nnamdi',
                    prefixIcon: Icon(Icons.person_outline),
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Seconder is required' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: notesController,
                  decoration: const InputDecoration(
                    labelText: 'Corrections / Amendments (Optional)',
                    hintText: 'e.g. Adopted with amendment to paragraph 3',
                    prefixIcon: Icon(Icons.edit_note),
                    border: OutlineInputBorder(),
                  ),
                  maxLines: 2,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: Colors.green),
            icon: const Icon(Icons.check, size: 18),
            label: const Text('Adopt & Ratify'),
            onPressed: () {
              if (formKey.currentState?.validate() == true) {
                Navigator.pop(ctx, true);
              }
            },
          ),
        ],
      ),
    );

    if (confirmed == true && _currentMeeting != null) {
      final user = ref.read(authProvider).valueOrNull;
      final activeScope = ref.read(activeExecutiveScopeProvider);
      final effectiveRole = (activeScope == ExecutiveScope.national && user?.nationalRole != null)
          ? user!.nationalRole!
          : user?.role;
      final isSecretary = user != null &&
          (effectiveRole == UserRole.secretary ||
              effectiveRole == UserRole.viceSecretary ||
              user.role == UserRole.superAdmin);
      if (!isSecretary) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Only the Secretariat can record minutes adoption.'),
            ),
          );
        }
        return;
      }

      final repo = ref.read(meetingRepositoryProvider);
      final moved = movedByController.text.trim();
      final seconded = secondedByController.text.trim();
      final notes = notesController.text.trim();

      await repo.adoptMinutes(
        meetingId: _currentMeeting!.id,
        movedBy: moved,
        secondedBy: seconded,
        notes: notes.isNotEmpty ? notes : null,
      );

      ref.invalidate(meetingsStreamProvider);

      setState(() {
        _currentMeeting = _currentMeeting!.copyWith(
          isAdopted: true,
          adoptedAt: DateTime.now(),
          movedBy: moved,
          secondedBy: seconded,
          adoptionNotes: notes.isNotEmpty ? notes : null,
        );
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: Colors.green,
            content: Text('Meeting minutes formally adopted and ratified!'),
          ),
        );
      }
    }
  }

  Future<void> _showAddResolutionDialog() async {
    final user = ref.read(authProvider).valueOrNull;
    final activeScope = ref.read(activeExecutiveScopeProvider);
    final effectiveRole = (activeScope == ExecutiveScope.national && user?.nationalRole != null)
        ? user!.nationalRole!
        : user?.role;
    final isSecretary = user != null &&
        (effectiveRole == UserRole.secretary ||
            effectiveRole == UserRole.viceSecretary ||
            user.role == UserRole.superAdmin);
    if (!isSecretary) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Only the Secretariat can add action items or resolutions.'),
          ),
        );
      }
      return;
    }

    final titleController = TextEditingController();
    final assigneeController = TextEditingController();
    DateTime? dueDate;
    final formKey = GlobalKey<FormState>();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Add Action Item / Resolution'),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextFormField(
                    controller: titleController,
                    decoration: const InputDecoration(
                      labelText: 'Resolution / Action Required *',
                      hintText: 'e.g. Audit Committee to inspect town hall roof',
                      border: OutlineInputBorder(),
                    ),
                    maxLines: 2,
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Title is required' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: assigneeController,
                    decoration: const InputDecoration(
                      labelText: 'Assigned To (Person/Committee)',
                      hintText: 'e.g. Provost, Works Committee',
                      prefixIcon: Icon(Icons.assignment_ind_outlined),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.event_outlined),
                    title: Text(
                      dueDate == null
                          ? 'Select Due Date (Optional)'
                          : 'Due: ${DateFormat('MMM dd, yyyy').format(dueDate!)}',
                    ),
                    trailing: dueDate != null
                        ? IconButton(
                            icon: const Icon(Icons.clear, size: 18),
                            onPressed: () => setDialogState(() => dueDate = null),
                          )
                        : null,
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: DateTime.now().add(const Duration(days: 7)),
                        firstDate: DateTime.now().subtract(const Duration(days: 30)),
                        lastDate: DateTime.now().add(const Duration(days: 365)),
                      );
                      if (picked != null) {
                        setDialogState(() => dueDate = picked);
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (formKey.currentState?.validate() == true) {
                  Navigator.pop(ctx, true);
                }
              },
              child: const Text('Add Resolution'),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true && _currentMeeting != null) {
      final resolution = MeetingResolutionModel(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        title: titleController.text.trim(),
        assigneeName: assigneeController.text.trim().isNotEmpty
            ? assigneeController.text.trim()
            : null,
        dueDate: dueDate,
      );

      final repo = ref.read(meetingRepositoryProvider);
      await repo.addResolution(
        meetingId: _currentMeeting!.id,
        resolution: resolution,
      );

      ref.invalidate(meetingsStreamProvider);

      setState(() {
        _currentMeeting = _currentMeeting!.copyWith(
          resolutions: [..._currentMeeting!.resolutions, resolution],
        );
      });
    }
  }

  Future<void> _toggleResolution(MeetingResolutionModel r) async {
    if (_currentMeeting == null) return;
    final user = ref.read(authProvider).valueOrNull;
    final activeScope = ref.read(activeExecutiveScopeProvider);
    final effectiveRole = (activeScope == ExecutiveScope.national && user?.nationalRole != null)
        ? user!.nationalRole!
        : user?.role;
    final isSecretary = user != null &&
        (effectiveRole == UserRole.secretary ||
            effectiveRole == UserRole.viceSecretary ||
            user.role == UserRole.superAdmin);
    if (!isSecretary) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Only the Secretariat can update action item status.'),
          ),
        );
      }
      return;
    }

    final repo = ref.read(meetingRepositoryProvider);
    final nextStatus = !r.isCompleted;

    await repo.toggleResolution(
      meetingId: _currentMeeting!.id,
      resolutionId: r.id,
      isCompleted: nextStatus,
      completedBy: user.displayName,
    );

    ref.invalidate(meetingsStreamProvider);

    setState(() {
      final updated = _currentMeeting!.resolutions.map((item) {
        if (item.id == r.id) {
          return item.copyWith(
            isCompleted: nextStatus,
            completedAt: nextStatus ? DateTime.now() : null,
            completedBy: nextStatus ? user.displayName : null,
          );
        }
        return item;
      }).toList();
      _currentMeeting = _currentMeeting!.copyWith(resolutions: updated);
    });
  }

  Future<void> _save({bool publishAndNotify = false}) async {
    final org = ref.read(currentOrganizationProvider).valueOrNull;
    if (org != null && org.isReadOnly) {
      ReadOnlyLicenseDialog.show(
        context,
        actionName: _isNew ? 'scheduling a meeting' : 'updating meeting details',
      );
      return;
    }
    if (!_formKey.currentState!.validate()) return;
    if (_selectedDate == null) {
      setState(() => _error = 'Please select the meeting date & time');
      return;
    }
    final user = ref.read(authProvider).valueOrNull;
    if (user == null) {
      setState(() => _error = 'Session expired. Please sign in again.');
      return;
    }

    final activeScope = ref.read(activeExecutiveScopeProvider);
    final effectiveRole = (activeScope == ExecutiveScope.national && user.nationalRole != null)
        ? user.nationalRole!
        : user.role;
    final isSecretary = effectiveRole == UserRole.secretary ||
        effectiveRole == UserRole.viceSecretary ||
        user.role == UserRole.superAdmin;

    if (publishAndNotify && !isSecretary) {
      setState(() {
        _error = 'Only the Secretariat is authorized to publish meeting minutes.';
      });
      return;
    }

    if (!_isNew && !isSecretary) {
      setState(() {
        _error = 'Only the Secretariat is authorized to record and update meeting minutes.';
      });
      return;
    }

    final rawMinutes = _minutesController.text.trim();
    final hasMinutesContent = rawMinutes.isNotEmpty ||
        _pickedFile != null ||
        (widget.meeting?.minutesFileUrl != null && !_removeFile);

    if (publishAndNotify && !hasMinutesContent) {
      setState(() {
        _error = 'Please enter minutes or attach a file before publishing to members.';
      });
      return;
    }

    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      final controller = ref.read(meetingControllerProvider);
      final title = _titleController.text.trim();
      final venue = _venueController.text.trim();
      final minutesText = rawMinutes.isEmpty ? null : rawMinutes;

      String? minutesFileUrl = _removeFile
          ? null
          : widget.meeting?.minutesFileUrl;
      String? minutesFileName = _removeFile
          ? null
          : widget.meeting?.minutesFileName;

      final orgId = user.organizationId.isNotEmpty
          ? user.organizationId
          : user.uid;

      final activeScope = ref.read(activeExecutiveScopeProvider);
      final isNational = activeScope == ExecutiveScope.national &&
          (user.nationalRole != null || user.role == UserRole.superAdmin);
      final meetingScope =
          widget.meeting?.scope ?? (isNational ? 'national' : 'branch');
      final meetingBranchId =
          widget.meeting?.branchId ?? (isNational ? 'national' : user.branchId);

      final sittingDues =
          double.tryParse(_sittingDuesController.text.trim()) ?? 0.0;

      final id =
          widget.meeting?.id ??
          await controller.createMeeting(
            title: title,
            venue: venue,
            organizationId: orgId,
            meetingDate: _selectedDate!,
            createdBy: user.uid,
            targetAudience: _targetAudience,
            scope: meetingScope,
            branchId: meetingBranchId,
            sittingDuesAmount: sittingDues,
          );

      if (_pickedFile != null && _pickedFileName != null) {
        final result = await controller.uploadMinutesFile(
          id,
          _pickedFile!,
          _pickedFileName!,
        );
        minutesFileUrl = result['url'];
        minutesFileName = result['name'];
      }

      final meeting = MeetingModel(
        id: id,
        organizationId: widget.meeting?.organizationId.isNotEmpty == true
            ? widget.meeting!.organizationId
            : orgId,
        title: title,
        venue: venue,
        meetingDate: _selectedDate!,
        minutesText: minutesText,
        minutesFileUrl: minutesFileUrl,
        minutesFileName: minutesFileName,
        createdAt: widget.meeting?.createdAt ?? DateTime.now(),
        updatedAt: DateTime.now(),
        createdBy: widget.meeting?.createdBy ?? user.uid,
        targetAudience: _targetAudience,
        scope: meetingScope,
        branchId: meetingBranchId,
        isAdopted: _currentMeeting?.isAdopted ?? false,
        adoptedAt: _currentMeeting?.adoptedAt,
        movedBy: _currentMeeting?.movedBy,
        secondedBy: _currentMeeting?.secondedBy,
        adoptionNotes: _currentMeeting?.adoptionNotes,
        resolutions: _currentMeeting?.resolutions ?? const [],
        sittingDuesAmount: sittingDues,
      );

      await controller.updateMeeting(meeting);

      // Automated broadcast for new meetings
      if (_isNew) {
        final formattedDateTime = DateFormat(
          'EEEE, MMM dd, yyyy \u2022 hh:mm a',
        ).format(_selectedDate!);

        final isExecutiveOnly = _targetAudience == 'executives';
        final announcementAudience = isExecutiveOnly
            ? (isNational ? 'nationalexecutives' : 'branchexecutives')
            : (isNational ? 'all' : 'branch');

        // 1. Post to Announcements
        final announcement = AnnouncementModel(
          id: '',
          organizationId: orgId,
          title: isExecutiveOnly
              ? '🏛️ Executive Meeting: $title'
              : '📅 Upcoming Meeting: $title',
          body: isExecutiveOnly
              ? 'An executive meeting session has been scheduled for all executive members.\n\n'
                  '📅 Date & Time: $formattedDateTime\n'
                  '📍 Venue: $venue\n\n'
                  'Please plan to attend and arrive promptly. Attendance is mandatory for all executive officers.'
              : 'A new meeting session has been scheduled for all members.\n\n'
                  '📅 Date & Time: $formattedDateTime\n'
                  '📍 Venue: $venue\n\n'
                  'Please plan to attend and arrive promptly. Attendance is mandatory.',
          category: AnnouncementCategory.meeting,
          isPinned: true,
          announcementDate: _selectedDate!,
          venue: venue,
          createdBy: user.uid,
          targetAudience: announcementAudience,
          targetBranchId: isNational ? null : user.branchId,
          targetBranchName: isNational ? null : user.branchName,
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        );

        final announcementRepo = ref.read(announcementRepositoryProvider);
        await announcementRepo.createAnnouncement(announcement);
        ref.invalidate(announcementsStreamProvider(orgId));

        // 2. Add to in-app Notifications inbox and persist to repository
        final notification = NotificationModel(
          id: 'meet_${DateTime.now().millisecondsSinceEpoch}',
          organizationId: orgId,
          targetRole: isExecutiveOnly ? 'executives' : null,
          title: isExecutiveOnly
              ? 'Executive Meeting Scheduled: $title'
              : 'Meeting Scheduled: $title',
          body: '$formattedDateTime at $venue',
          type: 'meeting',
          payload: id,
          targetBranchId: isNational ? null : user.branchId,
          receivedAt: DateTime.now(),
        );

        try {
          final notificationRepo = ref.read(notificationRepositoryProvider);
          await notificationRepo.sendNotification(notification);
        } catch (_) {}

        final notificationNotifier = ref.read(
          notificationListProvider.notifier,
        );
        notificationNotifier.addNotification(notification);
      } else if (publishAndNotify) {
        final formattedDateTime = DateFormat(
          'EEEE, MMM dd, yyyy \u2022 hh:mm a',
        ).format(_selectedDate!);

        final isExecutiveOnly = _targetAudience == 'executives';
        final announcementAudience = isExecutiveOnly
            ? (isNational ? 'nationalexecutives' : 'branchexecutives')
            : (isNational ? 'all' : 'branch');

        // 1. Post to Announcements for Minutes Published
        final announcement = AnnouncementModel(
          id: '',
          organizationId: orgId,
          title: isExecutiveOnly
              ? '🏛️ Executive Minutes Published: $title'
              : '📝 Meeting Minutes Published: $title',
          body: isExecutiveOnly
              ? 'The official minutes and deliberations for the executive meeting held on $formattedDateTime have been recorded and published.\n\n'
                  '📍 Venue: ${venue.isNotEmpty ? venue : 'Executive Secretariat'}\n\n'
                  'Executive officers can now read the recorded proceedings, resolutions, and view attached files in the Meeting Minutes archive.'
              : 'The official minutes and proceedings for the meeting held on $formattedDateTime have been recorded and published by the Secretariat.\n\n'
                  '📍 Venue: ${venue.isNotEmpty ? venue : 'General Meeting'}\n\n'
                  'All members can now view the recorded minutes, attendance records, and download attached documents directly from the Meeting Minutes archive.',
          category: AnnouncementCategory.meeting,
          isPinned: true,
          announcementDate: DateTime.now(),
          venue: venue.isNotEmpty ? venue : null,
          createdBy: user.uid,
          targetAudience: announcementAudience,
          targetBranchId: isNational ? null : user.branchId,
          targetBranchName: isNational ? null : user.branchName,
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        );

        final announcementRepo = ref.read(announcementRepositoryProvider);
        await announcementRepo.createAnnouncement(announcement);
        ref.invalidate(announcementsStreamProvider(orgId));

        // 2. Add to in-app Notifications inbox
        final notification = NotificationModel(
          id: 'min_${DateTime.now().millisecondsSinceEpoch}',
          organizationId: orgId,
          targetRole: isExecutiveOnly ? 'executives' : null,
          title: isExecutiveOnly
              ? 'Executive Minutes Published: $title'
              : 'Meeting Minutes Published: $title',
          body: 'Official minutes for "$title" held on $formattedDateTime are now available.',
          type: 'meeting',
          payload: id,
          targetBranchId: isNational ? null : user.branchId,
          receivedAt: DateTime.now(),
        );

        try {
          final notificationRepo = ref.read(notificationRepositoryProvider);
          await notificationRepo.sendNotification(notification);
        } catch (_) {}

        final notificationNotifier = ref.read(
          notificationListProvider.notifier,
        );
        notificationNotifier.addNotification(notification);
      }

      ref.invalidate(meetingsStreamProvider);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _isNew
                  ? 'Meeting scheduled and broadcast to members!'
                  : (publishAndNotify
                      ? 'Minutes published and broadcast to all members!'
                      : 'Meeting details updated successfully'),
            ),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString());
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Future<void> _openFile(String url) async {
    final uri = Uri.parse(url);
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Could not open file')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final dateTimeFormat = DateFormat('EEE, MMM dd, yyyy \u2022 hh:mm a');

    final user = ref.watch(authProvider).valueOrNull;
    final activeScope = ref.watch(activeExecutiveScopeProvider);
    final effectiveRole = (activeScope == ExecutiveScope.national && user?.nationalRole != null)
        ? user!.nationalRole!
        : user?.role;
    final isSecretary = user != null &&
        (effectiveRole == UserRole.secretary ||
            effectiveRole == UserRole.viceSecretary ||
            user.role == UserRole.superAdmin);
    final isReadOnly = widget.readOnly || (!_isNew && !isSecretary);

    final meetingId = widget.meeting?.id;
    final liveMeetingAsync = meetingId != null
        ? ref.watch(singleMeetingStreamProvider(meetingId))
        : null;

    final currentMeeting =
        liveMeetingAsync?.valueOrNull ?? _currentMeeting ?? widget.meeting;
    if (currentMeeting != null) {
      _currentMeeting = currentMeeting;
      if (isReadOnly) {
        if (_titleController.text != currentMeeting.title) {
          _titleController.text = currentMeeting.title;
        }
        if (_venueController.text != currentMeeting.venue) {
          _venueController.text = currentMeeting.venue;
        }
        if (_minutesController.text != (currentMeeting.minutesText ?? '')) {
          _minutesController.text = currentMeeting.minutesText ?? '';
        }
        _selectedDate = currentMeeting.meetingDate;
        _targetAudience = currentMeeting.targetAudience;
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(
          isReadOnly
              ? 'Meeting Details'
              : (_isNew ? 'New Meeting' : 'Meeting Minutes'),
        ),
        actions: [
          if (isSecretary && isReadOnly && currentMeeting != null)
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              tooltip: 'Edit / Document Minutes',
              onPressed: () {
                Navigator.of(context).pushReplacement(
                  MaterialPageRoute(
                    builder: (_) => MeetingDetailScreen(
                      meeting: currentMeeting,
                      readOnly: false,
                    ),
                  ),
                );
              },
            ),
          if (meetingId != null)
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'Refresh Meeting Details',
              onPressed: () {
                ref.invalidate(singleMeetingStreamProvider(meetingId));
                ref.invalidate(meetingsStreamProvider);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Refreshed meeting details'),
                    duration: Duration(seconds: 1),
                  ),
                );
              },
            ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          child: Form(
            key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null)
                Container(
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.errorContainer.withValues(
                      alpha: 0.3,
                    ),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: theme.colorScheme.errorContainer),
                  ),
                  child: Text(
                    _error!,
                    style: TextStyle(color: theme.colorScheme.onErrorContainer),
                  ),
                ),
              if (isReadOnly && currentMeeting != null) ...[
                _buildReadOnlyMeetingHeader(theme, currentMeeting, dateTimeFormat),
                _buildSittingDuesSection(theme, currentMeeting, user),
              ] else ...[
                TextFormField(
                  controller: _titleController,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Meeting Title',
                    hintText: 'e.g. General Monthly Meeting',
                    prefixIcon: Icon(Icons.title),
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Meeting title is required';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _venueController,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Meeting Venue / Location',
                    hintText: 'e.g. Civic Centre, Town Hall, or Virtual (Zoom)',
                    prefixIcon: Icon(Icons.location_on_outlined),
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Meeting venue is required';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  readOnly: true,
                  onTap: _pickDateTime,
                  decoration: InputDecoration(
                    labelText: 'Meeting Date & Time',
                    prefixIcon: const Icon(Icons.calendar_today),
                    suffixIcon: const Icon(Icons.access_time),
                    border: const OutlineInputBorder(),
                    hintText: _selectedDate == null
                        ? 'Select date and time'
                        : dateTimeFormat.format(_selectedDate!),
                  ),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _sittingDuesController,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Sitting Dues Amount (₦)',
                    hintText:
                        'e.g. 1000 (Optional: Set sitting dues, or leave 0)',
                    prefixIcon: Icon(Icons.payments_outlined),
                    prefixText: '₦ ',
                    border: OutlineInputBorder(),
                    helperText:
                        'Changes per sitting. Members can contribute during the sitting window.',
                  ),
                  validator: (value) {
                    if (value != null && value.trim().isNotEmpty) {
                      final amount = double.tryParse(value.trim());
                      if (amount == null || amount < 0) {
                        return 'Please enter a valid amount';
                      }
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                Text(
                  'Target Audience',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<String>(
                    segments: const [
                      ButtonSegment<String>(
                        value: 'all',
                        icon: Icon(Icons.groups_outlined),
                        label: Text('All Members'),
                      ),
                      ButtonSegment<String>(
                        value: 'executives',
                        icon: Icon(Icons.shield_outlined),
                        label: Text('Executives Only'),
                      ),
                    ],
                    selected: {_targetAudience},
                    onSelectionChanged: (newSelection) {
                      setState(() {
                        _targetAudience = newSelection.first;
                      });
                    },
                    style: SegmentedButton.styleFrom(
                      selectedBackgroundColor: _targetAudience == 'executives'
                          ? Colors.deepOrange.withValues(alpha: 0.15)
                          : theme.colorScheme.primaryContainer,
                      selectedForegroundColor: _targetAudience == 'executives'
                          ? Colors.deepOrange
                          : theme.colorScheme.onPrimaryContainer,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _targetAudience == 'executives'
                      ? 'Only executive members will see this meeting on their dashboard.'
                      : 'All registered members will see this meeting on their dashboard.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],
              if (isReadOnly) ...[
                if (currentMeeting?.hasMinutes == true) ...[
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.green.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: Colors.green.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.verified,
                          color: Colors.green.shade700,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            currentMeeting!.isAdopted
                                ? 'Official Minutes Formally Adopted & Ratified'
                                : 'Official Meeting Minutes Documented & Verified',
                            style: TextStyle(
                              color: AppTheme.statusColor(context, Colors.green),
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Card(
                    elevation: 2,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(
                        color: Colors.green.withValues(alpha: 0.45),
                        width: 1.5,
                      ),
                    ),
                    color: isDark ? theme.colorScheme.surface : Colors.white,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => _openMinutesReader(context, currentMeeting),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: Colors.green.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: const Icon(
                                    Icons.menu_book,
                                    color: Colors.green,
                                    size: 22,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'Official Deliberations & Proceedings',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 15,
                                          color: Colors.green,
                                        ),
                                      ),
                                      Text(
                                        'Tap to read full document',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: theme.colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.copy, size: 18),
                                  tooltip: 'Copy Minutes',
                                  onPressed: () {
                                    final text = currentMeeting.minutesText ?? '';
                                    if (text.isNotEmpty) {
                                      Clipboard.setData(
                                        ClipboardData(text: text),
                                      );
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(
                                          content: Text('Minutes copied to clipboard'),
                                          duration: Duration(seconds: 2),
                                        ),
                                      );
                                    }
                                  },
                                ),
                                IconButton(
                                  icon: const Icon(
                                    Icons.open_in_new,
                                    size: 20,
                                    color: Colors.green,
                                  ),
                                  tooltip: 'Open Full Reader',
                                  onPressed: () => _openMinutesReader(
                                    context,
                                    currentMeeting,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            const Divider(height: 1),
                            const SizedBox(height: 14),
                            SelectableText(
                              (currentMeeting.minutesText != null &&
                                      currentMeeting.minutesText!.trim().isNotEmpty)
                                  ? currentMeeting.minutesText!
                                  : 'Proceedings documented. Tap below to read full proceedings or open attachments.',
                              key: const Key('meeting_minutes_field'),
                              style: TextStyle(
                                fontSize: 15,
                                height: 1.65,
                                color: isDark
                                    ? const Color(0xFFE8ECE9)
                                    : const Color(0xFF1F2937),
                              ),
                            ),
                            const SizedBox(height: 16),
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.green,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                icon: const Icon(
                                  Icons.chrome_reader_mode_outlined,
                                  size: 20,
                                ),
                                label: const Text(
                                  'Read Full Official Minutes',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                  ),
                                ),
                                onPressed: () => _openMinutesReader(
                                  context,
                                  currentMeeting,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (currentMeeting.minutesFileUrl != null &&
                      currentMeeting.minutesFileUrl!.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    _MinutesFilePreview(
                      existingUrl: _removeFile ? null : currentMeeting.minutesFileUrl,
                      existingName: currentMeeting.minutesFileName,
                      pickedFile: _pickedFile,
                      pickedFileName: _pickedFileName,
                      onOpen: _openFile,
                      readOnly: true,
                      onRemove: () {},
                      onUndoRemove: () {},
                    ),
                  ],
                  _buildAdoptionSection(theme, currentMeeting, isReadOnly: isReadOnly),
                  _buildResolutionsSection(theme, currentMeeting, isReadOnly: isReadOnly),
                  const SizedBox(height: 24),
                  MeetingRsvpCard(meetingId: currentMeeting.id),
                  const SizedBox(height: 20),
                  MeetingExcusesSection(meetingId: currentMeeting.id),
                ] else ...[
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.amber.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Colors.amber.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.pending_actions,
                              color: Colors.orange,
                              size: 22,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Meeting Minutes Pending Documentation',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.orange.shade900,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                            if (meetingId != null)
                              IconButton(
                                icon: const Icon(Icons.refresh, size: 20),
                                tooltip: 'Check for updates',
                                onPressed: () {
                                  ref.invalidate(
                                    singleMeetingStreamProvider(meetingId),
                                  );
                                  ref.invalidate(meetingsStreamProvider);
                                },
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'The Secretariat has not recorded official deliberations for this sitting yet. Once published, members will be notified and proceedings will appear here.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (currentMeeting != null) ...[
                    const SizedBox(height: 20),
                    MeetingRsvpCard(meetingId: currentMeeting.id),
                    const SizedBox(height: 20),
                    MeetingExcusesSection(meetingId: currentMeeting.id),
                  ],
                  const SizedBox(height: 20),
                  Text(
                    'Meeting Agenda / Notes',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    key: const Key('meeting_minutes_field'),
                    controller: _minutesController,
                    readOnly: true,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      hintText: 'No agenda or minutes recorded yet.',
                      alignLabelWithHint: true,
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ] else ...[
                if (!_isNew && currentMeeting != null) ...[
                  const SizedBox(height: 20),
                  MeetingRsvpCard(meetingId: currentMeeting.id),
                  const SizedBox(height: 20),
                  MeetingExcusesSection(meetingId: currentMeeting.id),
                ],
                const SizedBox(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Meeting Minutes / Agenda',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (currentMeeting != null) ...[
                      const SizedBox(width: 8),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          foregroundColor: Colors.teal,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        icon: const Icon(Icons.campaign_outlined, size: 16),
                        label: const Text(
                          'Sitting Financials',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                        onPressed: () {
                          ref.read(sittingScopeModeProvider.notifier).state =
                              SittingScopeMode.customDate;
                          ref.read(selectedSittingDateProvider.notifier).state =
                              currentMeeting.meetingDate;
                          ref.read(selectedSittingMeetingTitleProvider.notifier).state =
                              currentMeeting.title;
                          SittingReadoutSheet.show(context);
                        },
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                TextFormField(
                  key: const Key('meeting_minutes_field'),
                  controller: _minutesController,
                  readOnly: false,
                  maxLines: 8,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    hintText:
                        'Type the agenda or minutes of the meeting here...',
                    alignLabelWithHint: true,
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _pickMinutesFile,
                  icon: const Icon(Icons.upload_file),
                  label: const Text('Upload Minutes (image/scan)'),
                ),
                const SizedBox(height: 8),
                _MinutesFilePreview(
                  existingUrl: _removeFile
                      ? null
                      : currentMeeting?.minutesFileUrl,
                  existingName: currentMeeting?.minutesFileName,
                  pickedFile: _pickedFile,
                  pickedFileName: _pickedFileName,
                  onOpen: _openFile,
                  readOnly: false,
                  onRemove: () => setState(() {
                    _removeFile = true;
                    _pickedFile = null;
                    _pickedFileName = null;
                  }),
                  onUndoRemove: () => setState(() => _removeFile = false),
                ),
                _buildAdoptionSection(theme, currentMeeting, isReadOnly: isReadOnly),
                _buildResolutionsSection(theme, currentMeeting, isReadOnly: isReadOnly),
                const SizedBox(height: 20),
                if (_isNew)
                  SizedBox(
                    height: 48,
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primary(context),
                        foregroundColor: Colors.white,
                      ),
                      onPressed: _isSaving ? null : () => _save(),
                      icon: _isSaving
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.send),
                      label: Text(
                        _isSaving
                            ? 'Scheduling...'
                            : 'Schedule & Notify Members',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                    ),
                  )
                else ...[
                  SizedBox(
                    height: 48,
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primary(context),
                        foregroundColor: Colors.white,
                      ),
                      onPressed: _isSaving ? null : () => _save(publishAndNotify: true),
                      icon: _isSaving
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.campaign_outlined),
                      label: Text(
                        _isSaving ? 'Publishing...' : 'Publish Minutes & Notify Members',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 46,
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _isSaving ? null : () => _save(publishAndNotify: false),
                      icon: const Icon(Icons.save_outlined),
                      label: const Text('Save Details (Without Notifying)'),
                    ),
                  ),
                ],
              ],
              SizedBox(height: MediaQuery.paddingOf(context).bottom + 24),
            ],
          ),
        ),
      ),
    ),
  );
  }

  void _openMinutesReader(BuildContext context, MeetingModel meeting) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => MeetingMinutesReaderScreen(meeting: meeting),
      ),
    );
  }

  Widget _buildReadOnlyMeetingHeader(
    ThemeData theme,
    MeetingModel meeting,
    DateFormat dateTimeFormat,
  ) {
    return Card(
      elevation: 1,
      margin: const EdgeInsets.only(bottom: 16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: (meeting.isExecutivesOnly
                            ? Colors.deepOrange
                            : theme.colorScheme.primary)
                        .withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        meeting.isExecutivesOnly
                            ? Icons.shield_outlined
                            : Icons.groups_outlined,
                        size: 14,
                        color: meeting.isExecutivesOnly
                            ? Colors.deepOrange
                            : theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        meeting.isExecutivesOnly
                            ? 'EXECUTIVES ONLY'
                            : 'ALL MEMBERS',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: meeting.isExecutivesOnly
                              ? Colors.deepOrange
                              : theme.colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                if (meeting.hasMinutes)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.green.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.verified,
                          size: 14,
                          color: Colors.green,
                        ),
                        SizedBox(width: 4),
                        Text(
                          'MINUTES READY',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: Colors.green,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              meeting.title,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
                height: 1.25,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(
                  Icons.calendar_today,
                  size: 16,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    dateTimeFormat.format(meeting.meetingDate),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(
                  Icons.location_on_outlined,
                  size: 16,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    meeting.venue.isNotEmpty
                        ? meeting.venue
                        : 'General Assembly',
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
            if (meeting.hasSittingDues) ...[
              const SizedBox(height: 12),
              const Divider(height: 1),
              const SizedBox(height: 10),
              Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.teal.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                      border:
                          Border.all(color: Colors.teal.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.payments_outlined,
                            size: 14, color: Colors.teal),
                        const SizedBox(width: 4),
                        Text(
                          'Sitting Dues: ₦${NumberFormat('#,##0').format(meeting.sittingDuesAmount)}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Colors.teal,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      meeting.isSittingDuesWindowOpen()
                          ? '● Open until 12:00 AM Midnight'
                          : (meeting.isSittingDuesUpcoming()
                              ? '🔒 Opens 10 mins before sitting'
                              : '🔒 Window closed for this sitting'),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: meeting.isSittingDuesWindowOpen()
                            ? AppTheme.statusColor(context, Colors.green)
                            : (meeting.isSittingDuesUpcoming()
                                ? AppTheme.statusColor(context, Colors.orange)
                                : Theme.of(context).colorScheme.onSurfaceVariant),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSittingDuesSection(
    ThemeData theme,
    MeetingModel meeting,
    dynamic user,
  ) {
    final effectiveRole = (user?.nationalRole != null)
        ? user!.nationalRole!
        : user?.role;
    final canManageFinancials = user != null &&
        (effectiveRole == UserRole.financialSecretary ||
            effectiveRole == UserRole.treasurer ||
            effectiveRole == UserRole.president ||
            effectiveRole == UserRole.secretary ||
            user.role == UserRole.superAdmin);

    if (!meeting.hasSittingDues) {
      if (!canManageFinancials) return const SizedBox.shrink();
      return Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.teal.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.teal.withValues(alpha: 0.25)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.payments_outlined,
                  size: 18,
                  color: AppTheme.statusColor(context, Colors.teal),
                ),
                const SizedBox(width: 8),
                Text(
                  'Meeting Collections',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.statusColor(context, Colors.teal),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.teal.shade800,
                      side: BorderSide(color: Colors.teal.shade300),
                    ),
                    icon: const Icon(Icons.campaign_outlined, size: 16),
                    label: const Text(
                      'Sitting Readout',
                      style:
                          TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                    onPressed: () {
                      ref.read(sittingScopeModeProvider.notifier).state =
                          SittingScopeMode.customDate;
                      ref.read(selectedSittingDateProvider.notifier).state =
                          meeting.meetingDate;
                      ref
                          .read(selectedSittingMeetingTitleProvider.notifier)
                          .state = meeting.title;
                      SittingReadoutSheet.show(context);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.teal.shade800,
                      side: BorderSide(color: Colors.teal.shade300),
                    ),
                    icon: const Icon(Icons.point_of_sale, size: 16),
                    label: const Text(
                      'Collect Cash',
                      style:
                          TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => CashPaymentScreen(
                            recordedBy:
                                user?.displayName ?? 'Financial Secretary',
                            meetingId: meeting.id,
                            meetingTitle: meeting.title,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    final currency = NumberFormat.currency(symbol: '₦', decimalDigits: 0);
    final uid = user?.uid ?? '';
    final memberPayments = uid.isNotEmpty
        ? ref.watch(memberPaymentsStreamProvider(uid)).valueOrNull ?? []
        : <PaymentModel>[];
    final sittingPayment = memberPayments.where((p) =>
        (p.status == PaymentStatus.approved ||
            p.status == PaymentStatus.pending) &&
        (p.meetingId == meeting.id ||
            (p.notes?.contains(meeting.title) ?? false))).firstOrNull;
    final hasPaid = sittingPayment != null;

    final isOpen = meeting.isSittingDuesWindowOpen();
    final isUpcoming = meeting.isSittingDuesUpcoming();

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: hasPaid
            ? Colors.green.withValues(alpha: 0.08)
            : (isOpen
                ? Colors.teal.withValues(alpha: 0.08)
                : (isUpcoming
                    ? Colors.orange.withValues(alpha: 0.08)
                    : theme.colorScheme.surfaceContainerHighest
                        .withValues(alpha: 0.4))),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: hasPaid
              ? Colors.green.withValues(alpha: 0.35)
              : (isOpen
                  ? Colors.teal.withValues(alpha: 0.35)
                  : (isUpcoming
                      ? Colors.orange.withValues(alpha: 0.35)
                      : theme.colorScheme.outline.withValues(alpha: 0.2))),
        ),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: (hasPaid
                          ? Colors.green
                          : (isOpen ? Colors.teal : Colors.orange))
                      .withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  hasPaid
                      ? Icons.check_circle
                      : (isOpen ? Icons.payments : Icons.lock_clock),
                  color: hasPaid
                      ? AppTheme.statusColor(context, Colors.green)
                      : (isOpen
                          ? AppTheme.statusColor(context, Colors.teal)
                          : AppTheme.statusColor(context, Colors.orange)),
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'SITTING DUES: ${currency.format(meeting.sittingDuesAmount)}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.5,
                        color: hasPaid
                            ? AppTheme.statusColor(context, Colors.green)
                            : (isOpen
                                ? AppTheme.statusColor(context, Colors.teal)
                                : AppTheme.statusColor(context, Colors.orange)),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      hasPaid
                          ? (sittingPayment.status == PaymentStatus.approved
                              ? 'Paid & Settled (${currency.format(sittingPayment.amount)}) ✓'
                              : 'Payment Submitted (Pending Verification)')
                          : (isOpen
                              ? 'Window Open • Closes 12:00 AM Midnight'
                              : (isUpcoming
                                  ? 'Opens 10 mins before sitting'
                                  : 'Sitting Dues Window Closed')),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: hasPaid
                            ? AppTheme.statusColor(context, Colors.green)
                            : (isOpen
                                ? AppTheme.statusColor(context, Colors.teal)
                                : theme.colorScheme.onSurface),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            hasPaid
                ? 'Your sitting dues contribution has been documented in the meeting sitting ledger.'
                : (isOpen
                    ? 'The sitting dues payment window is open. You may pay online or via transfer, and adjust the amount you wish to contribute.'
                    : (isUpcoming
                        ? 'Sitting dues collection opens exactly 10 minutes before the sitting starts.'
                        : 'Sitting dues payment for this meeting closed at 12:00 AM Midnight.')),
            style: TextStyle(
              fontSize: 12,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (isOpen && !hasPaid) ...[
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.teal,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => MakePaymentScreen(
                        memberId: uid,
                        memberEmail: user?.email,
                        meetingId: meeting.id,
                        meetingTitle: meeting.title,
                        initialAmount: meeting.sittingDuesAmount,
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.payment, size: 18),
                label: Text(
                  'Pay Sitting Dues (${currency.format(meeting.sittingDuesAmount)})',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
          if (canManageFinancials) ...[
            const SizedBox(height: 12),
            const Divider(height: 1),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.teal.shade800,
                      side: BorderSide(color: Colors.teal.shade300),
                    ),
                    icon: const Icon(Icons.campaign_outlined, size: 16),
                    label: const Text(
                      'Sitting Readout',
                      style:
                          TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                    onPressed: () {
                      ref.read(sittingScopeModeProvider.notifier).state =
                          SittingScopeMode.customDate;
                      ref.read(selectedSittingDateProvider.notifier).state =
                          meeting.meetingDate;
                      ref
                          .read(selectedSittingMeetingTitleProvider.notifier)
                          .state = meeting.title;
                      SittingReadoutSheet.show(context);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.teal.shade800,
                      side: BorderSide(color: Colors.teal.shade300),
                    ),
                    icon: const Icon(Icons.point_of_sale, size: 16),
                    label: const Text(
                      'Collect Cash',
                      style:
                          TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => CashPaymentScreen(
                            recordedBy:
                                user?.displayName ?? 'Financial Secretary',
                            meetingId: meeting.id,
                            meetingTitle: meeting.title,
                            initialAmount: meeting.sittingDuesAmount,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAdoptionSection(
    ThemeData theme,
    MeetingModel? meeting, {
    required bool isReadOnly,
  }) {
    if (meeting == null || _isNew) return const SizedBox.shrink();
    if (meeting.isAdopted) {
      return Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: 16),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.green.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: Colors.green.withValues(alpha: 0.35),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: const [
                Icon(Icons.verified, color: Colors.green, size: 22),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Minutes Formally Adopted & Ratified',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.green,
                      fontSize: 14,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (meeting.movedBy != null && meeting.movedBy!.isNotEmpty)
              Text(
                '• Motion Moved By: ${meeting.movedBy!}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            if (meeting.secondedBy != null && meeting.secondedBy!.isNotEmpty)
              Text(
                '• Seconded By: ${meeting.secondedBy!}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            if (meeting.adoptedAt != null)
              Text(
                '• Date Ratified: ${DateFormat('MMMM dd, yyyy').format(meeting.adoptedAt!)}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            if (meeting.adoptionNotes != null &&
                meeting.adoptionNotes!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Amendments: ${meeting.adoptionNotes!}',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontStyle: FontStyle.italic,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      );
    } else if (!isReadOnly && meeting.hasMinutes) {
      return Padding(
        padding: const EdgeInsets.only(top: 16),
        child: SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.green.shade800,
              side: BorderSide(color: Colors.green.shade700),
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
            icon: const Icon(Icons.how_to_reg, color: Colors.green),
            label: const Text(
              'Record Minutes Adoption (Proposer & Seconder)',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            onPressed: _showAdoptionDialog,
          ),
        ),
      );
    }
    return const SizedBox.shrink();
  }

  Widget _buildResolutionsSection(
    ThemeData theme,
    MeetingModel? meeting, {
    required bool isReadOnly,
  }) {
    if (meeting == null || _isNew) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                'Resolutions & Action Items (${meeting.resolutions.length})',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            if (!isReadOnly)
              TextButton.icon(
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add Action Item'),
                onPressed: _showAddResolutionDialog,
              ),
          ],
        ),
        const SizedBox(height: 6),
        if (meeting.resolutions.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest
                  .withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Center(
              child: Text(
                'No resolutions or action items logged for this meeting yet.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
          )
        else
          ...meeting.resolutions.map((r) {
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              elevation: 0,
              color: r.isCompleted
                  ? Colors.green.withValues(alpha: 0.05)
                  : theme.colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.35),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(
                  color: r.isCompleted
                      ? Colors.green.withValues(alpha: 0.3)
                      : theme.colorScheme.outlineVariant
                          .withValues(alpha: 0.4),
                ),
              ),
              child: ListTile(
                leading: Checkbox(
                  value: r.isCompleted,
                  onChanged: isReadOnly
                      ? null
                      : (_) => _toggleResolution(r),
                ),
                title: Text(
                  r.title,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    decoration:
                        r.isCompleted ? TextDecoration.lineThrough : null,
                    color: r.isCompleted ? Colors.grey : null,
                  ),
                ),
                subtitle: Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (r.assigneeName != null &&
                        r.assigneeName!.isNotEmpty)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.person_outline,
                            size: 14,
                            color: theme.colorScheme.primary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            r.assigneeName!,
                            style: TextStyle(
                              fontSize: 12,
                              color: theme.colorScheme.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    if (r.dueDate != null)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.alarm,
                            size: 14,
                            color: Colors.orange.shade800,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Due: ${DateFormat('MMM dd').format(r.dueDate!)}',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.orange.shade800,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }
}

class _MinutesFilePreview extends StatelessWidget {
  final String? existingUrl;
  final String? existingName;
  final File? pickedFile;
  final String? pickedFileName;
  final void Function(String url) onOpen;
  final VoidCallback onRemove;
  final VoidCallback onUndoRemove;
  final bool readOnly;

  const _MinutesFilePreview({
    required this.existingUrl,
    required this.existingName,
    required this.pickedFile,
    required this.pickedFileName,
    required this.onOpen,
    required this.onRemove,
    required this.onUndoRemove,
    this.readOnly = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (pickedFile != null) {
      return Card(
        child: ListTile(
          leading: const Icon(Icons.image),
          title: Text(pickedFileName ?? 'Selected file'),
          subtitle: const Text('Ready to upload'),
          trailing: readOnly
              ? null
              : IconButton(icon: const Icon(Icons.close), onPressed: onRemove),
        ),
      );
    }

    if (existingUrl != null) {
      return Card(
        child: ListTile(
          leading: const Icon(Icons.attach_file),
          title: Text(existingName ?? 'Uploaded minutes'),
          subtitle: const Text('Tap to open'),
          trailing: readOnly
              ? IconButton(
                  icon: const Icon(Icons.open_in_new),
                  onPressed: () => onOpen(existingUrl!),
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.open_in_new),
                      onPressed: () => onOpen(existingUrl!),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete),
                      onPressed: onRemove,
                    ),
                  ],
                ),
          onTap: () => onOpen(existingUrl!),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(
        'No file uploaded yet.',
        style: TextStyle(
          fontSize: 13,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
