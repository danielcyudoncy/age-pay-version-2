import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:cls/core/constants/enums.dart';
import 'package:cls/core/theme/app_theme.dart';
import 'package:cls/features/auth/controllers/auth_provider.dart';
import 'package:cls/features/auth/models/user_model.dart';
import 'package:cls/features/admin/controllers/admin_provider.dart';
import 'package:cls/features/admin/models/admin_dashboard_data.dart';
import 'package:cls/features/admin/models/organization_model.dart';
import 'package:cls/features/admin/views/admin_payments_screen.dart';
import 'package:cls/features/admin/views/admin_users_screen.dart';
import 'package:cls/features/admin/views/organization_management_screen.dart';
import 'package:cls/features/admin/views/system_configuration_screen.dart';
import 'package:cls/features/admin/views/admin_profile_screen.dart';
import 'package:cls/features/admin/widgets/admin_metric_card.dart';
import 'package:cls/features/admin/widgets/quick_action_card.dart';
import 'package:cls/features/dashboard/views/member_dashboard.dart';
import 'package:cls/features/national/views/national_hub_screen.dart';
import 'package:cls/features/dashboard/widgets/dashboard_app_bar_actions.dart';
import 'package:cls/features/dashboard/widgets/dashboard_tab_pop_scope.dart';
import 'package:cls/features/calling/views/branch_directory_screen.dart';

class AdminDashboard extends ConsumerStatefulWidget {
  const AdminDashboard({super.key});

  @override
  ConsumerState<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends ConsumerState<AdminDashboard> {
  int _selectedIndex = 0;

  void _onSelectTab(int index) {
    if (_selectedIndex != index) {
      setState(() => _selectedIndex = index);
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);
    final user = authState.valueOrNull;
    final dashboardAsync = ref.watch(adminDashboardProvider);
    final theme = Theme.of(context);

    final pages = <Widget>[
      _AdminConsoleTab(
        user: user,
        dashboardAsync: dashboardAsync,
        onSelectTab: _onSelectTab,
      ),
      const MemberDashboard(),
      const NationalHubScreen(),
    ];

    return DashboardTabPopScope(
      selectedIndex: _selectedIndex,
      onSelectTab: _onSelectTab,
      child: Scaffold(
        appBar: _selectedIndex == 0
            ? AppBar(
                leading: IconButton(
                  icon: CircleAvatar(
                    radius: 15,
                    backgroundColor: theme.colorScheme.primaryContainer,
                    child: Text(
                      user?.displayName.isNotEmpty == true
                          ? user!.displayName[0].toUpperCase()
                          : 'A',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: theme.colorScheme.onPrimaryContainer,
                      ),
                    ),
                  ),
                  tooltip: 'Super Admin Profile',
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const AdminProfileScreen(),
                      ),
                    );
                  },
                ),
                actions: [
                  DashboardAppBarActions(
                    user: user,
                    onRefresh: () async {
                      ref.invalidate(organizationsStreamProvider);
                      ref.invalidate(allUsersStreamProvider);
                      ref.invalidate(adminDashboardProvider);
                    },
                  ),
                ],
              )
            : null,
        body: IndexedStack(index: _selectedIndex, children: pages),
        bottomNavigationBar: BottomNavigationBar(
          currentIndex: _selectedIndex,
          onTap: _onSelectTab,
          type: BottomNavigationBarType.fixed,
          selectedItemColor: AppTheme.primary(context),
          unselectedItemColor: theme.colorScheme.onSurfaceVariant,
          selectedFontSize: 12,
          unselectedFontSize: 11,
          items: const [
            BottomNavigationBarItem(
              icon: Icon(Icons.admin_panel_settings_outlined),
              activeIcon: Icon(Icons.admin_panel_settings),
              label: 'Admin Console',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.badge_outlined),
              activeIcon: Icon(Icons.badge),
              label: 'Branch Member',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.public_outlined),
              activeIcon: Icon(Icons.public),
              label: 'National Branch',
            ),
          ],
        ),
      ),
    );
  }
}

