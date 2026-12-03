import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:provider/provider.dart';
import 'package:knea_yerng_loan/core/cache/loan_photo_cache.dart';
import 'package:knea_yerng_loan/core/config/app_config.dart';
import 'package:knea_yerng_loan/core/lang/app_localizations.dart';
import 'package:knea_yerng_loan/core/network/auth_event_bus.dart';
import 'package:knea_yerng_loan/core/network/dio_client.dart';
import 'package:knea_yerng_loan/core/routing/app_router.dart';
import 'package:knea_yerng_loan/core/storage/secure_storage_service.dart';
import 'package:knea_yerng_loan/features/auth/data/auth_repository.dart';
import 'package:knea_yerng_loan/features/auth/data/auth_service.dart';
import 'package:knea_yerng_loan/features/auth/models/auth_response_model.dart';
import 'package:knea_yerng_loan/features/auth/models/auth_session.dart';
import 'package:knea_yerng_loan/features/auth/models/branch_location_model.dart';
import 'package:knea_yerng_loan/features/auth/models/user_model.dart';
import 'package:knea_yerng_loan/features/customer/domain/models/loan_model.dart';
import 'package:knea_yerng_loan/features/customer/domain/models/payment_submission_model.dart';
import 'package:knea_yerng_loan/features/feed/data/feed_repository.dart';
import 'package:knea_yerng_loan/features/feed/data/local_playlist_repository.dart';
import 'package:knea_yerng_loan/features/feed/domain/models/feed_post_model.dart';
import 'package:knea_yerng_loan/features/feed/domain/models/social_playlist_model.dart';
import 'package:knea_yerng_loan/features/feed/presentation/widgets/social_auth_gate.dart';
import 'package:knea_yerng_loan/features/location/domain/models/location_request_model.dart';
import 'package:knea_yerng_loan/features/notifications/domain/models/loan_notification_model.dart';
import 'package:knea_yerng_loan/providers/auth_provider.dart';
import 'package:knea_yerng_loan/providers/feed_provider.dart';
import 'package:knea_yerng_loan/providers/locale_provider.dart';

