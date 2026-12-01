// features/obligations/views/treasurer_obligations_screen.dart
import 'package:cls/features/obligations/models/obligation_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cls/core/constants/enums.dart';
import 'package:cls/features/obligations/controllers/obligation_provider.dart';
import 'package:cls/features/dashboard/controllers/treasurer_dashboard_provider.dart'
    show membersStreamProvider;
import 'package:cls/features/members/models/member_model.dart';
import 'package:cls/features/payments/views/cash_payment_screen.dart';
import 'package:cls/features/auth/controllers/auth_provider.dart';
import 'package:intl/intl.dart';

class TreasurerObligationsScreen extends ConsumerWidget {
  const TreasurerObligationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final obligationsAsync = ref.watch(filteredObligationsProvider);
    final membersAsync = ref.watch(membersStreamProvider);
    final filter = ref.watch(obligationFilterProvider);
    final currency = NumberFormat.currency(symbol: '₦', decimalDigits: 0);
    final dateFormat = DateFormat('MMM d, yyyy');

    final members = membersAsync.valueOrNull ?? [];
    final memberMap = <String, String>{};
    for (final m in members) {
      memberMap[m.id] = m.fullName;
      if (m.userId.isNotEmpty) {
        memberMap[m.userId] = m.fullName;
      }
    }

    final statusFilters = <ObligationStatus?, String>{
      null: 'All',
      ObligationStatus.unpaid: 'Unpaid',
      ObligationStatus.partial: 'Partial',
      ObligationStatus.paid: 'Paid',
    };

