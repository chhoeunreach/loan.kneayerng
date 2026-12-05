import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/lang/app_localizations.dart';
import '../../../../core/routing/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/app_formatters.dart';
import '../../../../core/utils/string_safety.dart';
import '../../../../core/widgets/auth_network_image.dart';
import '../../../../features/customer/domain/models/loan_model.dart';
import '../../../../features/staff/data/staff_loan_repository.dart';
import '../../../../models/staff_dashboard_model.dart';
import '../../../../providers/auth_provider.dart';
import '../../../../providers/notification_provider.dart';
import '../../../../providers/staff_providers.dart';
import '../../../../shared/widgets/state_widgets.dart';

class StaffDashboardScreen extends StatefulWidget {
  const StaffDashboardScreen({super.key});

  @override
  State<StaffDashboardScreen> createState() => _StaffDashboardScreenState();
}

class _StaffDashboardScreenState extends State<StaffDashboardScreen> {
  List<LoanModel> _loans = const [];
  bool _loadingLoans = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadLoans();
      context.read<NotificationProvider>().refresh(isCustomer: false);
    });
  }

  Future<void> _refresh() async {
    await Future.wait([
      context.read<StaffDashboardProvider>().refresh(),
      context.read<NotificationProvider>().refresh(isCustomer: false),
      _loadLoans(),
    ]);
  }

  Future<void> _loadLoans() async {
    setState(() => _loadingLoans = true);
    try {
      final locationId = context.read<AuthProvider>().activeLocationId;
      final repo = context.read<StaffLoanRepository>();
      final loans =
          await repo.getLoans(status: 'active', locationId: locationId);
      if (!mounted) return;
      final preview = loans.take(6).toList();
      setState(() => _loans = preview);

      final updatedById =
          await repo.fetchMissingPhotosBatch(preview, concurrency: 6);
      if (!mounted) return;
      if (updatedById.isNotEmpty) {
        setState(() {
          _loans = _loans
              .map((item) => updatedById[item.id] ?? item)
              .toList();
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _loans = const []);
    } finally {
      if (mounted) setState(() => _loadingLoans = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final auth = context.watch<AuthProvider>();
    final session = auth.session;
    final dashboard = context.watch<StaffDashboardProvider>();
    final notifications = context.watch<NotificationProvider>();
    final data = dashboard.data;

    final visibleActions = _quickActions.where((item) {
      if (item.permission == null) return true;
      return auth.hasPermission(item.permission!);
    }).toList();

    return Scaffold(
      extendBody: true,
      backgroundColor: const Color(0xFFEFF8FA),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: CustomScrollView(
          slivers: [
            SliverAppBar(
              pinned: true,
              expandedHeight: 190,
              backgroundColor: const Color(0xFFCFEFFF),
              foregroundColor: Colors.black,
              centerTitle: true,
              title: const Text(
                'Staff Dashboard',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              actions: [
                Stack(
                  alignment: Alignment.center,
                  children: [
                    IconButton(
                      tooltip: t.t('notifications'),
                      onPressed: () =>
                          context.push(AppRoutes.staffNotifications),
                      icon: const Icon(Icons.notifications_outlined),
                    ),
                    if (notifications.unreadCount > 0)
                      Positioned(
                        right: 8,
                        top: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 5, vertical: 1),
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
                  onPressed: () => context.push(AppRoutes.settings),
                  icon: const Icon(Icons.settings_outlined),
                ),
                IconButton(
                  tooltip: t.t('logout'),
                  onPressed: () => context.read<AuthProvider>().logout(),
                  icon: const Icon(Icons.logout),
                ),
              ],
              flexibleSpace: FlexibleSpaceBar(
                background: _DashboardHeader(
                  name: session?.user.name ?? 'Staff',
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Transform.translate(
                offset: const Offset(0, -22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (session != null && session.locations.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xFFD0E7F0)),
                          ),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<int?>(
                              isExpanded: true,
                              value: session.selectedLocationId,
                              hint: Text(t.t('selectBranch')),
                              items: [
                                if (session.isOwnerOrAdmin ||
                                    session.locations.length > 1)
                                  DropdownMenuItem<int?>(
                                    value: null,
                                    child: Text(
                                      t.t('allBranches'),
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700),
                                    ),
                                  ),
                                ...session.locations.map(
                                  (loc) => DropdownMenuItem<int?>(
                                    value: loc.id,
                                    child: Text(
                                      loc.name,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                ),
                              ],
                              onChanged: (value) async {
                                await context
                                    .read<AuthProvider>()
                                    .selectBranch(value);
                                if (mounted) _refresh();
                              },
                            ),
                          ),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: _DashboardStats(
                        data: data,
                        loading: dashboard.loading && data == null,
                        error: dashboard.error,
                        onRetry: dashboard.refresh,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _LoanPreviewSection(
                      loans: _loans,
                      loading: _loadingLoans,
                    ),
                    const SizedBox(height: 12),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 20),
                      child: Text(
                        'Quick Actions',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: _QuickActionGrid(
                        items: visibleActions,
                      ),
                    ),
                    const SizedBox(height: 100),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.96),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.12),
              blurRadius: 18,
              offset: const Offset(0, -5),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          child: BottomNavigationBar(
            currentIndex: 0,
            type: BottomNavigationBarType.fixed,
            selectedItemColor: AppColors.primary,
            unselectedItemColor: const Color(0xFF667085),
            showUnselectedLabels: true,
            onTap: (index) {
              if (index == 1) context.go(AppRoutes.publicFeed);
              if (index == 2) context.push(AppRoutes.staffLoans);
              if (index == 3) context.push(AppRoutes.staffCalculate);
              if (index == 4) context.push(AppRoutes.staffChats);
            },
            items: [
              const BottomNavigationBarItem(
                  icon: Icon(Icons.home_rounded), label: 'Home'),
              BottomNavigationBarItem(
                  icon: const Icon(Icons.dynamic_feed),
                  label: t.t('socialNavLabel')),
              const BottomNavigationBarItem(
                  icon: Icon(Icons.assignment), label: 'Loans'),
              const BottomNavigationBarItem(
                  icon: Icon(Icons.calculate), label: 'Calculate'),
              const BottomNavigationBarItem(
                  icon: Icon(Icons.chat), label: 'Chat'),
            ],
          ),
        ),
      ),
    );
  }

  static const _quickActions = [
    _QuickAction(
        'Customers', Icons.people, AppRoutes.staffCustomers, Colors.blue,
        permission: 'loan.customer.view'),
    _QuickAction(
        'Loans', Icons.assignment, AppRoutes.staffLoans, Colors.indigo,
        permission: 'loan.view'),
    _QuickAction(
        'Payments', Icons.add_card, AppRoutes.staffPaymentCreate, Colors.green,
        permission: 'loan.payment.receive'),
    _QuickAction(
        'Proofs', Icons.fact_check, AppRoutes.staffPaymentProofs, Colors.pink,
        permission: 'loan.payment.approve_proof'),
    _QuickAction(
        'Social', Icons.public_rounded, AppRoutes.publicFeed, Color(0xFF1877F2)),
    _QuickAction(
        'News Feed', Icons.dynamic_feed, AppRoutes.staffFeed, Colors.deepPurple,
        permission: 'loan.feed.view'),
    _QuickAction('គណនារំលស់', Icons.calculate_outlined, AppRoutes.staffFeed,
        Color(0xFF0EA5E9),
        permission: 'loan.feed.view', extra: {'openCreate': true}),
    _QuickAction(
        'Visits', Icons.location_on, AppRoutes.staffVisitCreate, Colors.orange),
    _QuickAction('GPS', Icons.map, AppRoutes.staffGps, Colors.teal,
        permission: 'loan.location.view'),
    _QuickAction(
        'ID Scan', Icons.badge, AppRoutes.staffCustomerCreate, Colors.purple,
        permission: 'loan.customer.create'),
    _QuickAction('Sync', Icons.sync, AppRoutes.offlineSync, Colors.cyan),
    _QuickAction(
        'Settings', Icons.settings, AppRoutes.settings, Colors.blueGrey),
  ];
}

class _DashboardHeader extends StatelessWidget {
  const _DashboardHeader({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final displayName = safeDisplayText(name, 'Staff');
    final initial = safeInitial(displayName, fallback: 'S');
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFC9ECFF), Color(0xFFD9F6EA)],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            left: -48,
            right: -48,
            bottom: -88,
            child: Container(
              height: 170,
              decoration: const BoxDecoration(
                color: Color(0xFF07515A),
                borderRadius: BorderRadius.vertical(
                  top: Radius.circular(110),
                ),
              ),
            ),
          ),
          Positioned(
            left: 20,
            right: 20,
            bottom: 42,
            child: Row(
              children: [
                Container(
                  width: 74,
                  height: 74,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      colors: [Color(0xFF3BC4F2), Color(0xFF7157D9)],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.blue.withValues(alpha: 0.25),
                        blurRadius: 12,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Container(
                    margin: const EdgeInsets.all(3),
                    decoration: const BoxDecoration(
                      color: Color(0xFFEAF8FF),
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Text(
                        initial,
                        style: const TextStyle(
                          color: AppColors.primary,
                          fontSize: 26,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Hello, $displayName',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.black,
                          fontSize: 21,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 3),
                      const Text(
                        'Collector / Staff',
                        style: TextStyle(
                          color: Color(0xFF344054),
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DashboardStats extends StatelessWidget {
  const _DashboardStats({
    required this.data,
    required this.loading,
    required this.error,
    required this.onRetry,
  });

  final StaffDashboardModel? data;
  final bool loading;
  final String? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (loading) return const LoadingSkeleton(height: 300);
    if (error != null && data == null) {
      return ErrorStateWidget(message: error!, onRetry: onRetry);
    }
    final dashboard = data ??
        StaffDashboardModel(
          activeCustomers: 0,
          todayNewCustomers: 0,
          todayNewCustomerPayments: 0,
          todayNewCustomerDate: '',
          lateCustomers: 0,
          activeLoans: 0,
          todayCollection: 0,
          monthlyCollection: 0,
          unreadChats: 0,
        );
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 1.7,
      children: [
        _StatCard(
          title: 'Active Customers',
          value: dashboard.activeCustomers.toString(),
          detail: 'Not yet pay off',
          icon: Icons.groups_2_outlined,
          color: const Color(0xFF8EC5FF),
          accent: const Color(0xFF3977DB),
          onTap: () => context.push(AppRoutes.staffLoans),
        ),
        _StatCard(
          title: 'Today New Customers',
          value: dashboard.todayNewCustomers.toString(),
          detail: [
            dashboard.todayNewCustomerDate.trim().isEmpty
                ? 'Loan today'
                : 'Loan ${AppFormatters.formatDate(dashboard.todayNewCustomerDate)}',
            AppFormatters.formatMoney(
              dashboard.todayNewCustomerPayments,
              'USD',
            ),
          ].join('  '),
          icon: Icons.person_add_alt_1_outlined,
          color: const Color(0xFFF59A23),
          accent: const Color(0xFFFFF1D6),
          dark: true,
        ),
        _StatCard(
          title: 'Today Collection',
          value: AppFormatters.formatMoney(dashboard.todayCollection, 'USD'),
          icon: Icons.payments_outlined,
          color: const Color(0xFF1D6D3D),
          accent: const Color(0xFFC8F7D4),
          dark: true,
        ),
        _StatCard(
          title: 'Late Customers',
          value: dashboard.lateCustomers.toString(),
          detail: 'Late pay customers',
          icon: Icons.warning_amber_outlined,
          color: const Color(0xFFD7373F),
          accent: const Color(0xFFFFD8DB),
          dark: true,
          onTap: () => context.push(AppRoutes.staffLateCustomers),
        ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
    required this.accent,
    this.detail,
    this.dark = false,
    this.onTap,
  });

  final String title;
  final String value;
  final String? detail;
  final IconData icon;
  final Color color;
  final Color accent;
  final bool dark;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final textColor = dark ? Colors.white : Colors.black;
    final subColor =
        dark ? Colors.white.withValues(alpha: 0.82) : Colors.black87;
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(14),
      elevation: 0,
      shadowColor: color.withValues(alpha: 0.28),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: 0.28),
                blurRadius: 14,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Stack(
            children: [
              Align(
                alignment: Alignment.topRight,
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, color: accent, size: 22),
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: textColor,
                      fontSize: 19,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: subColor,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (detail != null && detail!.trim().isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      detail!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: subColor.withValues(alpha: 0.82),
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LoanPreviewSection extends StatelessWidget {
  const _LoanPreviewSection({
    required this.loans,
    required this.loading,
  });

  final List<LoanModel> loans;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    if (loading && loans.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(horizontal: 20),
        child: LoadingSkeleton(height: 130),
      );
    }
    if (loans.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: 168,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        scrollDirection: Axis.horizontal,
        itemCount: loans.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (context, index) => _LoanPreviewCard(loan: loans[index]),
      ),
    );
  }
}

class _LoanPreviewCard extends StatelessWidget {
  const _LoanPreviewCard({required this.loan});

  final LoanModel loan;

  @override
  Widget build(BuildContext context) {
    final item = loan.items.isNotEmpty ? loan.items.first : null;
    final product = item?.productName.trim() ?? '';
    final payoff =
        loan.payoffAmount > 0 ? loan.payoffAmount : loan.balanceAmount;
    return SizedBox(
      width: 320,
      child: Card(
        margin: EdgeInsets.zero,
        elevation: 5,
        shadowColor: Colors.black.withValues(alpha: 0.14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => context.push(
            AppRoutes.staffLoanDetail.replaceAll(':id', loan.id.toString()),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        loan.loanNumber.isEmpty
                            ? 'Loan #${loan.id}'
                            : loan.loanNumber,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    _SmallPill(loan.status.toUpperCase()),
                    const SizedBox(width: 6),
                    const Icon(Icons.more_vert, size: 20),
                  ],
                ),
                const SizedBox(height: 7),
                Row(
                  children: [
                    _SmallAvatar(
                      name: loan.customerName,
                      photoUrl: loan.customerPhotoUrl,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            loan.customerName.isEmpty
                                ? 'Unknown customer'
                                : loan.customerName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          Text(
                            loan.customerPhone,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xFF667085),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  product.isEmpty ? 'Product not set' : product,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF344054),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                Row(
                  children: [
                    Expanded(
                      child: _LoanMiniStat(
                        label: 'Loan Progress',
                        value:
                            '${loan.schedulePaidTotal} of ${loan.scheduleTotal}',
                      ),
                    ),
                    Expanded(
                      child: _LoanMiniStat(
                        label: 'Not Paid',
                        value: loan.scheduleUnpaidTotal.toString(),
                      ),
                    ),
                    Expanded(
                      child: _LoanMiniStat(
                        label: 'Pay off amount',
                        value: AppFormatters.formatMoney(payoff, loan.currency),
                        color: Colors.red,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SmallAvatar extends StatelessWidget {
  const _SmallAvatar({required this.name, required this.photoUrl});

  final String name;
  final String photoUrl;

  @override
  Widget build(BuildContext context) {
    final displayName = safeDisplayText(name, 'Staff');
    final initial = safeInitial(displayName, fallback: 'S');
    return Container(
      width: 40,
      height: 40,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.primary.withValues(alpha: 0.12),
      ),
      child: AuthNetworkImage(
        url: photoUrl,
        width: 40,
        height: 40,
        memCacheWidth: 120,
        memCacheHeight: 120,
        showSpinner: false,
        fit: BoxFit.cover,
        fallback: Center(
          child: Text(
            initial,
            style: const TextStyle(
              color: AppColors.primary,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
      ),
    );
  }
}

class _SmallPill extends StatelessWidget {
  const _SmallPill(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFFDDF2FA),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFAAD7E7)),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Color(0xFF216278),
          fontSize: 11,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}

class _LoanMiniStat extends StatelessWidget {
  const _LoanMiniStat({
    required this.label,
    required this.value,
    this.color,
  });

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 11,
            color: Colors.black,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12,
            color: color ?? const Color(0xFF344054),
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}

class _QuickActionGrid extends StatelessWidget {
  const _QuickActionGrid({required this.items});

  final List<_QuickAction> items;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 0.92,
      ),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        return InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => context.push(item.route, extra: item.extra),
          child: Column(
            children: [
              Expanded(
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.52),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.white),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.08),
                        blurRadius: 10,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: Icon(item.icon, color: item.color, size: 23),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                item.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 11,
                  color: Colors.black,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _QuickAction {
  const _QuickAction(this.title, this.icon, this.route, this.color,
      {this.permission, this.extra});

  final String title;
  final IconData icon;
  final String route;
  final Color color;
  final String? permission;
  final Object? extra;
}
