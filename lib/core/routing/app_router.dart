import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../providers/feed_provider.dart';
import '../../features/auth/models/auth_session.dart';
import '../../features/auth/presentation/screens/customer_login_screen.dart';
import '../../features/auth/presentation/screens/customer_register_screen.dart';
import '../../features/auth/presentation/screens/login_type_screen.dart';
import '../../features/auth/presentation/screens/splash_screen.dart';
import '../../features/auth/presentation/screens/staff_login_screen.dart';
import '../../features/customer/presentation/screens/aba_khqr_screen.dart';
import '../../features/customer/presentation/screens/customer_loan_detail_screen.dart';
import '../../features/customer/presentation/screens/customer_loans_screen.dart';
import '../../features/customer/presentation/screens/customer_profile_screen.dart';
import '../../features/customer_dashboard/presentation/screens/customer_dashboard_screen.dart';
import '../../features/staff/presentation/screens/id_card_scan_screen.dart';
import '../../features/staff/presentation/screens/offline_sync_screen.dart';
import '../../features/staff/presentation/screens/loan_print_screen.dart';
import '../../features/customer/domain/models/loan_model.dart';
import '../../features/staff/presentation/screens/staff_calculate_screen.dart';
import '../../features/staff/presentation/screens/staff_customer_detail_screen.dart';
import '../../features/staff/presentation/screens/staff_loan_create_screen.dart';
import '../../features/staff/presentation/screens/staff_loan_detail_screen.dart';
import '../../features/staff/presentation/screens/staff_collection_visit_screen.dart';
import '../../features/staff/presentation/screens/staff_loans_screen.dart';
import '../../features/staff/presentation/screens/staff_customer_list_screen.dart';
import '../../features/staff_dashboard/presentation/screens/staff_dashboard_screen.dart';
import '../../features/chat/presentation/screens/chat_detail_screen.dart';
import '../../features/chat/presentation/screens/customer_chat_inbox_screen.dart';
import '../../features/chat/presentation/screens/staff_chat_inbox_screen.dart';
import '../../features/chat/domain/models/chat_channel.dart';
import '../../features/notifications/presentation/screens/notification_inbox_screen.dart';
import '../../features/feed/presentation/screens/public_feed_screen.dart';
import '../../features/feed/presentation/screens/staff_feed_manage_screen.dart';
import '../../features/feed/presentation/screens/video_download_playlists_screen.dart';
import '../../features/staff/presentation/screens/staff_payment_proofs_screen.dart';
import '../../shared/presentation/screens/gps_tracking_screen.dart';
import '../../features/settings/presentation/screens/server_settings_screen.dart';

class AppRoutes {
  static const splash = '/';
  static const loginType = '/login-type';
  static const staffLogin = '/staff/login';
  static const customerLogin = '/customer/login';
  static const customerRegister = '/customer/register';

  // Staff
  static const staffDashboard = '/staff/dashboard';
  static const staffCustomers = '/staff/customers';
  static const staffLateCustomers = '/staff/customers/late';
  static const staffCustomerDetail = '/staff/customers/:id';
  static const staffCustomerCreate = '/staff/customers/create';
  static const staffLoans = '/staff/loans';
  static const staffCalculate = '/staff/calculate';
  static const staffLoanCreate = '/staff/loans/create';
  static const staffLoanEdit = '/staff/loans/:id/edit';
  static const staffLoanDetail = '/staff/loans/:id';
  static const staffLoanPrint = '/staff/loans/:id/print';
  static const staffPaymentCreate = '/staff/payments/create';
  static const staffVisitCreate = '/staff/visits/create';
  static const staffGps = '/staff/gps';
  static const staffChats = '/staff/chats';
  static const staffChatDetail = '/staff/chats/:id';
  static const staffNotifications = '/staff/notifications';
  static const staffPaymentProofs = '/staff/payment-proofs';
  static const staffFeed = '/staff/feed';
  static const staffSettings = '/staff/settings';

  // Customer
  static const customerHome = '/customer/home';
  static const customerLoans = '/customer/loans';
  static const customerLoanDetail = '/customer/loans/:id';
  static const customerPay = '/customer/pay';
  static const customerKhqr = '/customer/khqr';
  static const customerGps = '/customer/gps';
  static const customerChats = '/customer/chats';
  static const customerChatDetail = '/customer/chats/:id';
  static const customerNotifications = '/customer/notifications';
  static const customerProfile = '/customer/profile';
  static const customerSettings = '/customer/settings';

  // Shared / Public
  static const publicFeed = '/feed';
  static const publicPlaylists = '/playlists';
  static const idCardScan = '/id-card-scan';
  static const offlineSync = '/offline-sync';
  static const settings = '/settings';
}

