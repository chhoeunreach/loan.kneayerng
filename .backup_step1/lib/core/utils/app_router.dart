import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/providers/auth_provider.dart';
import '../../features/auth/presentation/screens/customer_login_screen.dart';
import '../../features/auth/presentation/screens/login_type_screen.dart';
import '../../features/auth/presentation/screens/splash_screen.dart';
import '../../features/auth/presentation/screens/staff_login_screen.dart';
import '../../features/customer_dashboard/presentation/screens/customer_dashboard_screen.dart';
import '../../features/staff_dashboard/presentation/screens/staff_dashboard_screen.dart';

class AppRoutes {
  static const splash = '/';
  static const loginType = '/login-type';
  static const staffLogin = '/staff-login';
  static const customerLogin = '/customer-login';
  static const staffDashboard = '/staff';
  static const customerDashboard = '/customer';
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final auth = ref.watch(authProvider);

  return GoRouter(
    initialLocation: AppRoutes.splash,
    refreshListenable: GoRouterRefreshStream(auth.authStateStream),
    redirect: (context, state) {
      final isSplash = state.matchedLocation == AppRoutes.splash;
      final isAuthFlow = state.matchedLocation == AppRoutes.loginType ||
          state.matchedLocation == AppRoutes.staffLogin ||
          state.matchedLocation == AppRoutes.customerLogin;

      final session = auth.session;
      if (session == null) {
        if (isSplash) return AppRoutes.loginType;
        return isAuthFlow ? null : AppRoutes.loginType;
      }

      final isInStaff = state.matchedLocation.startsWith(AppRoutes.staffDashboard);
      final isInCustomer = state.matchedLocation.startsWith(AppRoutes.customerDashboard);

      if (session.userType == 'staff') {
        if (isInCustomer) return AppRoutes.staffDashboard;
        return isAuthFlow || isSplash ? AppRoutes.staffDashboard : null;
      } else {
        if (isInStaff) return AppRoutes.customerDashboard;
        return isAuthFlow || isSplash ? AppRoutes.customerDashboard : null;
      }
    },
    routes: [
      GoRoute(path: AppRoutes.splash, builder: (_, __) => const SplashScreen()),
      GoRoute(path: AppRoutes.loginType, builder: (_, __) => const LoginTypeScreen()),
      GoRoute(path: AppRoutes.staffLogin, builder: (_, __) => const StaffLoginScreen()),
      GoRoute(path: AppRoutes.customerLogin, builder: (_, __) => const CustomerLoginScreen()),
      GoRoute(path: AppRoutes.staffDashboard, builder: (_, __) => const StaffDashboardScreen()),
      GoRoute(path: AppRoutes.customerDashboard, builder: (_, __) => const CustomerDashboardScreen()),
    ],
  );
});

class GoRouterRefreshStream extends ChangeNotifier {
  GoRouterRefreshStream(Stream<dynamic> stream) {
    _sub = stream.asBroadcastStream().listen((_) => notifyListeners());
  }
  late final StreamSubscription<dynamic> _sub;

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}

