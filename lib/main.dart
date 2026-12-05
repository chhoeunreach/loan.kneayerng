import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'core/cache/loan_photo_cache.dart';
import 'core/config/app_config.dart';
import 'core/constants/storage_keys.dart';
import 'core/network/auth_event_bus.dart';
import 'core/network/auth_interceptor.dart';
import 'core/network/dio_client.dart';
import 'core/network/realtime_socket_service.dart';
import 'core/routing/app_router.dart';
import 'core/services/device_identity_service.dart';
import 'core/services/firebase_chat_service.dart';
import 'core/storage/secure_storage_service.dart';
import 'features/auth/data/auth_repository.dart';
import 'features/auth/data/auth_service.dart';
import 'features/customer/data/repositories/customer_repository.dart';
import 'features/customer/data/repositories/loan_repository.dart';
import 'features/customer/data/repositories/payment_repository.dart';
import 'features/chat/data/chat_repository.dart';
import 'features/feed/data/feed_repository.dart';
import 'features/location/data/location_request_repository.dart';
import 'features/notifications/data/notification_repository.dart';
import 'features/staff/data/staff_loan_repository.dart';
import 'providers/app_control_provider.dart';
import 'providers/auth_provider.dart';
import 'providers/chat_provider.dart';
import 'providers/customer_providers.dart';
import 'providers/feed_provider.dart';
import 'providers/locale_provider.dart';
import 'providers/location_request_provider.dart';
import 'providers/notification_provider.dart';
import 'providers/server_provider.dart';
import 'providers/staff_providers.dart';
import 'repositories/staff_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Hive.initFlutter();
  await LoanPhotoCache.init();

  final firebaseChat = FirebaseChatService();
  await firebaseChat.initialize();

  runApp(_Bootstrap(firebaseChat: firebaseChat));
}

class _Bootstrap extends StatelessWidget {
  const _Bootstrap({required this.firebaseChat});

