import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:cls/core/constants/enums.dart';
import 'package:cls/core/theme/app_theme.dart';
import 'package:cls/features/auth/models/user_model.dart';
import 'package:cls/features/members/models/member_model.dart';
import 'package:cls/features/dashboard/controllers/treasurer_dashboard_provider.dart';
import 'package:cls/features/auth/controllers/auth_provider.dart';
import 'package:cls/features/national/widgets/assign_national_office_dialog.dart';
import '../widgets/delete_member_dialog.dart';

class EditMemberScreen extends ConsumerStatefulWidget {
  final MemberModel member;
  final String? memberIdOverride;

  const EditMemberScreen({
    super.key,
    required this.member,
    this.memberIdOverride,
  });

  @override
  ConsumerState<EditMemberScreen> createState() => _EditMemberScreenState();
}

class _EditMemberScreenState extends ConsumerState<EditMemberScreen> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameController;
  late TextEditingController _phoneController;
  late TextEditingController _dobController;
  late TextEditingController _joinedDateController;
  bool _isLoading = false;
  String? _error;
  DateTime? _selectedDob;
  DateTime? _selectedJoinedDate;
  late bool _isEnrolledInNational;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.member.fullName);
    _phoneController = TextEditingController(text: widget.member.phoneNumber);
    _selectedDob = widget.member.dateOfBirth;
    _selectedJoinedDate = widget.member.joinedDate;
    _isEnrolledInNational = widget.member.isEnrolledInNational;
    _dobController = TextEditingController(
      text: DateFormat('MMM d, yyyy').format(widget.member.dateOfBirth),
    );
    _joinedDateController = TextEditingController(
      text: DateFormat('MMM d, yyyy').format(widget.member.joinedDate),
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _dobController.dispose();
    _joinedDateController.dispose();
    super.dispose();
  }

  Future<void> _selectDate({required bool isDob}) async {
    final initialDate = isDob
        ? (_selectedDob ?? DateTime.now())
        : (_selectedJoinedDate ?? DateTime.now());
    final firstDate = isDob ? DateTime(1900) : DateTime(2000);
    final lastDate = isDob ? DateTime.now() : DateTime(2100);

    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
    );

    if (picked != null) {
      setState(() {
        if (isDob) {
          _selectedDob = picked;
          _dobController.text = DateFormat('MMM d, yyyy').format(picked);
        } else {
          _selectedJoinedDate = picked;
          _joinedDateController.text = DateFormat('MMM d, yyyy').format(picked);
        }
      });
    }
  }

  bool _canEditJoinedDate() {
    final userRole = ref.read(authProvider).valueOrNull?.role;
    return userRole == UserRole.treasurer ||
        userRole == UserRole.president ||
        userRole == UserRole.superAdmin;
  }

  Future<void> _saveChanges() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final updatedMember = widget.member.copyWith(
        fullName: _nameController.text.trim(),
        phoneNumber: _phoneController.text.trim(),
        dateOfBirth: _selectedDob ?? widget.member.dateOfBirth,
        joinedDate: _canEditJoinedDate()
            ? (_selectedJoinedDate ?? widget.member.joinedDate)
            : widget.member.joinedDate,
        isEnrolledInNational: _isEnrolledInNational,
        updatedAt: DateTime.now(),
      );

      await ref.read(memberRepositoryProvider).updateMember(updatedMember);

      if (_isEnrolledInNational != widget.member.isEnrolledInNational) {
        final currentUid = ref.read(authProvider).valueOrNull?.uid ?? '';
        await ref.read(memberRepositoryProvider).setNationalEnrollment(
              memberId: widget.member.id,
              isEnrolled: _isEnrolledInNational,
              byUserId: currentUid,
            );
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Member profile updated successfully')),
        );
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final canEditJoined = _canEditJoinedDate();

    return Scaffold(
      appBar: AppBar(title: const Text('Edit Member'), centerTitle: true),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Member Information',
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: 'Full Name',
                  prefixIcon: Icon(Icons.person),
                ),
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Name is required';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                initialValue: widget.member.email,
                decoration: const InputDecoration(
                  labelText: 'Email',
                  prefixIcon: Icon(Icons.email),
                ),
                enabled: false,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Phone Number',
                  prefixIcon: Icon(Icons.phone),
                ),
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Phone number is required';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _dobController,
                decoration: InputDecoration(
                  labelText: 'Date of Birth',
                  prefixIcon: const Icon(Icons.cake),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.calendar_today),
                    onPressed: () => _selectDate(isDob: true),
                  ),
                ),
                readOnly: true,
                onTap: () => _selectDate(isDob: true),
                validator: (value) {
                  if (_selectedDob == null) {
                    return 'Please select a date of birth';
                  }
                  final age = DateTime.now().year - _selectedDob!.year;
                  if (age < 13) {
                    return 'Member must be at least 13 years old';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _joinedDateController,
                decoration: InputDecoration(
                  labelText: 'Joined Date',
                  prefixIcon: const Icon(Icons.calendar_today),
                  suffixIcon: canEditJoined
                      ? IconButton(
                          icon: const Icon(Icons.calendar_today),
                          onPressed: () => _selectDate(isDob: false),
                        )
                      : null,
                ),
                readOnly: true,
                enabled: canEditJoined,
                onTap: canEditJoined ? () => _selectDate(isDob: false) : null,
                validator: canEditJoined
                    ? (value) {
                        if (_selectedJoinedDate == null) {
                          return 'Please select joined date';
                        }
                        if (_selectedJoinedDate!.isAfter(DateTime.now())) {
                          return 'Joined date cannot be in the future';
                        }
                        return null;
                      }
                    : null,
              ),
              if (!canEditJoined)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'Contact admin to update joined date',
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              if (_error != null)
                Container(
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(top: 16),
                  decoration: BoxDecoration(
                    color: AppTheme.statusBg(context, Colors.red),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: AppTheme.statusColor(context, Colors.red).withValues(alpha: 0.3),
                    ),
                  ),
                  child: Text(
                    _error!,
                    style: TextStyle(color: AppTheme.statusColor(context, Colors.red)),
                  ),
                ),
              const SizedBox(height: 24),
              Builder(
                builder: (context) {
                  final currentUser = ref.watch(authProvider).valueOrNull;
                  final canAssignNational = currentUser?.role == UserRole.president ||
                      currentUser?.role == UserRole.superAdmin;
                  if (!canAssignNational) return const SizedBox.shrink();

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: OutlinedButton.icon(
                        icon: Icon(Icons.stars_rounded, color: AppTheme.primary(context)),
                        label: Text(
                          widget.member.nationalRole != null
                              ? 'Edit National Office (${widget.member.nationalRole!.displayName})'
                              : 'Assign to National Office',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: AppTheme.primary(context),
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          side: BorderSide(color: AppTheme.primary(context)),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: () async {
                          final targetUser = UserModel(
                            uid: widget.member.userId.isNotEmpty
                                ? widget.member.userId
                                : widget.member.id,
                            organizationId: currentUser?.organizationId ?? '',
                            email: widget.member.email,
                            displayName: widget.member.fullName,
                            phoneNumber: widget.member.phoneNumber,
                            role: widget.member.role ?? UserRole.member,
                            createdAt: widget.member.createdAt,
                            branchId: widget.member.branchId,
                            branchName: widget.member.branchName,
                            nationalRole: widget.member.nationalRole,
                          );
                          final changed = await AssignNationalOfficeDialog.show(
                            context,
                            targetUser,
                          );
                          if (changed == true && context.mounted) {
                            Navigator.of(context).pop(true);
                          }
                        },
                      ),
                    ),
                  );
                },
              ),
              Builder(
                builder: (context) {
                  final currentUser = ref.watch(authProvider).valueOrNull;
                  final canManageNational =
                      currentUser?.role == UserRole.president ||
                          currentUser?.role == UserRole.superAdmin;
                  if (!canManageNational) return const SizedBox.shrink();

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Card(
                      elevation: 0,
                      color: _isEnrolledInNational
                          ? AppTheme.statusBg(context, Colors.green)
                          : Theme.of(context)
                              .colorScheme
                              .surfaceContainerHighest
                              .withValues(alpha: 0.5),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(
                          color: _isEnrolledInNational
                              ? AppTheme.statusColor(context, Colors.green).withValues(alpha: 0.3)
                              : Theme.of(context).colorScheme.outlineVariant,
                        ),
                      ),
                      child: SwitchListTile(
                        title: Text(
                          'Enrolled in national branch',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                        subtitle: Text(
                          _isEnrolledInNational
                              ? 'Visible to national leadership in national rosters.'
                              : 'Private to this local branch only.',
                          style: TextStyle(
                            fontSize: 12,
                            color: _isEnrolledInNational
                                ? AppTheme.statusColor(context, Colors.green)
                                : Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                        value: _isEnrolledInNational,
                        activeThumbColor: AppTheme.statusColor(context, Colors.green),
                        onChanged: (val) {
                          setState(() {
                            _isEnrolledInNational = val;
                          });
                        },
                      ),
                    ),
                  );
                },
              ),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _saveChanges,
                  child: _isLoading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                          'Save Changes',
                          style: TextStyle(fontSize: 16),
                        ),
                ),
              ),
              Builder(
                builder: (context) {
                  final currentUser = ref.watch(authProvider).valueOrNull;
                  if (currentUser?.role != UserRole.superAdmin) {
                    return const SizedBox.shrink();
                  }
                  return Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.statusColor(context, Colors.red),
                          side: BorderSide(
                            color: AppTheme.statusColor(context, Colors.red).withValues(alpha: 0.5),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: () async {
                          final deleted = await DeleteMemberDialog.show(
                            context,
                            member: widget.member,
                          );
                          if (deleted == true && context.mounted) {
                            Navigator.of(context).pop(true);
                          }
                        },
                        icon: const Icon(Icons.delete_forever_rounded, size: 20),
                        label: const Text(
                          'Delete Member (SuperAdmin)',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
              SizedBox(height: MediaQuery.paddingOf(context).bottom + 24),
            ],
          ),
        ),
      ),
    );
  }
}