String? resolveAppRedirect({
  required bool initializing,
  required AuthSession? session,
  required String matchedLocation,
  bool allowPublicFeed = true,
  bool allowPublicPlaylists = true,
}) {
  final isSplash = matchedLocation == AppRoutes.splash;
  final isPublicFeed =
      matchedLocation == AppRoutes.publicFeed && allowPublicFeed;
  final isPublicPlaylists =
      matchedLocation == AppRoutes.publicPlaylists && allowPublicPlaylists;
  final isAuthFlow = matchedLocation == AppRoutes.loginType ||
      matchedLocation == AppRoutes.staffLogin ||
      matchedLocation == AppRoutes.customerLogin ||
      matchedLocation == AppRoutes.customerRegister;
  final isSettings = matchedLocation == AppRoutes.settings;

  if (initializing) {
    return isSplash ? null : AppRoutes.splash;
  }

  if (session == null) {
    if (isSplash) {
      return allowPublicFeed ? AppRoutes.publicFeed : AppRoutes.customerLogin;
    }
    return isPublicFeed || isPublicPlaylists || isAuthFlow || isSettings
        ? null
        : AppRoutes.customerLogin;
  }

  final isInStaff = matchedLocation.startsWith('/staff');
  final isInCustomer = matchedLocation.startsWith('/customer');

  if (session.userType == 'staff') {
    if (isInCustomer) return AppRoutes.staffDashboard;
    return isAuthFlow || isSplash ? AppRoutes.staffDashboard : null;
  } else {
    if (isInStaff) return AppRoutes.customerHome;
    return isAuthFlow || isSplash ? AppRoutes.customerHome : null;
  }
}