void main() {
  group('AuthSession & POS 6.12 permissions/branches', () {
    test('owner role grants all permissions across branches', () {
      final session = AuthSession(
        token: 'tok',
        userType: 'staff',
        user: UserModel(id: 1, name: 'Owner'),
        roles: const ['Admin#1'],
        permissions: const ['loan.chat.view'],
        locations: const [
          BranchLocationModel(id: 10, name: 'Main Branch', code: 'BL001'),
          BranchLocationModel(id: 11, name: 'Branch 2', code: 'BL002'),
        ],
        businessId: 1,
      );

      expect(session.isOwnerOrAdmin, isTrue);
      expect(session.hasPermission('loan.location.request'), isTrue);
      expect(session.hasPermission('loan.payment.approve_proof'), isTrue);
    });

    test('branch staff is strictly checked against granted permissions', () {
      final session = AuthSession(
        token: 'tok',
        userType: 'staff',
        user: UserModel(id: 2, name: 'Cashier'),
        roles: const ['Cashier#1'],
        permissions: const ['loan.chat.view', 'loan.chat.reply'],
        locations: const [
          BranchLocationModel(id: 10, name: 'Main Branch'),
        ],
        businessId: 1,
        selectedLocationId: 10,
      );

      expect(session.isOwnerOrAdmin, isFalse);
      expect(session.hasPermission('loan.chat.view'), isTrue);
      expect(session.hasPermission('loan.location.request'), isFalse);
      expect(
        session.hasAnyPermission(
            const ['loan.payment.approve_proof', 'loan.chat.reply']),
        isTrue,
      );
    });

    test('AuthResponseModel parses roles, locations, and business_id', () {
      final res = AuthResponseModel.fromJson(
        {
          'success': true,
          'message': 'OK',
          'data': {
            'token': 'abc',
            'business_id': 5,
            'roles': ['Branch Manager'],
            'permissions': ['loan.view', 'loan.chat.view'],
            'locations': [
              {'id': 3, 'name': 'Phnom Penh', 'code': 'PP01'},
            ],
            'user': {'id': 9, 'name': 'Dara'},
          },
        },
        userType: 'staff',
      );

      expect(res.businessId, 5);
      expect(res.roles, ['Branch Manager']);
      expect(res.locations.single.id, 3);
      expect(res.locations.single.name, 'Phnom Penh');
      expect(res.profile?.name, 'Dara');
    });
  });

  group('PaymentSubmissionModel', () {
    test('parses KHQR and paid status accurately', () {
      final sub = PaymentSubmissionModel.fromJson({
        'id': 4,
        'loan_id': 12,
        'schedule_id': 33,
        'customer_id': 7,
        'location_id': 2,
        'reference_no': 'KHQR-20261127-ABC123',
        'payment_method': 'khqr',
        'amount': 125.5,
        'currency': 'USD',
        'qr_string': '000201...',
        'status': 'paid',
      });

      expect(sub.isPaid, isTrue);
      expect(sub.amount, 125.5);
      expect(sub.referenceNo, 'KHQR-20261127-ABC123');
    });
  });

  group('LocationRequestModel & LoanNotificationModel', () {
    test('parses live location request and latest GPS point', () {
      final req = LocationRequestModel.fromJson({
        'id': 8,
        'customer_id': 15,
        'requested_by_staff_id': 3,
        'mode': 'live',
        'duration_minutes': 30,
        'reason': 'Verify address',
        'status': 'approved',
        'expires_at': '2026-11-27 16:00:00',
        'points': [
          {
            'id': 99,
            'latitude': 11.5564,
            'longitude': 104.9282,
            'accuracy': 8.5,
            'recorded_at': '2026-11-27 15:40:00',
          }
        ],
      });

      expect(req.isLiveActive, isTrue);
      expect(req.isPending, isFalse);
      expect(req.latestPoint?.latitude, closeTo(11.5564, 0.0001));
    });

    test('notification copyWith marks notification as read', () {
      final notif = LoanNotificationModel.fromJson({
        'id': 1,
        'category': 'chat',
        'title': 'New Reply',
        'body': 'Hello',
        'data': {'thread_id': 42},
        'is_read': false,
        'created_at': '2026-11-27 15:00:00',
      });

      expect(notif.isRead, isFalse);
      expect(notif.copyWith(isRead: true).isRead, isTrue);
      expect(notif.data['thread_id'], 42);
    });
  });

  group('AppConfig & image URL resolution', () {
    test('uses https://pos.kytech.info as default server URL', () {
      final config = AppConfig.fromEnvironment();
      expect(config.baseUrl, 'https://pos.kytech.info');
      expect(config.apiBaseUrl, 'https://pos.kytech.info/api/loan-management');
    });

    test('rewrites legacy and local hosts and detects image extensions', () {
      final client = DioClient(
        config: const AppConfig(baseUrl: 'https://pos.kytech.info'),
      );
      expect(
        client.resolvePublicUrl('https://pos.kneayerng.com/storage/a.jpg'),
        'https://pos.kytech.info/storage/a.jpg',
      );
      expect(
        client.resolvePublicUrl('storage\\loans\\id_front.png'),
        'https://pos.kytech.info/storage/loans/id_front.png',
      );

      final file = LoanFileModel.fromJson({
        'id': 1,
        'category': 'id_front',
        'type': 'id_front',
        'url': 'https://pos.kytech.info/storage/loans/id_front.jpg?v=1',
      });
      expect(file.isImage, isTrue);

      final item = LoanItemModel.fromJson({
        'product_name': 'iPhone 15',
        'price': 900,
        'photo_url': 'https://pos.kytech.info/storage/products/iphone.png',
      });
      expect(item.photoUrl,
          'https://pos.kytech.info/storage/products/iphone.png');

      final loan = LoanModel.fromJson({
        'loan_summary': {
          'id': 55,
          'loan_number': 'LN-0055',
          'customer_photo_url': 'https://pos.kytech.info/storage/summary.jpg',
        },
        'customer_photo_url': '',
        'customer': {'photo': 'null'},
        'files': [
          {
            'id': 1,
            'category': 'customer_photo',
            'url': 'https://pos.kytech.info/storage/loans/profile_55.jpg',
          }
        ],
      });
      expect(loan.customerPhotoUrl,
          'https://pos.kytech.info/storage/loans/profile_55.jpg');

      LoanPhotoCache.clear();
      LoanPhotoCache.store(
        loanId: 55,
        customerId: 77,
        url: loan.customerPhotoUrl,
      );
      expect(
        LoanPhotoCache.lookup(loanId: 55),
        'https://pos.kytech.info/storage/loans/profile_55.jpg',
      );
      expect(
        LoanPhotoCache.lookup(loanId: 99, customerId: 77),
        'https://pos.kytech.info/storage/loans/profile_55.jpg',
      );
      final hydrated = loan.copyWith(customerPhotoUrl: '');
      expect(hydrated.customerPhotoUrl, '');
    });
  });

  group('Phase 5: Public News Feed & Conditional Routing', () {
    test('routes guests to public /feed and logged-in customers to dashboard', () {
      expect(
        resolveAppRedirect(
          initializing: false,
          session: null,
          matchedLocation: AppRoutes.splash,
        ),
        AppRoutes.publicFeed,
      );
      expect(
        resolveAppRedirect(
          initializing: false,
          session: null,
          matchedLocation: AppRoutes.publicFeed,
        ),
        isNull,
      );
      expect(
        resolveAppRedirect(
          initializing: false,
          session: null,
          matchedLocation: AppRoutes.customerHome,
        ),
        AppRoutes.customerLogin,
      );

      final customerSession = AuthSession(
        token: 'tok',
        userType: 'customer',
        user: UserModel(id: 5, name: 'Sokha'),
      );
      expect(
        resolveAppRedirect(
          initializing: false,
          session: customerSession,
          matchedLocation: AppRoutes.splash,
        ),
        AppRoutes.customerHome,
      );
      expect(
        resolveAppRedirect(
          initializing: false,
          session: customerSession,
          matchedLocation: AppRoutes.publicFeed,
        ),
        isNull,
      );
    });

    test('FeedPostModel parses reactions, media, and installment info', () {
      final post = FeedPostModel.fromJson({
        'id': 10,
        'uuid': 'abc-123',
        'author_type': 'staff',
        'author_id': 2,
        'author_name': 'KNEAYERNG PP',
        'post_type': 'product_promo',
        'title': 'iPhone 16 Pro Max',
        'content': '0% down payment',
        'price': 1199,
        'currency': 'USD',
        'estimated_monthly_payment': 65,
        'media_urls': ['https://cdn.kytech.info/feed/1.jpg'],
        'is_liked': true,
        'my_reaction': 'love',
        'likes_count': 42,
      });

      expect(post.displayImageUrls, ['https://cdn.kytech.info/feed/1.jpg']);
      expect(post.estimatedMonthlyPayment, 65);
      expect(post.myReaction, 'love');
      expect(
        post.copyWith(myReaction: 'like', likesCount: 43).likesCount,
        43,
      );
    });

    test('DioClient resolves Social module feed endpoints outside /api/loan-management', () {
      final client = DioClient(config: AppConfig.fromEnvironment());
      expect(
        client.resolvePublicUrl('/api/social/public/feed'),
        'https://pos.kytech.info/api/social/public/feed',
      );
      expect(
        client.resolvePublicUrl('/api/social/health'),
        'https://pos.kytech.info/api/social/health',
      );
    });

    test('LocaleProvider defaults to Khmer and toggles to English cleanly', () async {
      final provider = LocaleProvider();
      expect(provider.locale, AppLocale.km);
      expect(provider.isKhmer, isTrue);

      await provider.toggleLanguage();
      expect(provider.locale, AppLocale.en);
      expect(provider.isKhmer, isFalse);

      await provider.setLocale(AppLocale.km);
      expect(provider.locale, AppLocale.km);
    });

    test('AppLocalizations returns Khmer & English Auth Gate copy', () {
      final km = AppLocalizations(AppLocale.km);
      final en = AppLocalizations(AppLocale.en);

      expect(km.t('authGateTitle'), 'ចូលគណនីដើម្បីបន្ត');
      expect(km.t('login'), 'ចូលគណនី');
      expect(km.t('createAccount'), 'បង្កើតគណនីថ្មី');
      expect(km.t('continueBrowsing'), 'បន្តមើល');

      expect(en.t('authGateTitle'), 'Login to Continue');
      expect(en.t('login'), 'Login');
      expect(en.t('createAccount'), 'Create Account');
      expect(en.t('continueBrowsing'), 'Continue Browsing');
    });

    test('resolveAppRedirect permits guest access to customerRegister and publicFeed', () {
      expect(
        resolveAppRedirect(
          initializing: false,
          session: null,
          matchedLocation: AppRoutes.customerRegister,
        ),
        isNull,
      );
      expect(
        resolveAppRedirect(
          initializing: false,
          session: null,
          matchedLocation: AppRoutes.publicFeed,
        ),
        isNull,
      );
      final staffSession = AuthSession(
        token: 'staff-tok',
        userType: 'staff',
        user: UserModel(id: 1, name: 'Admin'),
      );
      expect(
        resolveAppRedirect(
          initializing: false,
          session: staffSession,
          matchedLocation: AppRoutes.publicFeed,
        ),
        isNull,
      );
    });

    testWidgets('SocialAuthGate shows Khmer modal to guests without running protected action',
        (tester) async {
      final dio = DioClient(config: AppConfig.fromEnvironment());
      final repo = AuthRepository(
        service: AuthService(dio),
        authedClient: dio,
        storage: SecureStorageService(),
      );
      final auth = AuthProvider(
        repository: repo,
        authEvents: AuthEventBus(),
      );
      var protectedExecuted = false;

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>.value(value: auth),
            ChangeNotifierProvider<LocaleProvider>(
              create: (_) => LocaleProvider(),
            ),
          ],
          child: MaterialApp(
            locale: AppLocale.km,
            supportedLocales: const [AppLocale.km, AppLocale.en],
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () {
                    SocialAuthGate.guard(
                      context,
                      actionLabel: 'ចូលចិត្ត',
                      onAuthorized: () {
                        protectedExecuted = true;
                      },
                    );
                  },
                  child: const Text('Like'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      await tester.tap(find.text('Like'));
      await tester.pumpAndSettle();

      expect(protectedExecuted, isFalse);
      expect(find.text('ចូលគណនីដើម្បីបន្ត'), findsOneWidget);
      expect(find.text('ចូលគណនី'), findsOneWidget);
      expect(find.text('បង្កើតគណនីថ្មី'), findsOneWidget);
      expect(find.text('បន្តមើល'), findsOneWidget);

      await tester.tap(find.text('បន្តមើល'));
      await tester.pumpAndSettle();
      expect(protectedExecuted, isFalse);
      expect(find.text('ចូលគណនីដើម្បីបន្ត'), findsNothing);
    });

    test('Pending customer posts stay private on logout and expose status helpers', () {
      final dio = DioClient(config: AppConfig.fromEnvironment());
      final feed = FeedProvider(FeedRepository(dio));

      final pendingPost = FeedPostModel.fromJson({
        'id': 91,
        'uuid': 'u-91',
        'author_type': 'customer',
        'author_id': 7,
        'author_name': 'Sokha',
        'post_type': 'photo',
        'title': 'My Pending Question',
        'status': 'pending',
      });
      final publishedPost = FeedPostModel.fromJson({
        'id': 90,
        'uuid': 'u-90',
        'author_type': 'staff',
        'author_id': 1,
        'author_name': 'Shop',
        'post_type': 'product_promo',
        'title': 'Promo',
        'status': 'published',
      });

      expect(pendingPost.isPending, isTrue);
      expect(pendingPost.isPublished, isFalse);
      expect(publishedPost.isPublished, isTrue);

      feed.posts = [pendingPost, publishedPost];
      feed.syncAuthSession(authKey: 'customer:7');
      feed.syncAuthSession(authKey: null);

      expect(feed.posts.map((e) => e.id).toList(), [90]);
    });

    test('FeedPostModel extracts installment deposit and monthly term plans', () {
      final post = FeedPostModel.fromJson({
        'id': 200,
        'uuid': 'inst-200',
        'author_type': 'staff',
        'author_id': 1,
        'author_name': 'Shop',
        'post_type': 'installment',
        'title': 'iPhone Duo ZA/A E-SIM2 256G',
        'price': 2659,
        'content':
            'តម្លៃ 2659\$\n\nកក់មុន 1350 \$\n12ខែ បង់ ១ខែ/ 162\$\n6ខែ បង់ ១ខែ / 271\$\n3ខែ បង់ 1ខែ / 489\$',
      });

      expect(post.hasInstallmentPlans, isTrue);
      expect(post.effectiveDownPayment, 1350);
      expect(post.effectiveInstallmentPlans.length, 3);
      expect(post.effectiveInstallmentPlans.first.months, 12);
      expect(post.effectiveInstallmentPlans.first.monthlyPayment, 162);
      expect(post.effectiveInstallmentPlans.last.months, 3);
      expect(post.effectiveInstallmentPlans.last.monthlyPayment, 489);
    });

    test('ResolvedVideoPreview parses YouTube and Facebook URLs and SocialPlaylistModel parses JSON',
        () {
      final yt = ResolvedVideoPreview.tryParseUrl(
          'https://www.youtube.com/watch?v=dQw4w9WgXcQ');
      expect(yt, isNotNull);
      expect(yt!.sourcePlatform, 'youtube');
      expect(yt.externalVideoId, 'dQw4w9WgXcQ');
      expect(yt.thumbnailUrl, 'https://img.youtube.com/vi/dQw4w9WgXcQ/hqdefault.jpg');

      final fb = ResolvedVideoPreview.tryParseUrl(
          'https://www.facebook.com/reel/9876543210');
      expect(fb, isNotNull);
      expect(fb!.sourcePlatform, 'facebook');
      expect(fb.embedUrl, contains('facebook.com/plugins/video.php'));

      final playlist = SocialPlaylistModel.fromJson({
        'id': 5,
        'title': 'iPhone Reviews',
        'items_count': 2,
        'items': [
          {
            'id': 11,
            'playlist_id': 5,
            'source_platform': 'youtube',
            'source_url': 'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
            'embed_url': 'https://www.youtube.com/embed/dQw4w9WgXcQ',
            'external_video_id': 'dQw4w9WgXcQ',
            'title': 'iPhone 16 Pro Review',
          }
        ],
      });
      expect(playlist.title, 'iPhone Reviews');
      expect(playlist.items.single.effectiveThumbnailUrl,
          'https://img.youtube.com/vi/dQw4w9WgXcQ/hqdefault.jpg');
      expect(playlist.effectiveCoverUrl,
          'https://img.youtube.com/vi/dQw4w9WgXcQ/hqdefault.jpg');
    });

    test('LocalPlaylistRepository stores playlists in local Hive storage without server calls',
        () async {
      final tempDir = Directory.systemTemp.createTempSync('hive_playlist_test_');
      try {
        Hive.init(tempDir.path);
        final mockHttp = Dio()
          ..interceptors.add(
            InterceptorsWrapper(
              onRequest: (options, handler) => handler.resolve(
                Response<dynamic>(
                  requestOptions: options,
                  statusCode: 200,
                  data: {
                    'title': 'iPhone 16 Pro Review',
                    'thumbnail_url':
                        'https://img.youtube.com/vi/dQw4w9WgXcQ/hqdefault.jpg',
                  },
                ),
              ),
            ),
          );

        final localRepo = LocalPlaylistRepository(externalHttp: mockHttp);
        final dio = DioClient(config: AppConfig.fromEnvironment());
        final feed = FeedProvider(FeedRepository(dio), playlistRepo: localRepo);

        final created = await feed.createPlaylist(
          title: 'Phone Reviews',
          description: 'Local saved clips',
          sourceUrl: 'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
          ownerName: 'My Device',
        );
        expect(created.ownerType, 'local');
        expect(created.items.length, 1);
        expect(created.items.first.title, 'iPhone 16 Pro Review');

        final addedItem = await feed.addVideoToPlaylist(
          created.id,
          sourceUrl: 'https://www.facebook.com/reel/9876543210',
          title: 'Facebook Promo Reel',
        );
        expect(addedItem.sourcePlatform, 'facebook');
        expect(feed.playlists.single.items.length, 2);

        final detail = await feed.getPlaylistDetail(created.id);
        expect(detail.viewsCount, 1);
        expect(feed.playlists.single.viewsCount, 1);

        // Reload in a fresh FeedProvider to verify Hive persistence
        final reloadedFeed = FeedProvider(
          FeedRepository(dio),
          playlistRepo: LocalPlaylistRepository(externalHttp: mockHttp),
        );
        await reloadedFeed.loadPlaylists();
        expect(reloadedFeed.playlists.length, 1);
        expect(reloadedFeed.playlists.single.title, 'Phone Reviews');
        expect(reloadedFeed.playlists.single.items.length, 2);

        await reloadedFeed.removeVideoFromPlaylist(
          created.id,
          reloadedFeed.playlists.single.items.first.id,
        );
        expect(reloadedFeed.playlists.single.items.length, 1);

        await reloadedFeed.deletePlaylist(created.id);
        expect(reloadedFeed.playlists, isEmpty);
      } finally {
        await Hive.close();
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      }
    });
  });
}
