import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:cls/core/theme/app_theme.dart';
import 'package:cls/features/admin/controllers/admin_provider.dart';
import 'package:cls/features/dashboard/controllers/treasurer_dashboard_provider.dart'
    show membersStreamProvider;
import 'package:cls/features/members/models/member_model.dart';
import 'package:cls/features/payments/controllers/offline_payment_provider.dart';
import 'package:cls/features/settings/widgets/license_status_banner.dart';
import 'package:cls/features/settings/widgets/read_only_license_dialog.dart';

/// Allows the Financial Secretary to check off multiple members and record
/// their cash payments in a single batch after a meeting.
class BatchCashCollectionScreen extends ConsumerStatefulWidget {
  final String recordedBy;
  final String? meetingId;
  final String? meetingTitle;
  final double? initialAmount;

  const BatchCashCollectionScreen({
    super.key,
    required this.recordedBy,
    this.meetingId,
    this.meetingTitle,
    this.initialAmount,
  });

  @override
  ConsumerState<BatchCashCollectionScreen> createState() =>
      _BatchCashCollectionScreenState();
}

class _BatchCashCollectionScreenState
    extends ConsumerState<BatchCashCollectionScreen> {
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _defaultAmountController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();

  final Set<String> _selectedMemberIds = {};
  final Map<String, TextEditingController> _customAmountControllers = {};
  String _searchQuery = '';
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialAmount != null && widget.initialAmount! > 0) {
      _defaultAmountController.text = widget.initialAmount!.toStringAsFixed(0);
    }
    if (widget.meetingTitle != null && widget.meetingTitle!.isNotEmpty) {
      _notesController.text = 'Sitting Dues: ${widget.meetingTitle}';
    }
    _defaultAmountController.addListener(_onDefaultAmountChanged);
  }

  void _onDefaultAmountChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _defaultAmountController.removeListener(_onDefaultAmountChanged);
    _searchController.dispose();
    _defaultAmountController.dispose();
    _notesController.dispose();
    for (final c in _customAmountControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  double get _defaultAmount =>
      double.tryParse(_defaultAmountController.text.trim()) ?? 0.0;

  double _amountForMember(String memberId) {
    final controller = _customAmountControllers[memberId];
    if (controller != null && controller.text.trim().isNotEmpty) {
      return double.tryParse(controller.text.trim()) ?? 0.0;
    }
    return _defaultAmount;
  }

  double get _selectedTotal {
    var total = 0.0;
    for (final id in _selectedMemberIds) {
      total += _amountForMember(id);
    }
    return total;
  }

  TextEditingController _controllerFor(String memberId) {
    return _customAmountControllers.putIfAbsent(memberId, () {
      final c = TextEditingController();
      c.addListener(() {
        if (mounted) setState(() {});
      });
      return c;
    });
  }

  Future<void> _submitBatch(List<MemberModel> allMembers) async {
    final org = ref.read(currentOrganizationProvider).valueOrNull;
    if (org != null && org.isReadOnly) {
      if (mounted) {
        ReadOnlyLicenseDialog.show(
          context,
          actionName: 'recording batch cash payments',
        );
      }
      return;
    }

    if (_selectedMemberIds.isEmpty) return;

    final selectedMembers =
        allMembers.where((m) => _selectedMemberIds.contains(m.id)).toList();

    final invalidMembers =
        selectedMembers.where((m) => _amountForMember(m.id) <= 0).toList();
    if (invalidMembers.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.red,
          content: Text(
            'Enter a valid amount for ${invalidMembers.first.fullName} (or set a default amount above).',
          ),
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    final notifier = ref.read(offlinePaymentProvider.notifier);
    final note = _notesController.text.trim().isNotEmpty
        ? _notesController.text.trim()
        : (widget.meetingTitle != null && widget.meetingTitle!.isNotEmpty
            ? 'Sitting Dues: ${widget.meetingTitle}'
            : 'Batch Cash Collection');

    int succeeded = 0;
    double recordedTotal = 0.0;
    final failedNames = <String>[];

    for (final member in selectedMembers) {
      final amount = _amountForMember(member.id);
      final memberUserId =
          member.userId.isNotEmpty ? member.userId : member.id;
      await notifier.recordCashPayment(
        memberId: memberUserId,
        obligationIds: const [],
        amount: amount,
        notes: note,
        recordedBy: widget.recordedBy,
        meetingId: widget.meetingId,
      );
      final resultState = ref.read(offlinePaymentProvider);
      if (resultState.isSuccess) {
        succeeded++;
        recordedTotal += amount;
      } else {
        failedNames.add(member.fullName);
      }
    }

    notifier.reset();
    if (!mounted) return;
    setState(() => _isSubmitting = false);

    final currency = NumberFormat.currency(symbol: '₦', decimalDigits: 0);
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text(
          failedNames.isEmpty
              ? 'Batch Recorded'
              : 'Batch Partially Recorded',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Recorded $succeeded of ${selectedMembers.length} payment${selectedMembers.length == 1 ? '' : 's'} totaling ${currency.format(recordedTotal)}.',
            ),
            if (failedNames.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                'Failed (${failedNames.length}): ${failedNames.join(', ')}',
                style: const TextStyle(color: Colors.red, fontSize: 13),
              ),
            ],
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              if (failedNames.isEmpty) {
                Navigator.pop(context);
              }
            },
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currency = NumberFormat.currency(symbol: '₦', decimalDigits: 0);
    final membersAsync = ref.watch(membersStreamProvider);
    final org = ref.watch(currentOrganizationProvider).valueOrNull;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.meetingTitle != null && widget.meetingTitle!.isNotEmpty
              ? 'Batch Cash • ${widget.meetingTitle}'
              : 'Batch Cash Collection',
        ),
      ),
      body: membersAsync.when(
        data: (members) {
          final q = _searchQuery.trim().toLowerCase();
          final filtered = q.isEmpty
              ? members
              : members.where((m) {
                  return m.fullName.toLowerCase().contains(q) ||
                      m.email.toLowerCase().contains(q) ||
                      m.phoneNumber.toLowerCase().contains(q);
                }).toList();

          return Column(
            children: [
              if (org != null)
                LicenseStatusBanner(org: org, isExecutive: true),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _defaultAmountController,
                            keyboardType: TextInputType.number,
                            enabled: !_isSubmitting,
                            decoration: InputDecoration(
                              labelText: 'Default Amount (₦)',
                              prefixText: '₦ ',
                              isDense: true,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        TextButton(
                          onPressed: _isSubmitting || filtered.isEmpty
                              ? null
                              : () {
                                  setState(() {
                                    final allSelected = filtered.every(
                                      (m) => _selectedMemberIds.contains(m.id),
                                    );
                                    if (allSelected) {
                                      for (final m in filtered) {
                                        _selectedMemberIds.remove(m.id);
                                      }
                                    } else {
                                      for (final m in filtered) {
                                        _selectedMemberIds.add(m.id);
                                      }
                                    }
                                  });
                                },
                          child: Text(
                            filtered.isNotEmpty &&
                                    filtered.every(
                                      (m) => _selectedMemberIds.contains(m.id),
                                    )
                                ? 'Clear'
                                : 'Select All',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _notesController,
                      enabled: !_isSubmitting,
                      decoration: InputDecoration(
                        labelText: 'Notes / Dues Label',
                        hintText: 'e.g. Sitting Dues or Monthly Dues',
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _searchController,
                      onChanged: (v) => setState(() => _searchQuery = v),
                      decoration: InputDecoration(
                        hintText: 'Search members...',
                        prefixIcon: const Icon(Icons.search, size: 20),
                        isDense: true,
                        suffixIcon: _searchQuery.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear, size: 18),
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() => _searchQuery = '');
                                },
                              )
                            : null,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: filtered.isEmpty
                    ? Center(
                        child: Text(
                          'No members found.',
                          style: TextStyle(color: Colors.grey.shade600),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final member = filtered[index];
                          final isSelected =
                              _selectedMemberIds.contains(member.id);
                          return Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: isSelected
                                  ? BorderSide(
                                      color: Colors.teal.withValues(alpha: 0.6),
                                    )
                                  : BorderSide.none,
                            ),
                            child: Column(
                              children: [
                                CheckboxListTile(
                                  dense: true,
                                  value: isSelected,
                                  activeColor: Colors.teal,
                                  title: Text(
                                    member.fullName,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  subtitle: Text(
                                    member.phoneNumber.isNotEmpty
                                        ? member.phoneNumber
                                        : member.email,
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  onChanged: _isSubmitting
                                      ? null
                                      : (val) {
                                          setState(() {
                                            if (val == true) {
                                              _selectedMemberIds.add(member.id);
                                            } else {
                                              _selectedMemberIds
                                                  .remove(member.id);
                                            }
                                          });
                                        },
                                ),
                                if (isSelected)
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      16,
                                      0,
                                      16,
                                      10,
                                    ),
                                    child: TextField(
                                      controller: _controllerFor(member.id),
                                      keyboardType: TextInputType.number,
                                      enabled: !_isSubmitting,
                                      decoration: InputDecoration(
                                        isDense: true,
                                        labelText: 'Custom Amount (optional)',
                                        hintText: _defaultAmount > 0
                                            ? 'Default: ${currency.format(_defaultAmount)}'
                                            : 'Enter amount',
                                        prefixText: '₦ ',
                                        border: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  border: Border(
                    top: BorderSide(color: AppTheme.cardBorder(context)),
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.teal,
                      ),
                      onPressed: _isSubmitting || _selectedMemberIds.isEmpty
                          ? null
                          : () => _submitBatch(members),
                      icon: _isSubmitting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.playlist_add_check),
                      label: Text(
                        _isSubmitting
                            ? 'Recording payments...'
                            : _selectedMemberIds.isEmpty
                                ? 'Select Members to Record'
                                : 'Record ${_selectedMemberIds.length} Payment${_selectedMemberIds.length == 1 ? '' : 's'} (${currency.format(_selectedTotal)})',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Text('Error: $e', style: const TextStyle(color: Colors.red)),
        ),
      ),
    );
  }
}