class _AdminConsoleTab extends ConsumerWidget {
  final UserModel? user;
  final AsyncValue<AdminDashboardData> dashboardAsync;
  final ValueChanged<int> onSelectTab;

  const _AdminConsoleTab({
    required this.user,
    required this.dashboardAsync,
    required this.onSelectTab,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final orgAsync = ref.watch(currentOrganizationProvider);
    final currentOrg = orgAsync.valueOrNull;
    final currency = NumberFormat.currency(symbol: '₦', decimalDigits: 0);

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(organizationsStreamProvider);
        ref.invalidate(allUsersStreamProvider);
        ref.invalidate(adminDashboardProvider);
      },
      child: dashboardAsync.when(
        data: (data) {
          return ListView(
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              MediaQuery.paddingOf(context).bottom + 24,
            ),
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  'Welcome, ${user?.displayName.isNotEmpty == true ? user!.displayName : 'Super Admin'}',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                    letterSpacing: -0.3,
                  ),
                  maxLines: 1,
                ),
              ),
              const SizedBox(height: 16),
              if (data.pendingLicenseReviews > 0) ...[
                _ActionAlertCard(
                  icon: Icons.receipt_long_rounded,
                  color: Colors.amber,
                  title:
                      '${data.pendingLicenseReviews} License Payment${data.pendingLicenseReviews == 1 ? '' : 's'} Pending Review',
                  subtitle:
                      'An organisation submitted annual license transfer proof awaiting Super Admin verification & activation.',
                  actionLabel: 'Review & Activate',
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const OrganizationManagementScreen(
                          initialStatusFilter: 'License Pending',
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 12),
              ],
              if (data.pendingOrgVerifications > 0) ...[
                _ActionAlertCard(
                  icon: Icons.shield_outlined,
                  color: Colors.blue,
                  title:
                      '${data.pendingOrgVerifications} Organisation${data.pendingOrgVerifications == 1 ? '' : 's'} Awaiting Verification',
                  subtitle:
                      'Newly registered community associations are waiting for platform compliance approval.',
                  actionLabel: 'Verify Now',
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const OrganizationManagementScreen(
                          initialStatusFilter: 'Pending Review',
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 12),
              ],
              _buildMembershipCard(context, theme, currentOrg),
              const SizedBox(height: 20),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AdminMetricCard(
                        label: 'Collections',
                        value: currency.format(data.totalCollections),
                        icon: Icons.account_balance_wallet,
                        color: Colors.teal,
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const AdminPaymentsScreen(),
                            ),
                          );
                        },
                      ),
                      const SizedBox(width: 12),
                      AdminMetricCard(
                        label: 'Organisations',
                        value: data.totalOrganizations.toString(),
                        icon: Icons.business,
                        color: theme.colorScheme.primary,
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  const OrganizationManagementScreen(),
                            ),
                          );
                        },
                      ),
                      const SizedBox(width: 12),
                      AdminMetricCard(
                        label: 'Active Orgs',
                        value: data.activeOrganizations.toString(),
                        icon: Icons.check_circle,
                        color: Colors.green,
                      ),
                      const SizedBox(width: 12),
                      AdminMetricCard(
                        label: 'Total Users',
                        value: data.totalUsers.toString(),
                        icon: Icons.people,
                        color: Colors.blue,
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const AdminUsersScreen(),
                            ),
                          );
                        },
                      ),
                      const SizedBox(width: 12),
                      AdminMetricCard(
                        label: 'Pending Users',
                        value: data.pendingApprovals.toString(),
                        icon: Icons.pending_actions,
                        color: Colors.orange,
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  const AdminUsersScreen(filterPending: true),
                            ),
                          );
                        },
                      ),
                      const SizedBox(width: 12),
                      AdminMetricCard(
                        label: 'License Proofs',
                        value: data.pendingLicenseReviews.toString(),
                        icon: Icons.verified_user_outlined,
                        color: Colors.amber,
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const OrganizationManagementScreen(
                                initialStatusFilter: 'License Pending',
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'System Management',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          QuickActionCard(
                            title: 'Manage Members',
                            subtitle: 'All members & orgs',
                            icon: Icons.people_alt_outlined,
                            color: Colors.blue,
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const AdminUsersScreen(),
                                ),
                              );
                            },
                          ),
                          const SizedBox(width: 12),
                          QuickActionCard(
                            title: 'Payment Ledger',
                            subtitle: 'Track all payments',
                            icon: Icons.account_balance_wallet_outlined,
                            color: Colors.teal,
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const AdminPaymentsScreen(),
                                ),
                              );
                            },
                          ),
                          const SizedBox(width: 12),
                          QuickActionCard(
                            title: 'Organisations',
                            subtitle: 'Manage organisations',
                            icon: Icons.business,
                            color: theme.colorScheme.primary,
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) =>
                                      const OrganizationManagementScreen(),
                                ),
                              );
                            },
                          ),
                          const SizedBox(width: 12),
                          QuickActionCard(
                            title: 'Branch Calls',
                            subtitle: 'Calling directory',
                            icon: Icons.phone_in_talk,
                            color: Colors.deepPurple,
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const BranchDirectoryScreen(),
                                ),
                              );
                            },
                          ),
                          const SizedBox(width: 12),
                          QuickActionCard(
                            title: 'Settings',
                            subtitle: 'System configuration',
                            icon: Icons.settings,
                            color: Colors.orange,
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) =>
                                      const SystemConfigurationScreen(),
                                ),
                              );
                            },
                          ),
                          const SizedBox(width: 12),
                          QuickActionCard(
                            title: 'My Profile',
                            subtitle: 'Super Admin profile',
                            icon: Icons.person_outline,
                            color: Colors.indigo,
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const AdminProfileScreen(),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
            ],
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, color: Colors.red, size: 48),
              const SizedBox(height: 16),
              Text('Error: $error', style: const TextStyle(color: Colors.red)),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () {
                  ref.invalidate(organizationsStreamProvider);
                  ref.invalidate(allUsersStreamProvider);
                  ref.invalidate(adminDashboardProvider);
                },
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMembershipCard(
    BuildContext context,
    ThemeData theme,
    OrganizationModel? org,
  ) {
    final branchName = user?.branchName?.isNotEmpty == true
        ? user!.branchName!
        : (org?.name != null
              ? '${org!.name} (Primary)'
              : 'Local Branch Member');

    final nationalTitle = user?.nationalRole != null
        ? 'National Executive (${user!.nationalRole!.displayName})'
        : 'National Assembly & Council';

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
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
                    color: AppTheme.primaryContainer(context),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.badge_outlined,
                    size: 20,
                    color: AppTheme.primary(context),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Member Affiliations',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'You hold registered status in branch and national tiers',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            // Branch Membership Tile
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.5,
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.location_on_outlined,
                    size: 20,
                    color: AppTheme.primary(context),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Branch Member',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        Text(
                          branchName,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => onSelectTab(1),
                    icon: const Icon(Icons.arrow_forward, size: 14),
                    label: const Text(
                      'Member View',
                      style: TextStyle(fontSize: 12),
                    ),
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            // National Branch Tile
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.5,
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.public_outlined,
                    size: 20,
                    color: Colors.amber,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'National Branch',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        Text(
                          nationalTitle,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => onSelectTab(2),
                    icon: const Icon(Icons.arrow_forward, size: 14),
                    label: const Text(
                      'National Hub',
                      style: TextStyle(fontSize: 12),
                    ),
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionAlertCard extends StatelessWidget {
  final IconData icon;
  final MaterialColor color;
  final String title;
  final String subtitle;
  final String actionLabel;
  final VoidCallback onTap;

  const _ActionAlertCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final statusColor = AppTheme.statusColor(context, color);
    final statusBg = AppTheme.statusBg(context, color);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: statusBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: statusColor.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: statusColor, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: statusColor,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppTheme.onSurface(context),
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: SizedBox(
              height: 32,
              child: FilledButton.tonal(
                onPressed: onTap,
                style: FilledButton.styleFrom(
                  backgroundColor: statusColor.withValues(alpha: 0.16),
                  foregroundColor: statusColor,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  visualDensity: VisualDensity.compact,
                ),
                child: Text(
                  actionLabel,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
