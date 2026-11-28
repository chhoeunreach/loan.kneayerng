import 'package:flutter_test/flutter_test.dart';
import 'package:knea_yerng_loan/core/cache/loan_photo_cache.dart';
import 'package:knea_yerng_loan/core/config/app_config.dart';
import 'package:knea_yerng_loan/core/network/dio_client.dart';
import 'package:knea_yerng_loan/core/routing/app_router.dart';
import 'package:knea_yerng_loan/features/auth/models/auth_response_model.dart';
import 'package:knea_yerng_loan/features/auth/models/auth_session.dart';
import 'package:knea_yerng_loan/features/auth/models/branch_location_model.dart';
import 'package:knea_yerng_loan/features/auth/models/user_model.dart';
import 'package:knea_yerng_loan/features/customer/domain/models/loan_model.dart';
import 'package:knea_yerng_loan/features/customer/domain/models/payment_submission_model.dart';
import 'package:knea_yerng_loan/features/feed/domain/models/feed_post_model.dart';
import 'package:knea_yerng_loan/features/location/domain/models/location_request_model.dart';
import 'package:knea_yerng_loan/features/notifications/domain/models/loan_notification_model.dart';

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
  });
}
