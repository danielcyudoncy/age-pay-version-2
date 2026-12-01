import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter/services.dart';
import '../../auth/controllers/auth_provider.dart';
import '../../auth/models/user_model.dart';
import '../../admin/controllers/admin_provider.dart';
import '../../admin/widgets/edit_branch_bank_dialog.dart';
import '../../admin/widgets/edit_organization_bank_dialog.dart';
import '../../admin/widgets/system_reset_dialog.dart';
import '../../../core/constants/enums.dart';
import '../controllers/settings_provider.dart';
import 'annual_license_screen.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.watch(settingsProvider.notifier);
    final user = ref.watch(authProvider).valueOrNull;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          MediaQuery.paddingOf(context).bottom + 32,
        ),
        children: [
          _SectionHeader(
            title: 'Organisation & Branch Accounts',
            icon: Icons.account_balance_outlined,
          ),
          if (user?.branchId != null && user!.branchId!.isNotEmpty) ...[
            const _BranchBankCard(),
            const SizedBox(height: 12),
          ],
          const _OrganizationBankCard(),
          if (_canManageReceivingAccounts(user)) ...[
            const SizedBox(height: 20),
            _SectionHeader(
              title: 'Annual Software License',
              icon: Icons.verified_user_outlined,
            ),
            const _AnnualLicenseCard(),
          ],
          const SizedBox(height: 20),
          _SectionHeader(title: 'Appearance', icon: Icons.palette_outlined),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                children: [
                  ListTile(
                    leading: Icon(
                      Icons.dark_mode_outlined,
                      color: theme.colorScheme.primary,
                    ),
                    title: const Text('Theme'),
                    subtitle: Text(_themeLabel(settings.themeMode)),
                    trailing: DropdownButton<ThemeMode>(
                      value: settings.themeMode,
                      underline: const SizedBox.shrink(),
                      items: const [
                        DropdownMenuItem(
                          value: ThemeMode.system,
                          child: Text('System'),
                        ),
                        DropdownMenuItem(
                          value: ThemeMode.light,
                          child: Text('Light'),
                        ),
                        DropdownMenuItem(
                          value: ThemeMode.dark,
                          child: Text('Dark'),
                        ),
                      ],
                      onChanged: (mode) {
                        if (mode != null) notifier.setThemeMode(mode);
                      },
                    ),
                  ),
                  SwitchListTile(
                    secondary: Icon(
                      Icons.view_compact_outlined,
                      color: theme.colorScheme.primary,
                    ),
                    title: const Text('Compact view'),
                    subtitle: const Text('Show denser lists and cards'),
                    value: settings.compactView,
                    onChanged: notifier.setCompactView,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          _SectionHeader(title: 'Notifications', icon: Icons.notifications_outlined),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                children: [
                  SwitchListTile(
                    secondary: Icon(
                      Icons.notifications_active_outlined,
                      color: theme.colorScheme.primary,
                    ),
                    title: const Text('Push notifications'),
                    subtitle: const Text('Receive app notifications'),
                    value: settings.notificationsEnabled,
                    onChanged: notifier.setNotificationsEnabled,
                  ),
                  SwitchListTile(
                    secondary: Icon(
                      Icons.payments_outlined,
                      color: theme.colorScheme.primary,
                    ),
                    title: const Text('Contribution reminders'),
                    subtitle: const Text('Remind members about dues'),
                    value: settings.contributionReminders,
                    onChanged: settings.notificationsEnabled
                        ? notifier.setContributionReminders
                        : null,
                  ),
                  SwitchListTile(
                    secondary: Icon(
                      Icons.event_outlined,
                      color: theme.colorScheme.primary,
                    ),
                    title: const Text('Meeting reminders'),
                    subtitle: const Text('Alert before scheduled meetings'),
                    value: settings.meetingReminders,
                    onChanged: settings.notificationsEnabled
                        ? notifier.setMeetingReminders
                        : null,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          _SectionHeader(title: 'Security', icon: Icons.security_outlined),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                children: [
                  SwitchListTile(
                    secondary: Icon(
                      Icons.fingerprint,
                      color: theme.colorScheme.primary,
                    ),
                    title: const Text('Biometric lock'),
                    subtitle: const Text('Require fingerprint or face to open'),
                    value: settings.biometricLock,
                    onChanged: notifier.setBiometricLock,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          Card(
            color: theme.colorScheme.primaryContainer.withValues(alpha: 0.4),
            child: const Padding(
              padding: EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(Icons.info_outline),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Settings are stored on this device and apply across '
                      'your AgePay workspace.',
                      style: TextStyle(fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (user != null &&
              (user.email.toLowerCase().trim() == 'danielcyudoncy@gmail.com' ||
               user.role == UserRole.superAdmin)) ...[
            const SizedBox(height: 24),
            _SectionHeader(title: 'Danger Zone', icon: Icons.warning_amber_rounded),
            Card(
              color: Colors.red.withValues(alpha: 0.06),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: Colors.red.withValues(alpha: 0.3)),
              ),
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
                            color: Colors.red.withValues(alpha: 0.12),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.delete_forever, color: Colors.red, size: 22),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'System & Test Data Reset',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                  color: Colors.red,
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'Wipe all test records & users except Super Admin',
                                style: TextStyle(fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'This will purge all organisations, branches, collections (payments, expenses, obligations, levies, receipts, announcements) and delete all users except danielcyudoncy@gmail.com, restoring the app to an empty, brand new state.',
                      style: TextStyle(fontSize: 12, color: theme.colorScheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: () async {
                          final didReset = await SystemResetDialog.show(context);
                          if (didReset == true && context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                backgroundColor: Colors.green,
                                content: Text('System reset successfully! All test data wiped.'),
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.restore, size: 18),
                        label: const Text('Reset All Test Data & Users'),
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.red,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          SizedBox(height: MediaQuery.paddingOf(context).bottom + 16),
        ],
      ),
    );
  }

  String _themeLabel(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.light:
        return 'Light';
      case ThemeMode.dark:
        return 'Dark';
      case ThemeMode.system:
        return 'System';
    }
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final IconData icon;

  const _SectionHeader({required this.title, required this.icon});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 10, top: 4),
      child: Row(
        children: [
          Icon(icon, size: 18, color: theme.colorScheme.primary),
          const SizedBox(width: 8),
          Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}

bool _canManageReceivingAccounts(UserModel? user) {
  return user != null &&
      (user.role == UserRole.treasurer ||
          user.role == UserRole.viceTreasurer ||
          user.role == UserRole.president ||
          user.role == UserRole.vicePresident ||
          user.role == UserRole.superAdmin ||
          user.role == UserRole.financialSecretary ||
          user.role == UserRole.secretary);
}

class _BranchBankCard extends ConsumerWidget {
  const _BranchBankCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final branchAsync = ref.watch(currentBranchProvider);
    final org = ref.watch(currentOrganizationProvider).valueOrNull;
    final user = ref.watch(authProvider).valueOrNull;
    final canEdit = _canManageReceivingAccounts(user);

    return branchAsync.when(
      loading: () => const Card(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Center(
            child: SizedBox(
              height: 24,
              width: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        ),
      ),
      error: (_, _) => const SizedBox.shrink(),
      data: (branch) {
        if (branch == null) return const SizedBox.shrink();

        final hasBranchAccount = branch.accountNumber != null &&
            branch.accountNumber!.trim().isNotEmpty;
        final bankName = (branch.bankName?.isNotEmpty == true)
            ? branch.bankName!
            : 'Not configured';
        final accountNumber =
            hasBranchAccount ? branch.accountNumber! : 'Not configured';
        final accountName = (branch.accountName?.isNotEmpty == true)
            ? branch.accountName!
            : branch.name;
        final hasOrgFallback = org?.accountNumber?.isNotEmpty == true;

        return Card(
          elevation: 2,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: theme.colorScheme.secondary.withValues(alpha: 0.25),
            ),
          ),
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
                        color: theme.colorScheme.secondaryContainer,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        Icons.location_city_outlined,
                        color: theme.colorScheme.secondary,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Branch Receiving Bank',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            '${branch.name} • Branch dues account',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (canEdit)
                      IconButton.filledTonal(
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        tooltip: 'Edit Branch Bank Details',
                        onPressed: () {
                          EditBranchBankDialog.show(
                            context,
                            branch,
                            organizationName: org?.name,
                          );
                        },
                      ),
                  ],
                ),
                const Divider(height: 24),
                if (hasBranchAccount) ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'BANK NAME',
                              style: TextStyle(
                                fontSize: 10,
                                letterSpacing: 0.8,
                                fontWeight: FontWeight.w600,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              bankName,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: accountNumber));
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Row(
                                children: [
                                  const Icon(Icons.check_circle,
                                      color: Colors.white, size: 18),
                                  const SizedBox(width: 8),
                                  Text('Account number copied: $accountNumber'),
                                ],
                              ),
                              behavior: SnackBarBehavior.floating,
                              duration: const Duration(seconds: 2),
                            ),
                          );
                        },
                        icon: const Icon(Icons.copy, size: 14),
                        label: const Text('Copy', style: TextStyle(fontSize: 12)),
                        style: FilledButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 0,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'ACCOUNT NUMBER',
                    style: TextStyle(
                      fontSize: 10,
                      letterSpacing: 0.8,
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    accountNumber,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.5,
                      fontFamily: 'monospace',
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'ACCOUNT NAME',
                    style: TextStyle(
                      fontSize: 10,
                      letterSpacing: 0.8,
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    accountName,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ] else ...[
                  Text(
                    'No dedicated branch bank configured',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    hasOrgFallback
                        ? 'Currently using the central organisation account (${org!.bankName ?? ''} • ${org.accountNumber}) as fallback.'
                        : 'Configure a branch bank account so members of ${branch.name} can pay local dues directly.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
                if (canEdit) ...[
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        EditBranchBankDialog.show(
                          context,
                          branch,
                          organizationName: org?.name,
                        );
                      },
                      icon: const Icon(Icons.edit_note, size: 18),
                      label: Text(
                        hasBranchAccount
                            ? 'Edit Branch Bank Details'
                            : 'Configure Branch Bank Account',
                      ),
                      style: OutlinedButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _OrganizationBankCard extends ConsumerWidget {
  const _OrganizationBankCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final orgAsync = ref.watch(currentOrganizationProvider);
    final user = ref.watch(authProvider).valueOrNull;

    final canEdit = _canManageReceivingAccounts(user);

    return orgAsync.when(
      loading: () => const Card(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Center(
            child: SizedBox(
              height: 24,
              width: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        ),
      ),
      error: (e, _) => const SizedBox.shrink(),
      data: (org) {
        if (org == null) return const SizedBox.shrink();

        final bankName = (org.bankName?.isNotEmpty == true)
            ? org.bankName!
            : 'First Bank of Nigeria';
        final accountNumber = (org.accountNumber?.isNotEmpty == true)
            ? org.accountNumber!
            : 'Not configured';
        final accountName = (org.accountName?.isNotEmpty == true)
            ? org.accountName!
            : org.name;

        return Card(
          elevation: 2,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: theme.colorScheme.primary.withValues(alpha: 0.2),
            ),
          ),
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
                        color: theme.colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        Icons.account_balance,
                        color: theme.colorScheme.primary,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Official Receiving Bank',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            'Members pay levies to this account',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (canEdit)
                      IconButton.filledTonal(
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        tooltip: 'Edit Bank Details',
                        onPressed: () {
                          EditOrganizationBankDialog.show(
                            context,
                            organization: org,
                          );
                        },
                      ),
                  ],
                ),
                const Divider(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'BANK NAME',
                            style: TextStyle(
                              fontSize: 10,
                              letterSpacing: 0.8,
                              fontWeight: FontWeight.w600,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            bankName,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (accountNumber != 'Not configured')
                      FilledButton.tonalIcon(
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: accountNumber));
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Row(
                                children: [
                                  const Icon(Icons.check_circle,
                                      color: Colors.white, size: 18),
                                  const SizedBox(width: 8),
                                  Text('Account number copied: $accountNumber'),
                                ],
                              ),
                              behavior: SnackBarBehavior.floating,
                              duration: const Duration(seconds: 2),
                            ),
                          );
                        },
                        icon: const Icon(Icons.copy, size: 14),
                        label: const Text('Copy', style: TextStyle(fontSize: 12)),
                        style: FilledButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 0,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ACCOUNT NUMBER',
                      style: TextStyle(
                        fontSize: 10,
                        letterSpacing: 0.8,
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      accountNumber,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.5,
                        fontFamily: 'monospace',
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ACCOUNT NAME',
                      style: TextStyle(
                        fontSize: 10,
                        letterSpacing: 0.8,
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      accountName,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                if (canEdit) ...[
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        EditOrganizationBankDialog.show(
                          context,
                          organization: org,
                        );
                      },
                      icon: const Icon(Icons.edit_note, size: 18),
                      label: const Text('Edit Bank Account Details'),
                      style: OutlinedButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _AnnualLicenseCard extends ConsumerWidget {
  const _AnnualLicenseCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final orgAsync = ref.watch(currentOrganizationProvider);

    return orgAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (error, stackTrace) => const SizedBox.shrink(),
      data: (org) {
        if (org == null) return const SizedBox.shrink();

        final isPending = org.isLicensePendingVerification;
        final isActive = org.isLicenseActive;
        final days = org.licenseDaysRemaining;

        Color statusColor;
        String statusLabel;
        IconData statusIcon;

        if (isPending) {
          statusColor = Colors.amber.shade700;
          statusLabel = 'Proof Under Review';
          statusIcon = Icons.hourglass_top_rounded;
        } else if (isActive) {
          statusColor = Colors.green.shade700;
          statusLabel = org.subscriptionExpiresAt != null
              ? 'Active ($days days)'
              : 'Active (Permanent)';
          statusIcon = Icons.verified_user_rounded;
        } else {
          statusColor = Colors.red.shade700;
          statusLabel = 'Expired';
          statusIcon = Icons.warning_amber_rounded;
        }

        return Card(
          elevation: 2,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: statusColor.withValues(alpha: 0.3),
            ),
          ),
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
                        color: statusColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(statusIcon, color: statusColor, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'AgePay Platform License',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            'Annual software license for this association',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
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
                        color: statusColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: statusColor.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Text(
                        statusLabel,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: statusColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const Divider(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        isPending
                            ? 'Your renewal receipt was submitted and is pending SuperAdmin review. Premium features remain accessible.'
                            : isActive
                                ? 'Your association software license is active. Tap below to view AgePay company bank details or submit next renewal.'
                                : 'Your annual license has expired. Transfer the renewal fee directly into AgePay Zenith Bank account to renew.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonalIcon(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const AnnualLicenseScreen(),
                        ),
                      );
                    },
                    icon: const Icon(Icons.payment, size: 18),
                    label: Text(
                      isPending
                          ? 'View Submitted Payment'
                          : 'Manage & Renew License',
                    ),
                    style: FilledButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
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