    return Scaffold(
      appBar: AppBar(
        title: const Text('All Obligations'),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.filter_list),
            onPressed: () =>
                _showFilterSheet(context, ref, filter, statusFilters),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: TextField(
              decoration: InputDecoration(
                hintText: 'Search by member, title, or description...',
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
              ),
              onChanged: (value) {
                ref.read(obligationFilterProvider.notifier).state = filter
                    .copyWith(searchQuery: value);
              },
            ),
          ),
          Expanded(
            child: obligationsAsync.when(
              data: (obligations) {
                if (obligations.isEmpty) {
                  return const Center(
                    child: Text(
                      'No obligations match the current filters',
                      style: TextStyle(color: Colors.grey),
                    ),
                  );
                }
                return ListView.builder(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    16,
                    16,
                    MediaQuery.paddingOf(context).bottom + 24,
                  ),
                  itemCount: obligations.length,
                  itemBuilder: (context, index) {
                    final obligation = obligations[index];
                    final memberName = memberMap[obligation.memberId] ??
                        (membersAsync.isLoading
                            ? 'Loading...'
                            : 'Unknown Member');
                    MemberModel? member;
                    for (final m in members) {
                      if (m.id == obligation.memberId ||
                          (m.userId.isNotEmpty &&
                              m.userId == obligation.memberId)) {
                        member = m;
                        break;
                      }
                    }
                    return _ObligationAdminCard(
                      obligation: obligation,
                      member: member,
                      memberName: memberName,
                      currency: currency,
                      dateFormat: dateFormat,
                    );
                  },
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => Center(
                child: Text(
                  'Error: $error',
                  style: const TextStyle(color: Colors.red),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showFilterSheet(
    BuildContext context,
    WidgetRef ref,
    ObligationFilterState currentFilter,
    Map<ObligationStatus?, String> statusFilters,
  ) {
    showModalBottomSheet(
      context: context,
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Filter by Status',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: statusFilters.entries.map((entry) {
                    final isSelected = currentFilter.statusFilter == entry.key;
                    return ChoiceChip(
                      label: Text(entry.value),
                      selected: isSelected,
                      onSelected: (_) {
                        ref.read(obligationFilterProvider.notifier).state =
                            currentFilter.copyWith(statusFilter: entry.key);
                        Navigator.pop(context);
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () {
                      ref.read(obligationFilterProvider.notifier).state =
                          const ObligationFilterState();
                      Navigator.pop(context);
                    },
                    child: const Text('Clear Filters'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ObligationAdminCard extends ConsumerWidget {
  final ObligationModel obligation;
  final MemberModel? member;
  final String memberName;
  final NumberFormat currency;
  final DateFormat dateFormat;

  const _ObligationAdminCard({
    required this.obligation,
    this.member,
    required this.memberName,
    required this.currency,
    required this.dateFormat,
  });

  Color _statusColor(ObligationStatus status) {
    switch (status) {
      case ObligationStatus.paid:
        return Colors.green;
      case ObligationStatus.partial:
        return Colors.orange;
      case ObligationStatus.unpaid:
        return Colors.red;
    }
  }

  String _statusLabel(ObligationStatus status) {
    switch (status) {
      case ObligationStatus.paid:
        return 'Paid';
      case ObligationStatus.partial:
        return 'Partial';
      case ObligationStatus.unpaid:
        return 'Unpaid';
    }
  }

  void _showAdjustObligationDialog(
    BuildContext context,
    WidgetRef ref,
    ObligationModel obligation,
    NumberFormat currency,
  ) {
    final titleController = TextEditingController(text: obligation.title);
    final amountController = TextEditingController(
      text: obligation.amount > 0 ? obligation.amount.toStringAsFixed(0) : '',
    );
    final paidController = TextEditingController(
      text: obligation.paidAmount > 0
          ? obligation.paidAmount.toStringAsFixed(0)
          : '0',
    );
    DateTime dueDate = obligation.dueDate;

    showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Adjust Obligation'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: titleController,
                      decoration: const InputDecoration(
                        labelText: 'Title / Description',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: amountController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Total Amount (₦)',
                        border: OutlineInputBorder(),
                        prefixText: '₦ ',
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: paidController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Amount Paid (₦)',
                        border: OutlineInputBorder(),
                        prefixText: '₦ ',
                      ),
                    ),
                    const SizedBox(height: 14),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: dueDate,
                          firstDate: DateTime(2000),
                          lastDate: DateTime.now().add(
                            const Duration(days: 365 * 3),
                          ),
                        );
                        if (picked != null) {
                          setDialogState(() => dueDate = picked);
                        }
                      },
                      icon: const Icon(Icons.calendar_today, size: 16),
                      label: Text(
                        'Due: ${DateFormat('MMM dd, yyyy').format(dueDate)}',
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () async {
                    final cleanAmount = amountController.text
                        .trim()
                        .replaceAll(',', '');
                    final newAmount =
                        double.tryParse(cleanAmount) ?? obligation.amount;
                    final cleanPaid = paidController.text
                        .trim()
                        .replaceAll(',', '');
                    final newPaid =
                        double.tryParse(cleanPaid) ?? obligation.paidAmount;
                    final outstanding = (newAmount - newPaid).clamp(
                      0.0,
                      double.infinity,
                    );

                    ObligationStatus status;
                    if (newPaid >= newAmount) {
                      status = ObligationStatus.paid;
                    } else if (newPaid > 0) {
                      status = ObligationStatus.partial;
                    } else {
                      status = ObligationStatus.unpaid;
                    }

                    final updated = obligation.copyWith(
                      title: titleController.text.trim().isNotEmpty
                          ? titleController.text.trim()
                          : obligation.title,
                      amount: newAmount,
                      paidAmount: newPaid,
                      outstandingBalance: outstanding,
                      status: status,
                      dueDate: dueDate,
                      settledAt: status == ObligationStatus.paid
                          ? DateTime.now()
                          : null,
                    );

                    await ref
                        .read(obligationRepositoryProvider)
                        .updateObligation(updated);
                    ref.invalidate(allObligationsProvider);
                    ref.invalidate(
                      memberObligationsProvider(obligation.memberId),
                    );
                    ref.invalidate(
                      memberActiveObligationsProvider(obligation.memberId),
                    );

                    if (context.mounted) {
                      Navigator.pop(dialogContext);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Obligation adjusted successfully'),
                          backgroundColor: Colors.green,
                        ),
                      );
                    }
                  },
                  child: const Text('Save Adjustments'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = obligation.amount > 0
        ? (obligation.paidAmount / obligation.amount).clamp(0.0, 1.0)
        : 0.0;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        obligation.title,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Member: $memberName',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _statusColor(
                      obligation.status,
                    ).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    _statusLabel(obligation.status),
                    style: TextStyle(
                      color: _statusColor(obligation.status),
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _buildAmountColumn(
                    context,
                    'Total',
                    obligation.amount,
                    isBold: true,
                  ),
                ),
                Expanded(
                  child: _buildAmountColumn(
                    context,
                    'Paid',
                    obligation.paidAmount,
                    color: Colors.green,
                  ),
                ),
                Expanded(
                  child: _buildAmountColumn(
                    context,
                    'Outstanding',
                    obligation.outstandingBalance,
                    color: Colors.red,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: progress,
              backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
              valueColor: AlwaysStoppedAnimation<Color>(
                _statusColor(obligation.status),
              ),
              minHeight: 6,
              borderRadius: BorderRadius.circular(3),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Due: ${dateFormat.format(obligation.dueDate)}',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                ),
                Text(
                  '${(progress * 100).toStringAsFixed(0)}% paid',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: _statusColor(obligation.status),
                  ),
                ),
              ],
            ),
            if (obligation.status != ObligationStatus.paid) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        final adminName = ref
                                .read(authProvider)
                                .valueOrNull
                                ?.displayName ??
                            'Executive';
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => CashPaymentScreen(
                              recordedBy: adminName,
                              initialMember: member,
                              initialAmount: obligation.outstandingBalance,
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.payment, size: 16),
                      label: const Text('Record Payment'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _showAdjustObligationDialog(
                        context,
                        ref,
                        obligation,
                        currency,
                      ),
                      icon: const Icon(Icons.edit, size: 16),
                      label: const Text('Adjust'),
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

  Widget _buildAmountColumn(
    BuildContext context,
    String label,
    double value, {
    bool isBold = false,
    Color? color,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
        ),
        const SizedBox(height: 2),
        Text(
          NumberFormat.currency(symbol: '₦', decimalDigits: 0).format(value),
          style: TextStyle(
            fontSize: 13,
            fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
            color: color ?? Theme.of(context).colorScheme.onSurface,
          ),
        ),
      ],
    );
  }
}
