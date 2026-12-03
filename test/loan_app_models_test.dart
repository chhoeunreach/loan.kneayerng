import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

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
import 'package:knea_yerng_loan/core/services/firebase_chat_service.dart';
import 'package:knea_yerng_loan/core/storage/secure_storage_service.dart';
import 'package:knea_yerng_loan/core/utils/feed_image_compressor.dart';
import 'package:knea_yerng_loan/features/chat/data/chat_repository.dart';
import 'package:knea_yerng_loan/features/chat/domain/models/chat_channel.dart';
import 'package:knea_yerng_loan/features/auth/data/auth_repository.dart';
import 'package:knea_yerng_loan/features/auth/data/auth_service.dart';
import 'package:knea_yerng_loan/features/auth/models/auth_response_model.dart';
import 'package:knea_yerng_loan/features/auth/models/auth_session.dart';
import 'package:knea_yerng_loan/features/auth/models/branch_location_model.dart';
import 'package:knea_yerng_loan/features/auth/models/user_model.dart';
import 'package:knea_yerng_loan/features/customer/domain/models/loan_model.dart';
import 'package:knea_yerng_loan/features/customer/domain/models/payment_submission_model.dart';
import 'package:knea_yerng_loan/features/feed/data/feed_media_cache_service.dart';
import 'package:knea_yerng_loan/features/feed/data/feed_repository.dart';
import 'package:knea_yerng_loan/features/feed/data/local_offline_video_server.dart';
import 'package:knea_yerng_loan/features/feed/data/local_playlist_repository.dart';
import 'package:knea_yerng_loan/features/feed/domain/models/feed_post_model.dart';
import 'package:knea_yerng_loan/features/feed/domain/models/social_playlist_model.dart';
import 'package:knea_yerng_loan/features/feed/presentation/screens/web_downloader_screen.dart';
import 'package:knea_yerng_loan/features/feed/presentation/widgets/social_auth_gate.dart';
import 'package:knea_yerng_loan/features/location/domain/models/location_request_model.dart';
import 'package:knea_yerng_loan/features/notifications/domain/models/loan_notification_model.dart';
import 'package:knea_yerng_loan/providers/auth_provider.dart';
import 'package:knea_yerng_loan/providers/chat_provider.dart';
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

    test('Public /playlists route requires no login and quickSaveVideoLink downloads MP4 locally',
        () async {
      final guestRedirect = resolveAppRedirect(
        initializing: false,
        session: null,
        matchedLocation: AppRoutes.publicPlaylists,
      );
      expect(guestRedirect, isNull);

      final direct = ResolvedVideoPreview.tryParseUrl(
          'https://cdn.example.com/promo/iphone.mp4');
      expect(direct, isNotNull);
      expect(direct!.sourcePlatform, 'direct');

      final tempDir =
          Directory.systemTemp.createTempSync('hive_direct_video_test_');
      final sampleBytes = List<int>.filled(2048, 7);
      final mockDio = Dio()..httpClientAdapter = _FakeVideoHttpAdapter(sampleBytes);
      final galleryCalls = <String>[];

      try {
        Hive.init(tempDir.path);
        final localRepo = LocalPlaylistRepository(
          externalHttp: mockDio,
          downloadDirProvider: () async => tempDir,
          gallerySaver: (path, title) async {
            galleryCalls.add(path);
            return true;
          },
        );
        final feed = FeedProvider(
          FeedRepository(DioClient(config: AppConfig.fromEnvironment())),
          playlistRepo: localRepo,
        );

        final savedPlaylist = await feed.quickSaveVideoLink(
          'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
          defaultPlaylistTitle: 'Saved Videos',
          ownerName: 'Saved on Device',
        );
        expect(savedPlaylist.title, 'Saved Videos');
        expect(savedPlaylist.items.length, 1);

        // Non-.mp4 URL detected as video/mp4 via HTTP HEAD, downloaded locally & saved to Gallery
        final savedDirect = await feed.quickSaveVideoLink(
          'https://cdn.example.com/stream?id=42',
          targetPlaylistId: savedPlaylist.id,
        );
        expect(savedDirect.items.length, 2);
        final dlItem = savedDirect.items.last;
        expect(dlItem.sourcePlatform, 'direct');
        expect(dlItem.hasLocalFile, isTrue);
        expect(dlItem.savedToGallery, isTrue);
        expect(galleryCalls.length, 1);
        expect(dlItem.fileSizeBytes, sampleBytes.length);
        expect(dlItem.formattedFileSize, '2 KB');
        expect(File(dlItem.localFilePath!).existsSync(), isTrue);

        // Removing playlist cleans up local file on disk
        await feed.deletePlaylist(savedPlaylist.id);
        expect(File(dlItem.localFilePath!).existsSync(), isFalse);
      } finally {
        await Hive.close();
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      }
    });

    test('importLocalVideoFile stores offline copy and LocalOfflineVideoServer supports byte-range requests',
        () async {
      final tempDir =
          Directory.systemTemp.createTempSync('offline_video_srv_test_');
      final server = LocalOfflineVideoServer();
      try {
        Hive.init(tempDir.path);
        final sourceFile = File('${tempDir.path}/sample_clip.mp4');
        final bytes = List<int>.generate(2048, (i) => i % 256);
        await sourceFile.writeAsBytes(bytes);

        final localRepo = LocalPlaylistRepository(
          downloadDirProvider: () async => tempDir,
          gallerySaver: (_, __) async => true,
        );
        final feed = FeedProvider(
          FeedRepository(DioClient(config: AppConfig.fromEnvironment())),
          playlistRepo: localRepo,
        );

        final playlist = await feed.importLocalVideoFile(
          sourceFile.path,
          title: 'My Offline Clip',
          defaultPlaylistTitle: 'Offline Library',
        );
        expect(playlist.title, 'Offline Library');
        final item = playlist.items.single;
        expect(item.hasLocalFile, isTrue);
        expect(item.savedToGallery, isTrue);
        expect(item.fileSizeBytes, bytes.length);

        final streamUrl = await server.urlForFile(item.localFilePath!);
        expect(streamUrl, isNotNull);
        final uri = Uri.parse(streamUrl!);
        final socket = await Socket.connect(uri.host, uri.port);
        socket.write(
          'GET ${uri.path}?${uri.query} HTTP/1.1\r\n'
          'Host: ${uri.host}:${uri.port}\r\n'
          'Range: bytes=0-9\r\n'
          'Connection: close\r\n\r\n',
        );
        await socket.flush();
        final responseBytes = await socket.fold<List<int>>(
          <int>[],
          (prev, chunk) => prev..addAll(chunk),
        );
        await socket.close();

        final rawText = latin1.decode(responseBytes);
        final splitIdx = rawText.indexOf('\r\n\r\n');
        expect(splitIdx, greaterThan(0));
        final headerText = rawText.substring(0, splitIdx);
        expect(headerText, contains('206 Partial Content'));
        expect(headerText.toLowerCase(), contains('content-range: bytes 0-9/2048'));
        final bodySlice = responseBytes.sublist(splitIdx + 4);
        expect(bodySlice, bytes.sublist(0, 10));
      } finally {
        await server.close();
        await Hive.close();
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      }
    });

    test('FeedPostModel detects shop video URLs and saves offline with custom title',
        () async {
      final post = FeedPostModel.fromJson({
        'id': 310,
        'uuid': 'vid-310',
        'author_type': 'staff',
        'author_id': 1,
        'author_name': 'KneaYerng Shop',
        'post_type': 'video',
        'title': 'iPhone 16 Pro Unboxing',
        'media_urls': ['https://cdn.example.com/shop/unboxing.mp4?v=1'],
      });
      expect(post.hasVideo, isTrue);
      expect(
        post.primaryVideoUrl,
        'https://cdn.example.com/shop/unboxing.mp4?v=1',
      );
      expect(post.displayImageUrls, isEmpty);

      final tempDir =
          Directory.systemTemp.createTempSync('shop_video_offline_test_');
      try {
        Hive.init(tempDir.path);
        final sampleBytes = List<int>.filled(1024, 3);
        final mockDio = Dio()
          ..httpClientAdapter = _FakeVideoHttpAdapter(sampleBytes);
        final feed = FeedProvider(
          FeedRepository(DioClient(config: AppConfig.fromEnvironment())),
          playlistRepo: LocalPlaylistRepository(
            externalHttp: mockDio,
            downloadDirProvider: () async => tempDir,
            gallerySaver: (_, __) async => true,
          ),
        );

        final saved = await feed.quickSaveVideoLink(
          post.primaryVideoUrl!,
          videoTitle: post.title,
          defaultPlaylistTitle: 'Saved Videos',
        );
        expect(saved.items.single.title, 'iPhone 16 Pro Unboxing');
        expect(saved.items.single.hasLocalFile, isTrue);
        expect(saved.items.single.savedToGallery, isTrue);
      } finally {
        await Hive.close();
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      }
    });

    test('Admin Panel settings control whether Social Feed and Playlists require login',
        () async {
      // Both public (Admin allows guest browsing)
      expect(
        resolveAppRedirect(
          initializing: false,
          session: null,
          matchedLocation: AppRoutes.splash,
          allowPublicFeed: true,
          allowPublicPlaylists: true,
        ),
        AppRoutes.publicFeed,
      );

      // Admin enables "Require Login" on Social Feed & Playlists -> guests redirect to login
      expect(
        resolveAppRedirect(
          initializing: false,
          session: null,
          matchedLocation: AppRoutes.splash,
          allowPublicFeed: false,
          allowPublicPlaylists: false,
        ),
        AppRoutes.customerLogin,
      );
      expect(
        resolveAppRedirect(
          initializing: false,
          session: null,
          matchedLocation: AppRoutes.publicFeed,
          allowPublicFeed: false,
          allowPublicPlaylists: true,
        ),
        AppRoutes.customerLogin,
      );
      expect(
        resolveAppRedirect(
          initializing: false,
          session: null,
          matchedLocation: AppRoutes.publicPlaylists,
          allowPublicFeed: true,
          allowPublicPlaylists: false,
        ),
        AppRoutes.customerLogin,
      );

      // Independent control: Feed requires login while Playlists remain public
      expect(
        resolveAppRedirect(
          initializing: false,
          session: null,
          matchedLocation: AppRoutes.publicPlaylists,
          allowPublicFeed: false,
          allowPublicPlaylists: true,
        ),
        isNull,
      );

      // FeedProvider syncs live policy from Admin config endpoint & caches in Hive
      final tempDir = Directory.systemTemp.createTempSync('admin_policy_test_');
      try {
        Hive.init(tempDir.path);
        final repo = FeedRepository(
          DioClient(
            config: AppConfig.fromEnvironment(),
            interceptors: [
              InterceptorsWrapper(
                onRequest: (options, handler) => handler.resolve(
                  Response<dynamic>(
                    requestOptions: options,
                    statusCode: 200,
                    data: {
                      'success': true,
                      'data': {
                        'public_feed_enabled': false,
                        'public_playlists_enabled': true,
                        'customer_posting_enabled': true,
                        'customer_installment_posting_enabled': false,
                      },
                    },
                  ),
                ),
              ),
            ],
          ),
        );
        final feed = FeedProvider(repo);
        await feed.refreshAccessPolicy();
        expect(feed.allowPublicFeed, isFalse);
        expect(feed.allowPublicPlaylists, isTrue);

        // Reload cached policy offline
        final offlineRepo = FeedRepository(
          DioClient(config: AppConfig.fromEnvironment()),
        );
        final cached = await offlineRepo.loadCachedAccessPolicy();
        expect(cached, isNotNull);
        expect(cached!.publicFeedEnabled, isFalse);
        expect(cached.publicPlaylistsEnabled, isTrue);
      } finally {
        await Hive.close();
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      }
    });

    test('LocalPlaylistRepository falls back to Range ftyp probe when HEAD returns 405 and propagates download errors',
        () async {
      final tempDir =
          Directory.systemTemp.createTempSync('range_ftyp_probe_test_');
      try {
        Hive.init(tempDir.path);
        // Fake MP4 header starting with size + 'ftyp' at bytes 4..7
        final mp4Bytes = <int>[
          0x00, 0x00, 0x00, 0x18,
          0x66, 0x74, 0x79, 0x70, // 'ftyp'
          0x69, 0x73, 0x6F, 0x6D,
          ...List<int>.filled(500, 1),
        ];

        final rangeProbeDio = Dio()
          ..httpClientAdapter = _RangeFallbackVideoAdapter(mp4Bytes);
        final repo = LocalPlaylistRepository(
          externalHttp: rangeProbeDio,
          downloadDirProvider: () async => tempDir,
          gallerySaver: (_, __) async => true,
        );

        final playlists = await repo.quickSaveLink(
          sourceUrl: 'https://cdn.example.com/signed/download?token=abc',
          defaultPlaylistTitle: 'Range Downloads',
        );
        final item = playlists.single.items.single;
        expect(item.sourcePlatform, 'direct');
        expect(item.hasLocalFile, isTrue);
        expect(item.fileSizeBytes, mp4Bytes.length);

        // Download HTTP 404 propagates instead of silently succeeding without local file
        final failingDio = Dio()
          ..httpClientAdapter = _FailingDownloadVideoAdapter();
        final failingRepo = LocalPlaylistRepository(
          externalHttp: failingDio,
          downloadDirProvider: () async => tempDir,
        );
        expect(
          () => failingRepo.quickSaveLink(
            sourceUrl: 'https://cdn.example.com/missing/video.mp4',
          ),
          throwsA(isA<DioException>()),
        );
      } finally {
        await Hive.close();
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      }
    });

    test('WebDownloader intercepts video URLs and FeedProvider handles 401 auth-gate cleanly',
        () async {
      expect(isDownloadableWebVideoUrl('https://fdown.net/'), isFalse);
      expect(isDownloadableWebVideoUrl('https://fdown.net/download.php'), isFalse);
      expect(
        isDownloadableWebVideoUrl(
            'https://video.fphn5-1.fna.fbcdn.net/v/t42/clip.mp4?_nc_ht=fbcdn&dl=1'),
        isTrue,
      );
      expect(
        isDownloadableWebVideoUrl('https://cdn.example.com/get?mime=video/mp4'),
        isTrue,
      );

      // Ad & popup redirects are blocked while fdown.net & MP4 downloads remain allowed
      expect(isBlockedAdNavigation('https://fdown.net/download.php'), isFalse);
      expect(
        isBlockedAdNavigation(
            'https://video.fphn5-1.fna.fbcdn.net/v/t42/clip.mp4?dl=1'),
        isFalse,
      );
      expect(
        isBlockedAdNavigation('https://doubleclick.net/ad?id=1'),
        isTrue,
      );
      expect(
        isBlockedAdNavigation('https://random-popup-casino.example/offer'),
        isTrue,
      );

      final tempDir =
          Directory.systemTemp.createTempSync('feed_401_guard_test_');
      try {
        Hive.init(tempDir.path);
        final repo = FeedRepository(
          DioClient(
            config: AppConfig.fromEnvironment(),
            interceptors: [
              InterceptorsWrapper(
                onRequest: (options, handler) => handler.reject(
                  DioException(
                    requestOptions: options,
                    type: DioExceptionType.badResponse,
                    response: Response<dynamic>(
                      requestOptions: options,
                      statusCode: 401,
                      data: {
                        'success': false,
                        'message':
                            'Authentication required. Social Feed requires login.',
                      },
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
        final feed = FeedProvider(repo);
        feed.syncAuthSession(authKey: null);
        await feed.refresh();

        expect(feed.allowPublicFeed, isFalse);
        expect(feed.error, isNull);

        // Changing server URL clears stale connection error and updates active URL
        feed.updateRepository(repo, baseUrl: 'http://localhost');
        final switchedRepo = FeedRepository(
          DioClient(
            config: const AppConfig(baseUrl: 'https://pos.kytech.info'),
            interceptors: [
              InterceptorsWrapper(
                onRequest: (options, handler) => handler.resolve(
                  Response<dynamic>(
                    requestOptions: options,
                    statusCode: 200,
                    data: {
                      'success': true,
                      'data': options.path.contains('/public/feed') ? [] : {},
                      'meta': {'has_more': false},
                    },
                  ),
                ),
              ),
            ],
          ),
        );
        feed.error = 'Cannot connect to server';
        feed.updateRepository(switchedRepo, baseUrl: 'https://pos.kytech.info');
        expect(feed.error, isNull);
        expect(feed.currentServerUrl, 'https://pos.kytech.info');
        await Future<void>.delayed(const Duration(milliseconds: 250));
      } finally {
        await Hive.close();
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      }
    });

    test('FeedImageCompressor compresses large images and keeps small files untouched',
        () async {
      final tempDir = Directory.systemTemp.createTempSync('feed_img_compress_');
      try {
        expect(FeedImageCompressor.formatBytes(512), '512 B');
        expect(FeedImageCompressor.formatBytes(2048), '2 KB');
        expect(FeedImageCompressor.formatBytes(1572864), '1.5 MB');
        expect(FeedImageCompressor.isImageFile('/tmp/photo.jpg'), isTrue);
        expect(FeedImageCompressor.isImageFile('/tmp/video.mp4'), isFalse);

        final smallFile = File('${tempDir.path}/small.jpg')
          ..writeAsBytesSync(List<int>.filled(4096, 1));
        final smallResult = await FeedImageCompressor.compress(
          smallFile,
          tempDirProvider: () async => tempDir,
        );
        expect(smallResult.file.path, smallFile.path);
        expect(smallResult.wasReduced, isFalse);

        final largeFile = File('${tempDir.path}/large.jpg')
          ..writeAsBytesSync(List<int>.filled(180 * 1024, 7));
        final largeResult = await FeedImageCompressor.compress(
          largeFile,
          tempDirProvider: () async => tempDir,
          compressorOverride: (bytes) async =>
              Uint8List.fromList(List<int>.filled(32 * 1024, 2)),
        );
        expect(largeResult.wasReduced, isTrue);
        expect(largeResult.originalBytes, 180 * 1024);
        expect(largeResult.compressedBytes, 32 * 1024);
        expect(largeResult.sizeComparisonText, '180 KB -> 32 KB');
        expect(largeResult.file.existsSync(), isTrue);
      } finally {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      }
    });

    test('FeedProvider.createCustomerPost tracks upload stages and prepends created post',
        () async {
      final dioClient = DioClient(
        config: const AppConfig(baseUrl: 'https://pos.kytech.info'),
        interceptors: [
          InterceptorsWrapper(
            onRequest: (options, handler) {
              if (options.path.endsWith('/posts/presign-upload')) {
                return handler.resolve(
                  Response<dynamic>(
                    requestOptions: options,
                    statusCode: 200,
                    data: {'success': false},
                  ),
                );
              }
              if (options.path.endsWith('/posts')) {
                options.onSendProgress?.call(50, 100);
                options.onSendProgress?.call(100, 100);
                return handler.resolve(
                  Response<dynamic>(
                    requestOptions: options,
                    statusCode: 200,
                    data: {
                      'success': true,
                      'data': {
                        'id': 901,
                        'title': 'iPhone 16 Pro Max',
                        'content': 'Like new',
                        'author_name': 'Sokha',
                        'author_type': 'customer',
                        'status': 'pending',
                      },
                    },
                  ),
                );
              }
              return handler.next(options);
            },
          ),
        ],
      );

      final feed = FeedProvider(FeedRepository(dioClient));
      final recordedStages = <String?>[];
      final recordedProgress = <double?>[];
      feed.addListener(() {
        recordedStages.add(feed.uploadStage);
        recordedProgress.add(feed.uploadProgress);
      });

      final tempDir = Directory.systemTemp.createTempSync('feed_post_prog_');
      try {
        final photo = File('${tempDir.path}/sample.jpg')
          ..writeAsBytesSync(List<int>.filled(4096, 3));
        final created = await feed.createCustomerPost(
          title: 'iPhone 16 Pro Max',
          content: 'Like new',
          mediaFile: photo,
        );
        expect(created.id, 901);
        expect(created.isPending, isTrue);
        expect(feed.posts.first.id, 901);
        expect(feed.uploadProgress, isNull);
        expect(feed.uploadStage, isNull);
        expect(recordedStages, contains('compressing'));
        expect(recordedStages, contains('uploading'));
        expect(recordedStages, contains('publishing'));
        expect(recordedProgress.any((p) => p != null && p > 0.5), isTrue);
      } finally {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      }
    });

    test('Live Chat removes Telegram channel and FirebaseChatService falls back cleanly',
        () async {
      expect(ChatChannel.values, [ChatChannel.live]);
      expect(ChatChannel.live.label, 'Live Chat');

      expect(
        FirebaseChatService.extractThreadIdFromMessage({'thread_id': '42'}),
        42,
      );
      expect(
        FirebaseChatService.extractThreadIdFromMessage({'chat_thread_id': 9}),
        9,
      );
      expect(
        FirebaseChatService.extractThreadIdFromMessage({'threadId': '0'}),
        isNull,
      );

      final recordedPaths = <String>[];
      final dioClient = DioClient(
        config: const AppConfig(baseUrl: 'https://pos.kytech.info'),
        interceptors: [
          InterceptorsWrapper(
            onRequest: (options, handler) {
              recordedPaths.add(options.path);
              if (options.path.endsWith('/chats/77/messages')) {
                return handler.resolve(
                  Response<dynamic>(
                    requestOptions: options,
                    statusCode: 200,
                    data: {
                      'success': true,
                      'data': {
                        'id': 501,
                        'thread_id': 77,
                        'sender_type': 'staff',
                        'sender_id': 1,
                        'sender_name': 'Admin',
                        'message': 'Hello Live Chat',
                        'message_type': 'text',
                        'created_at': '2026-12-03T10:00:00Z',
                        'delivered_at': '',
                        'read_at': '',
                      },
                    },
                  ),
                );
              }
              if (options.path.endsWith('/chats/77/read')) {
                return handler.resolve(
                  Response<dynamic>(
                    requestOptions: options,
                    statusCode: 200,
                    data: {'success': true},
                  ),
                );
              }
              return handler.resolve(
                Response<dynamic>(
                  requestOptions: options,
                  statusCode: 200,
                  data: {
                    'success': true,
                    'data': {
                      'thread': {
                        'id': 77,
                        'customer_id': 5,
                        'customer_name': 'Dara',
                        'type': 'customer_staff',
                        'status': 'open',
                      },
                      'messages': [],
                    },
                  },
                ),
              );
            },
          ),
        ],
      );

      final firebaseChat = FirebaseChatService();
      expect(firebaseChat.isReady, isFalse);
      expect(await firebaseChat.watchThreadUpdates(77).isEmpty, isTrue);

      final provider = ChatProvider(
        ChatRepository(dioClient),
        firebaseChat: firebaseChat,
      );
      await provider.sendText(77, 'Hello Live Chat', isCustomer: false);

      expect(recordedPaths, anyElement(endsWith('/chats/77/messages')));
      expect(recordedPaths.every((p) => !p.contains('telegram')), isTrue);
    });

    test('FeedImageCompressor.prepareMediaForUpload generates thumbnails for images and videos',
        () async {
      final tempDir = Directory.systemTemp.createTempSync('feed_thumb_gen_');
      try {
        final largeImg = File('${tempDir.path}/phone.jpg')
          ..writeAsBytesSync(List<int>.filled(200 * 1024, 9));
        final imgResult = await FeedImageCompressor.prepareMediaForUpload(
          largeImg,
          tempDirProvider: () async => tempDir,
          compressorOverride: (_) async =>
              Uint8List.fromList(List<int>.filled(45 * 1024, 3)),
          thumbnailCompressorOverride: (_) async =>
              Uint8List.fromList(List<int>.filled(12 * 1024, 4)),
        );
        expect(imgResult.isVideo, isFalse);
        expect(imgResult.wasReduced, isTrue);
        expect(imgResult.hasThumbnail, isTrue);
        expect(imgResult.thumbnailBytes, 12 * 1024);
        expect(imgResult.sizeComparisonText, contains('Thumb 12 KB'));

        final sampleVideo = File('${tempDir.path}/demo.mp4')
          ..writeAsBytesSync(List<int>.filled(50 * 1024, 5));
        final videoResult = await FeedImageCompressor.prepareMediaForUpload(
          sampleVideo,
          tempDirProvider: () async => tempDir,
          videoThumbnailOverride: (video, outFile) async {
            await outFile.writeAsBytes(List<int>.filled(8 * 1024, 6));
            return outFile;
          },
        );
        expect(videoResult.isVideo, isTrue);
        expect(videoResult.hasThumbnail, isTrue);
        expect(videoResult.thumbnailBytes, 8 * 1024);
        expect(videoResult.sizeComparisonText, contains('Thumb 8 KB'));
      } finally {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      }
    });

    test('FeedMediaCacheService auto-caches feed media and selectively clears cache like Telegram',
        () async {
      final tempDir = Directory.systemTemp.createTempSync('feed_media_cache_');
      try {
        Hive.init(tempDir.path);
        final mockVideoBytes = List<int>.filled(16 * 1024, 7);
        final fakeDio = Dio()
          ..httpClientAdapter = _FakeVideoHttpAdapter(mockVideoBytes);
        final warmedImages = <String>[];
        var clearedImageCalls = 0;

        final cache = FeedMediaCacheService(
          tempDirProvider: () async => tempDir,
          httpClient: fakeDio,
          imageWarmupOverride: (url) async {
            warmedImages.add(url);
            final photoDir = Directory('${tempDir.path}/feed_photo_cache')
              ..createSync(recursive: true);
            File('${photoDir.path}/${FeedMediaCacheService.deterministicKey(url)}.jpg')
                .writeAsBytesSync(List<int>.filled(6 * 1024, 1));
          },
          imageCacheClearerOverride: () async {
            clearedImageCalls++;
          },
        );

        // Seed a temp thumbnail as if uploaded/created
        File('${tempDir.path}/feed_thumb_sample.jpg')
            .writeAsBytesSync(List<int>.filled(4 * 1024, 2));

        final post = FeedPostModel.fromJson({
          'id': 88,
          'title': 'iPhone 16 Pro Video',
          'author_name': 'Shop',
          'author_type': 'staff',
          'post_type': 'video',
          'status': 'published',
          'thumbnail_url': 'https://pos.kytech.info/thumb/88.jpg',
          'media_urls': ['https://pos.kytech.info/img/88.jpg'],
          'media': [
            {
              'id': 1,
              'media_type': 'video',
              'url': 'https://pos.kytech.info/vid/88.mp4',
              'thumbnail_url': 'https://pos.kytech.info/thumb/88.jpg',
            }
          ],
        });

        await cache.warmUpFeedMedia([post]);

        expect(warmedImages, contains('https://pos.kytech.info/thumb/88.jpg'));
        expect(warmedImages, contains('https://pos.kytech.info/img/88.jpg'));
        final cachedVideo = await cache
            .getCachedVideoFileIfPresent('https://pos.kytech.info/vid/88.mp4');
        expect(cachedVideo, isNotNull);
        expect(await cachedVideo!.length(), 16 * 1024);

        final statsBefore = await cache.getCacheStats();
        expect(statsBefore.photosBytes, 12 * 1024);
        expect(statsBefore.videosBytes, 16 * 1024);
        expect(statsBefore.thumbnailsBytes, 4 * 1024);
        expect(statsBefore.totalBytes, 32 * 1024);

        // Toggle preferences cleanly
        await cache.setAutoCacheVideos(false);
        expect(cache.autoCacheVideos, isFalse);

        // Selective clear removes photos & videos cleanly
        final freed = await cache.clearCache(
          clearPhotos: true,
          clearVideos: true,
          clearThumbnails: true,
        );
        expect(clearedImageCalls, 1);
        expect(freed, 32 * 1024);

        final statsAfter = await cache.getCacheStats();
        expect(statsAfter.photosBytes, 0);
        expect(statsAfter.videosBytes, 0);
        expect(statsAfter.thumbnailsBytes, 0);
      } finally {
        await Hive.close();
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      }
    });
  });
}

class _RangeFallbackVideoAdapter implements HttpClientAdapter {
  _RangeFallbackVideoAdapter(this.bytes);

  final List<int> bytes;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.method == 'HEAD') {
      return ResponseBody.fromString('', 405);
    }
    final isRangeProbe = options.headers['Range'] == 'bytes=0-15';
    final slice = isRangeProbe ? bytes.sublist(0, 16) : bytes;
    return ResponseBody(
      Stream<Uint8List>.value(Uint8List.fromList(slice)),
      isRangeProbe ? 206 : 200,
      headers: {
        Headers.contentTypeHeader: ['application/octet-stream'],
        Headers.contentLengthHeader: ['${slice.length}'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _FailingDownloadVideoAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody.fromString('Not Found', 404);
  }

  @override
  void close({bool force = false}) {}
}

class _FakeVideoHttpAdapter implements HttpClientAdapter {
  _FakeVideoHttpAdapter(this.bytes);

  final List<int> bytes;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody(
      Stream<Uint8List>.value(Uint8List.fromList(bytes)),
      200,
      headers: {
        Headers.contentTypeHeader: ['video/mp4'],
        Headers.contentLengthHeader: ['${bytes.length}'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
