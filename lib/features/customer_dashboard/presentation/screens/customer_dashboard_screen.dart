import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/lang/app_localizations.dart';
import '../../../../core/routing/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/app_formatters.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/summary_card.dart';
import '../../../../providers/auth_provider.dart';
import '../../../../providers/customer_providers.dart';
import '../../../../providers/location_request_provider.dart';
import '../../../../providers/notification_provider.dart';
import '../../../../shared/widgets/state_widgets.dart';
import '../../../feed/presentation/screens/video_download_playlists_screen.dart';
import '../../../location/presentation/widgets/customer_location_banner.dart';

class CustomerDashboardScreen extends StatefulWidget {
  const CustomerDashboardScreen({super.key});

  @override
  State<CustomerDashboardScreen> createState() =>
      _CustomerDashboardScreenState();
}

class _CustomerDashboardScreenState extends State<CustomerDashboardScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<NotificationProvider>().refresh(isCustomer: true);
      context.read<LocationRequestProvider>().refreshCustomerRequests();
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final auth = context.watch<AuthProvider>();
    final dashboard = context.watch<CustomerDashboardProvider>();
    final payments = context.watch<RecentPaymentsProvider>();
    final notifications = context.watch<NotificationProvider>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('My Loans'),
        actions: [
          IconButton(
            tooltip: t.t('webDownloaderTitle'),
            onPressed: () => openPlaylistsWithPolicy(context),
            icon: const Icon(Icons.download_for_offline_outlined),
          ),
          Stack(
            alignment: Alignment.center,
            children: [
              IconButton(
                tooltip: t.t('notifications'),
                onPressed: () => context.push(AppRoutes.customerNotifications),
                icon: const Icon(Icons.notifications_outlined),
              ),
              if (notifications.unreadCount > 0)
                Positioned(
                  right: 8,
                  top: 8,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: Colors.red,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      notifications.unreadCount > 9
                          ? '9+'
                          : '${notifications.unreadCount}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          IconButton(
            onPressed: () => context.push(AppRoutes.customerProfile),
            icon: const Icon(Icons.person_outline),
          ),
          IconButton(
            tooltip: t.t('logout'),
            onPressed: () => context.read<AuthProvider>().logout(),
            icon: const Icon(Icons.logout),
          )
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await Future.wait([
            dashboard.refresh(),
            payments.refresh(),
            context.read<CustomerLoansProvider>().refresh(),
            notifications.refresh(isCustomer: true),
            context.read<LocationRequestProvider>().refreshCustomerRequests(),
          ]);
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
          children: [
            const CustomerLocationBanner(),
            Text(
              'Welcome, ${auth.session?.user.name ?? 'Customer'}',
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 14),
            if (dashboard.loading && dashboard.data == null)
              const LoadingSkeleton(height: 150),
            if (dashboard.error != null && dashboard.data == null)
              ErrorStateWidget(
                  message: dashboard.error!, onRetry: dashboard.refresh),
            if (dashboard.data != null) ...[
              if (dashboard.usingSampleData)
                SampleDataBanner(message: dashboard.warning),
              AppCard(
                color: AppColors.primary,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Total Outstanding Balance',
                      style: TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      AppFormatters.formatMoney(
                          dashboard.data!.totalBalance, 'USD'),
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 27,
                          fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _buildInfo(
                            'Next Payment',
                            AppFormatters.formatDate(
                                dashboard.data!.nextDueDate)),
                        _buildInfo(
                            'Total Paid',
                            AppFormatters.formatMoney(
                                dashboard.data!.totalPaid, 'USD')),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.65,
                children: [
                  SummaryCard(
                    title: 'Active Loans',
                    value: dashboard.data!.activeLoans.toString(),
                    icon: Icons.assignment,
                    color: Colors.blue,
                  ),
                  SummaryCard(
                    title: 'Late Amount',
                    value: AppFormatters.formatMoney(
                        dashboard.data!.lateAmount, 'USD'),
                    icon: Icons.warning_amber,
                    color: Colors.red,
                  ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            const Text(
              'Quick Actions',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 9),
            Row(
              children: [
                Expanded(
                  child: _QuickAction(
                    icon: Icons.qr_code_scanner,
                    label: 'ABA KHQR',
                    color: Colors.blue,
                    onTap: () => context.push(AppRoutes.customerKhqr),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _QuickAction(
                    icon: Icons.history,
                    label: 'Loans',
                    color: Colors.green,
                    onTap: () => context.push(AppRoutes.customerLoans),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _QuickAction(
                    icon: Icons.chat_outlined,
                    label: 'Support',
                    color: Colors.orange,
                    onTap: () => context.push(AppRoutes.customerChats),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _QuickAction(
                    icon: Icons.download_for_offline_outlined,
                    label: t.t('webDownloaderTitle'),
                    color: const Color(0xFF1877F2),
                    onTap: () => openPlaylistsWithPolicy(context),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Text(
              'Recent Payments',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            if (payments.loading && payments.data == null)
              const LoadingSkeleton(height: 100),
            if (payments.error != null && payments.data == null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text('Error loading payments: ${payments.error}'),
              ),
            if (payments.data != null) ...[
              if (payments.data!.isEmpty)
                const EmptyStateWidget(message: 'No recent payments'),
              ...payments.data!.take(3).map(
                    (p) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      leading: CircleAvatar(
                        radius: 17,
                        backgroundColor: Colors.green.shade100,
                        child:
                            const Icon(Icons.arrow_upward, color: Colors.green),
                      ),
                      title: Text(p.receiptNumber),
                      subtitle: Text(AppFormatters.formatDate(p.paymentDate)),
                      trailing: Text(
                        AppFormatters.formatMoney(p.amount, 'USD'),
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, color: Colors.green),
                      ),
                    ),
                  ),
            ],
          ],
        ),
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: 0,
        type: BottomNavigationBarType.fixed,
        onTap: (index) {
          if (index == 1) context.go(AppRoutes.publicFeed);
          if (index == 2) context.push(AppRoutes.customerLoans);
          if (index == 3) context.push(AppRoutes.customerChats);
          if (index == 4) context.push(AppRoutes.customerProfile);
        },
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Home'),
          BottomNavigationBarItem(icon: Icon(Icons.dynamic_feed), label: 'Feed'),
          BottomNavigationBarItem(icon: Icon(Icons.assignment), label: 'Loans'),
          BottomNavigationBarItem(icon: Icon(Icons.chat), label: 'Chat'),
          BottomNavigationBarItem(icon: Icon(Icons.person), label: 'Profile'),
        ],
      ),
    );
  }

  Widget _buildInfo(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: const TextStyle(color: Colors.white70, fontSize: 12)),
        Text(value,
            style: const TextStyle(
                color: Colors.white, fontWeight: FontWeight.bold)),
      ],
    );
  }
}

class _QuickAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _QuickAction(
      {required this.icon,
      required this.label,
      required this.color,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 6),
      child: Column(
        children: [
          Icon(icon, color: color, size: 25),
          const SizedBox(height: 5),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 11),
          ),
        ],
      ),
    );
  }
}