GoRouter createRouter(AuthProvider auth, {FeedProvider? feed}) {
  return GoRouter(
    initialLocation: AppRoutes.splash,
    refreshListenable:
        feed == null ? auth : Listenable.merge([auth, feed]),
    redirect: (context, state) => resolveAppRedirect(
      initializing: auth.initializing,
      session: auth.session,
      matchedLocation: state.matchedLocation,
      allowPublicFeed: feed?.allowPublicFeed ?? true,
      allowPublicPlaylists: feed?.allowPublicPlaylists ?? true,
    ),
    routes: [
      GoRoute(path: AppRoutes.splash, builder: (_, __) => const SplashScreen()),
      GoRoute(
          path: AppRoutes.loginType,
          builder: (_, __) => const LoginTypeScreen()),
      GoRoute(
          path: AppRoutes.staffLogin,
          builder: (_, __) => const StaffLoginScreen()),
      GoRoute(
          path: AppRoutes.customerLogin,
          builder: (_, __) => const CustomerLoginScreen()),
      GoRoute(
          path: AppRoutes.customerRegister,
          builder: (_, __) => const CustomerRegisterScreen()),

      // Staff
      GoRoute(
          path: AppRoutes.staffDashboard,
          builder: (_, __) => const StaffDashboardScreen()),
      GoRoute(
          path: AppRoutes.staffCustomers,
          builder: (_, __) => const StaffCustomerListScreen()),
      GoRoute(
          path: AppRoutes.staffLateCustomers,
          builder: (_, __) => const StaffCustomerListScreen(lateOnly: true)),
      GoRoute(
        path: AppRoutes.staffCustomerDetail,
        builder: (_, state) => StaffCustomerDetailScreen(
            customerId: int.tryParse(state.pathParameters['id'] ?? '') ?? 0),
      ),
      GoRoute(
          path: AppRoutes.staffCustomerCreate,
          builder: (_, __) => const IdCardScanScreen()),
      GoRoute(
          path: AppRoutes.staffLoans,
          builder: (_, __) => const StaffLoansScreen()),
      GoRoute(
          path: AppRoutes.staffCalculate,
          builder: (_, __) => const StaffCalculateScreen()),
      GoRoute(
          path: AppRoutes.staffLoanCreate,
          builder: (_, __) => const StaffLoanCreateScreen()),
      GoRoute(
        path: AppRoutes.staffLoanEdit,
        builder: (_, state) => StaffLoanCreateScreen(
          loanId: int.tryParse(state.pathParameters['id'] ?? '') ?? 0,
        ),
      ),
      GoRoute(
        path: AppRoutes.staffLoanDetail,
        builder: (_, state) => StaffLoanDetailScreen(
            loanId: int.tryParse(state.pathParameters['id'] ?? '') ?? 0),
      ),
      GoRoute(
        path: AppRoutes.staffLoanPrint,
        builder: (_, state) => LoanPrintScreen(
          loan: state.extra! as LoanModel,
        ),
      ),
      GoRoute(
          path: AppRoutes.staffPaymentCreate,
          builder: (_, __) => const StaffLoansScreen()),
      GoRoute(
          path: AppRoutes.staffVisitCreate,
          builder: (_, __) => const StaffCollectionVisitScreen()),
      GoRoute(
        path: AppRoutes.staffGps,
        builder: (_, state) {
          final extra = state.extra is Map ? state.extra as Map : const {};
          return GpsTrackingScreen(
            requestId: extra['requestId'] is int ? extra['requestId'] as int : null,
            customerName: extra['customerName']?.toString(),
          );
        },
      ),
      GoRoute(
          path: AppRoutes.staffNotifications,
          builder: (_, __) => const NotificationInboxScreen(isCustomer: false)),
      GoRoute(
          path: AppRoutes.staffPaymentProofs,
          builder: (_, __) => const StaffPaymentProofsScreen()),
      GoRoute(
        path: AppRoutes.staffFeed,
        builder: (_, state) {
          final extra = state.extra is Map ? state.extra as Map : const {};
          return StaffFeedManageScreen(
            openCreateOnLoad: extra['openCreate'] == true,
          );
        },
      ),
      GoRoute(
          path: AppRoutes.staffChats,
          builder: (_, __) => const StaffChatInboxScreen()),
      GoRoute(
        path: AppRoutes.staffChatDetail,
        builder: (_, state) => ChatDetailScreen(
          threadId: int.tryParse(state.pathParameters['id'] ?? '') ?? 0,
          isCustomer: false,
          channel: state.extra is ChatChannel
              ? state.extra as ChatChannel
              : ChatChannel.live,
        ),
      ),
      GoRoute(
          path: AppRoutes.staffSettings,
          builder: (_, __) => const ServerSettingsScreen()),

      // Customer
      GoRoute(
          path: AppRoutes.customerHome,
          builder: (_, __) => const CustomerDashboardScreen()),
      GoRoute(
          path: AppRoutes.customerLoans,
          builder: (_, __) => const CustomerLoansScreen()),
      GoRoute(
        path: AppRoutes.customerLoanDetail,
        builder: (_, state) => CustomerLoanDetailScreen(
            loanId: int.tryParse(state.pathParameters['id'] ?? '') ?? 0),
      ),
      GoRoute(
        path: AppRoutes.customerPay,
        builder: (_, state) {
          final extra = state.extra is Map ? state.extra as Map : const {};
          return AbaKhqrScreen(
            loanId: extra['loanId'] is int ? extra['loanId'] as int : 0,
            scheduleId: extra['scheduleId'] is int ? extra['scheduleId'] as int : null,
            amount: extra['amount'] is num ? (extra['amount'] as num).toDouble() : 0,
            currency: extra['currency']?.toString() ?? 'USD',
            openProofSheetInitially: true,
          );
        },
      ),
      GoRoute(
        path: AppRoutes.customerKhqr,
        builder: (_, state) {
          final extra = state.extra is Map ? state.extra as Map : const {};
          return AbaKhqrScreen(
            loanId: extra['loanId'] is int ? extra['loanId'] as int : 0,
            scheduleId: extra['scheduleId'] is int ? extra['scheduleId'] as int : null,
            amount: extra['amount'] is num ? (extra['amount'] as num).toDouble() : 0,
            currency: extra['currency']?.toString() ?? 'USD',
          );
        },
      ),
      GoRoute(
          path: AppRoutes.customerNotifications,
          builder: (_, __) => const NotificationInboxScreen(isCustomer: true)),
      GoRoute(
          path: AppRoutes.customerChats,
          builder: (_, __) => const CustomerChatInboxScreen()),
      GoRoute(
        path: AppRoutes.customerChatDetail,
        builder: (_, state) => ChatDetailScreen(
          threadId: int.tryParse(state.pathParameters['id'] ?? '') ?? 0,
          isCustomer: true,
          channel: state.extra is ChatChannel
              ? state.extra as ChatChannel
              : ChatChannel.live,
        ),
      ),
      GoRoute(
          path: AppRoutes.customerGps,
          builder: (_, __) => const GpsTrackingScreen()),
      GoRoute(
          path: AppRoutes.customerProfile,
          builder: (_, __) => const CustomerProfileScreen()),
      GoRoute(
          path: AppRoutes.customerSettings,
          builder: (_, __) => const ServerSettingsScreen()),

      // Shared / Public
      GoRoute(
          path: AppRoutes.publicFeed,
          builder: (_, __) => const PublicFeedScreen()),
      GoRoute(
          path: AppRoutes.publicPlaylists,
          builder: (_, __) => const VideoDownloadPlaylistsScreen()),
      GoRoute(
          path: AppRoutes.idCardScan,
          builder: (_, __) => const IdCardScanScreen()),
      GoRoute(
          path: AppRoutes.offlineSync,
          builder: (_, __) => const OfflineSyncScreen()),
      GoRoute(
          path: AppRoutes.settings,
          builder: (_, __) => const ServerSettingsScreen()),
    ],
  );
}

GoRouter routerOf(BuildContext context) =>
    Provider.of<GoRouter>(context, listen: false);