  final FirebaseChatService firebaseChat;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<AppConfig>(create: (_) => AppConfig.fromEnvironment()),
        Provider<SecureStorageService>(create: (_) => SecureStorageService()),
        ProxyProvider<SecureStorageService, DeviceIdentityService>(
          update: (_, storage, prev) =>
              prev ?? DeviceIdentityService(storage: storage),
        ),
        Provider<AuthEventBus>(create: (_) => AuthEventBus()),
        Provider<FirebaseChatService>.value(value: firebaseChat),
        Provider<RealtimeSocketService>(
          create: (_) => RealtimeSocketService(),
          dispose: (_, socket) => socket.dispose(),
        ),
        ChangeNotifierProvider<ServerProvider>(
          create: (context) => ServerProvider(
            config: context.read<AppConfig>(),
            storage: context.read<SecureStorageService>(),
          )..init(),
        ),
        ProxyProvider5<ServerProvider, SecureStorageService, AuthEventBus,
            DeviceIdentityService, AppConfig, DioClient>(
          update: (_, server, storage, authEvents, deviceIdentity, config, __) {
            final interceptor = AuthInterceptor(
              readToken: () async => await storage.read(key: StorageKeys.token),
              readUserType: () async =>
                  await storage.read(key: StorageKeys.userType),
              readDeviceId: () => deviceIdentity.getDeviceId(),
              appVersion: config.appVersion,
              platform: deviceIdentity.platformName(),
              onUnauthorized: () async =>
                  await authEvents.onUnauthorized?.call(),
            );
            return DioClient(
              config: AppConfig(
                baseUrl: server.baseUrl,
                appVersion: config.appVersion,
              ),
              interceptors: [interceptor],
            );
          },
        ),
        ChangeNotifierProxyProvider2<DioClient, AppConfig, AppControlProvider>(
          create: (context) => AppControlProvider(
            dioClient: context.read<DioClient>(),
            config: context.read<AppConfig>(),
          )..checkAppControl(force: true),
          update: (_, dio, __, prev) =>
              (prev ??
                    AppControlProvider(
                      dioClient: dio,
                      config: AppConfig.fromEnvironment(),
                    ))
                ..updateClient(dio),
        ),
        ProxyProvider<DioClient, AuthService>(
          update: (_, dio, __) => AuthService(dio),
        ),
        ProxyProvider5<AuthService, DioClient, SecureStorageService,
            DeviceIdentityService, AppConfig, AuthRepository>(
          update: (_, service, dio, storage, deviceIdentity, config, __) =>
              AuthRepository(
            service: service,
            authedClient: dio,
            storage: storage,
            deviceIdentity: deviceIdentity,
            appConfig: config,
          ),
        ),
        ProxyProvider<DioClient, CustomerRepository>(
          update: (_, dio, __) => CustomerRepository(dio),
        ),
        ProxyProvider<DioClient, LoanRepository>(
          update: (_, dio, __) => LoanRepository(dio),
        ),
        ProxyProvider<DioClient, PaymentRepository>(
          update: (_, dio, __) => PaymentRepository(dio),
        ),
        ProxyProvider<DioClient, StaffRepository>(
          update: (_, dio, __) => StaffRepository(dio),
        ),
        ProxyProvider<DioClient, StaffLoanRepository>(
          update: (_, dio, __) => StaffLoanRepository(dio),
        ),
        ProxyProvider<DioClient, ChatRepository>(
          update: (_, dio, __) => ChatRepository(dio),
        ),
        ProxyProvider<DioClient, NotificationRepository>(
          update: (_, dio, __) => NotificationRepository(dio),
        ),
        ProxyProvider<DioClient, LocationRequestRepository>(
          update: (_, dio, __) => LocationRequestRepository(dio),
        ),
        ProxyProvider<DioClient, FeedRepository>(
          update: (_, dio, __) => FeedRepository(dio),
        ),
        ChangeNotifierProvider<LocaleProvider>(
          create: (context) => LocaleProvider(
            storage: context.read<SecureStorageService>(),
          )..init(),
        ),
        ChangeNotifierProxyProvider2<AuthRepository, SecureStorageService,
            AuthProvider>(
          create: (context) => AuthProvider(
            repository: context.read<AuthRepository>(),
            authEvents: context.read<AuthEventBus>(),
          )..init(),
          update: (context, repo, storage, auth) {
            auth ??= AuthProvider(
                repository: repo, authEvents: context.read<AuthEventBus>());
            auth.updateRepository(repo);
            return auth;
          },
        ),
        ChangeNotifierProxyProvider<CustomerRepository,
            CustomerProfileProvider>(
          create: (context) =>
              CustomerProfileProvider(context.read<CustomerRepository>())
                ..refresh(),
          update: (_, repo, prev) => prev ?? CustomerProfileProvider(repo),
        ),
        ChangeNotifierProxyProvider<CustomerRepository,
            CustomerDashboardProvider>(
          create: (context) =>
              CustomerDashboardProvider(context.read<CustomerRepository>())
                ..refresh(),
          update: (_, repo, prev) => prev ?? CustomerDashboardProvider(repo),
        ),
        ChangeNotifierProxyProvider<LoanRepository, CustomerLoansProvider>(
          create: (context) =>
              CustomerLoansProvider(context.read<LoanRepository>())..refresh(),
          update: (_, repo, prev) => prev ?? CustomerLoansProvider(repo),
        ),
        ChangeNotifierProxyProvider<LoanRepository, LoanDetailProvider>(
          create: (context) =>
              LoanDetailProvider(context.read<LoanRepository>()),
          update: (_, repo, prev) => prev ?? LoanDetailProvider(repo),
        ),
        ChangeNotifierProxyProvider<PaymentRepository, RecentPaymentsProvider>(
          create: (context) =>
              RecentPaymentsProvider(context.read<PaymentRepository>())
                ..refresh(),
          update: (_, repo, prev) => prev ?? RecentPaymentsProvider(repo),
        ),
        ChangeNotifierProxyProvider<StaffRepository, StaffDashboardProvider>(
          create: (context) =>
              StaffDashboardProvider(context.read<StaffRepository>())
                ..refresh(),
          update: (_, repo, prev) => prev ?? StaffDashboardProvider(repo),
        ),
        ChangeNotifierProxyProvider<StaffRepository, StaffCustomersProvider>(
          create: (context) =>
              StaffCustomersProvider(context.read<StaffRepository>())
                ..refresh(),
          update: (_, repo, prev) => prev ?? StaffCustomersProvider(repo),
        ),
        ChangeNotifierProxyProvider<StaffRepository,
            StaffLateCustomersProvider>(
          create: (context) =>
              StaffLateCustomersProvider(context.read<StaffRepository>())
                ..refresh(),
          update: (_, repo, prev) => prev ?? StaffLateCustomersProvider(repo),
        ),
        ChangeNotifierProxyProvider4<ChatRepository, RealtimeSocketService,
            FirebaseChatService, AuthProvider, ChatProvider>(
          create: (context) => ChatProvider(
            context.read<ChatRepository>(),
            firebaseChat: context.read<FirebaseChatService>(),
          ),
          update: (context, repo, socket, firebase, auth, prev) {
            final provider = prev ?? ChatProvider(repo, firebaseChat: firebase);
            provider.attachFirebaseChat(firebase);
            final session = auth.session;
            if (session != null) {
              provider.attachRealtimeSocket(
                socket,
                baseUrl: context.read<ServerProvider>().baseUrl,
                token: session.token,
              );
              final deviceIdentity = context.read<DeviceIdentityService>();
              firebase.syncDeviceToken(
                sessionKey: '${auth.actorType}:${session.user.id}',
                registerToken: (token, platform) async => context
                    .read<NotificationRepository>()
                    .registerDeviceToken(
                      isCustomer: session.isCustomer,
                      fcmToken: token,
                      deviceId: await deviceIdentity.getDeviceId(),
                      platform: platform,
                    ),
              );
            } else {
              firebase.clearSessionSync();
            }
            return provider;
          },
        ),
        ChangeNotifierProxyProvider2<NotificationRepository, AuthProvider,
            NotificationProvider>(
          create: (context) =>
              NotificationProvider(context.read<NotificationRepository>()),
          update: (_, repo, auth, prev) {
            final provider = (prev ?? NotificationProvider(repo))
              ..updateRepository(repo);
            provider.syncAuthSession(
              authKey: auth.isAuthenticated
                  ? '${auth.actorType}:${auth.session?.user.id ?? 0}'
                  : null,
              isCustomer: auth.session?.isCustomer ?? true,
            );
            firebaseChat.setForegroundMessageHandler((msg) {
              final title = msg.notification?.title ??
                  (msg.data['title']?.toString() ?? '');
              final body = msg.notification?.body ??
                  (msg.data['body']?.toString() ?? '');
              final event = (msg.data['event'] ?? '').toString().toLowerCase();
              if (event == 'device_terminated' || event == 'device_rejected') {
                auth.verifyDeviceSession();
              }
              provider.ingestForegroundPush(
                title: title,
                body: body,
                data: msg.data,
              );
            });
            return provider;
          },
        ),
        ChangeNotifierProxyProvider<LocationRequestRepository,
            LocationRequestProvider>(
          create: (context) => LocationRequestProvider(
              context.read<LocationRequestRepository>()),
          update: (_, repo, prev) => prev ?? LocationRequestProvider(repo),
        ),
        ChangeNotifierProxyProvider3<FeedRepository, AuthProvider,
            ServerProvider, FeedProvider>(
          create: (context) => FeedProvider(context.read<FeedRepository>()),
          update: (_, repo, auth, server, prev) {
            final provider = (prev ?? FeedProvider(repo))
              ..updateRepository(repo, baseUrl: server.baseUrl);
            provider.syncAuthSession(
              authKey: auth.isAuthenticated
                  ? '${auth.actorType}:${auth.session?.user.id ?? 0}'
                  : null,
            );
            return provider;
          },
        ),
        Provider<GoRouter>(
          create: (context) {
            final auth = context.read<AuthProvider>();
            final router = createRouter(
              auth,
              feed: context.read<FeedProvider>(),
            );
            firebaseChat.setNotificationTapHandler((threadId) {
              final session = auth.session;
              if (session == null) return;
              final route = session.isCustomer
                  ? AppRoutes.customerChatDetail
                  : AppRoutes.staffChatDetail;
              router.push(route.replaceAll(':id', threadId.toString()));
            });
            return router;
          },
          dispose: (_, router) {
            firebaseChat.setNotificationTapHandler(null);
            router.dispose();
          },
        ),
      ],
      child: const KneaYerngLoanApp(),
    );
  }
}
