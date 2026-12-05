import 'package:flutter_test/flutter_test.dart';
import 'package:knea_yerng_loan/core/config/app_config.dart';
import 'package:knea_yerng_loan/core/network/dio_client.dart';
import 'package:knea_yerng_loan/features/auth/models/auth_response_model.dart';
import 'package:knea_yerng_loan/features/feed/presentation/widgets/installment_post_fields.dart';
import 'package:knea_yerng_loan/features/notifications/data/notification_repository.dart';
import 'package:knea_yerng_loan/providers/app_control_provider.dart';
import 'package:knea_yerng_loan/providers/notification_provider.dart';

class _StubNotificationRepository extends NotificationRepository {
  _StubNotificationRepository()
      : super(DioClient(config: const AppConfig(baseUrl: 'https://example.test')));

  int? lastMarkedId;

  @override
  Future<void> markRead({
    required bool isCustomer,
    required int notificationId,
  }) async {
    lastMarkedId = notificationId;
  }
}

void main() {
  group('AppControlState & SemVer', () {
    test('compares semantic versions accurately', () {
      expect(AppControlState.compareSemVer('1.0.0', '1.2.0'), lessThan(0));
      expect(AppControlState.compareSemVer('1.2.0', '1.10.0'), lessThan(0));
      expect(AppControlState.compareSemVer('v1.2.0+5', '1.2.0'), equals(0));
      expect(AppControlState.compareSemVer('2.0.0', '1.9.9'), greaterThan(0));
    });

    test('parses maintenance, force update, and optional update states', () {
      final force = AppControlState.fromJson({
        'data': {
          'latest_version': '1.4.0',
          'min_version': '1.2.0',
          'force_update': false,
          'maintenance_mode': false,
          'update_message': 'Required security update',
          'update_url': 'https://example.com/update',
        },
      }, currentVersion: '1.1.0');
      expect(force.updateRequired, isTrue);
      expect(force.optionalUpdateAvailable, isFalse);
      expect(force.maintenanceMode, isFalse);

      final optional = AppControlState.fromJson({
        'data': {
          'latest_version': '1.4.0',
          'min_version': '1.0.0',
          'force_update': false,
          'maintenance_mode': false,
        },
      }, currentVersion: '1.2.0');
      expect(optional.updateRequired, isFalse);
      expect(optional.optionalUpdateAvailable, isTrue);

      final maintenance = AppControlState.fromJson({
        'data': {
          'latest_version': '1.4.0',
          'min_version': '1.2.0',
          'force_update': true,
          'maintenance_mode': true,
          'update_message': 'Maintenance ongoing',
        },
      }, currentVersion: '1.0.0');
      expect(maintenance.maintenanceMode, isTrue);
      expect(maintenance.updateRequired, isFalse);
    });

    test('dismissOptionalUpdate hides banner until a newer version is published',
        () {
      final provider = AppControlProvider(
        dioClient: DioClient(config: const AppConfig(baseUrl: 'https://example.test')),
        config: const AppConfig(baseUrl: 'https://example.test', appVersion: '1.0.0'),
      );

      provider.applyState(const AppControlState(
        currentVersion: '1.0.0',
        latestVersion: '1.2.0',
        minVersion: '1.0.0',
        optionalUpdateAvailable: true,
      ));
      expect(provider.shouldShowOptionalBanner, isTrue);

      provider.dismissOptionalUpdate();
      expect(provider.shouldShowOptionalBanner, isFalse);

      provider.applyState(const AppControlState(
        currentVersion: '1.0.0',
        latestVersion: '1.3.0',
        minVersion: '1.0.0',
        optionalUpdateAvailable: true,
      ));
      expect(provider.shouldShowOptionalBanner, isTrue);
    });
  });

  group('AuthResponseModel device approval fields', () {
    test('parses pending device approval metadata', () {
      final model = AuthResponseModel.fromJson({
        'success': true,
        'message': 'This device login requires administrator approval.',
        'data': {
          'requires_approval': true,
          'session_id': 88,
          'approval_code': 'secret-approval-code',
          'approval_status': 'pending',
          'device_id': 'android-abc',
        },
      }, userType: 'customer');

      expect(model.success, isTrue);
      expect(model.requiresApproval, isTrue);
      expect(model.sessionId, 88);
      expect(model.approvalCode, 'secret-approval-code');
      expect(model.approvalStatus, 'pending');
      expect(model.deviceId, 'android-abc');
    });
  });

  group('NotificationProvider alerts', () {
    test('captures foreground admin_alert and clears + marks read on dismiss',
        () {
      final repo = _StubNotificationRepository();
      final provider = NotificationProvider(repo);

      provider.ingestForegroundPush(
        title: 'Urgent Notice',
        body: 'Branch closed today at 3PM.',
        data: const {
          'category': 'admin_alert',
          'is_alert': 'true',
          'severity': 'urgent',
          'notification_id': '55',
        },
      );

      expect(provider.activeAlert, isNotNull);
      expect(provider.activeAlert!.isAlert, isTrue);
      expect(provider.activeAlert!.severity, 'urgent');
      expect(provider.unreadCount, 1);

      provider.dismissAlert(isCustomer: true);
      expect(provider.activeAlert, isNull);
      expect(repo.lastMarkedId, 55);
    });

    test('captures chat push with thread_id as interactive chat alert', () {
      final repo = _StubNotificationRepository();
      final provider = NotificationProvider(repo);

      provider.ingestForegroundPush(
        title: 'Support Admin',
        body: 'Please check your installment receipt.',
        data: const {
          'category': 'chat',
          'thread_id': '77',
          'is_alert': 'true',
          'notification_id': '88',
        },
      );

      expect(provider.activeAlert, isNotNull);
      expect(provider.activeAlert!.isChatMessage, isTrue);
      expect(provider.activeAlert!.threadId, 77);
      expect(provider.activeAlert!.isAlert, isTrue);

      provider.dismissAlert(isCustomer: true);
      expect(provider.activeAlert, isNull);
      expect(repo.lastMarkedId, 88);
    });
  });

  group('InstallmentPostFields calculator & caption', () {
    test('computes deposit + 12/6/3 monthly payments and formats Khmer caption',
        () {
      final amounts = InstallmentPostFields.calculateAmounts(
        price: 2700,
        depositPercent: 50,
        monthlyRatePercent: 1.5,
      );
      expect(amounts['down_payment'], '1350');
      expect(amounts['monthly_12'], '133');
      expect(amounts['monthly_6'], '246');
      expect(amounts['monthly_3'], '471');

      final caption = InstallmentPostFields.formatCaption(
        title: 'iPhone 16 Pro Max',
        values: {
          'price': '2700',
          'down_payment': '1350',
          'monthly_12': '162',
          'monthly_6': '271',
          'monthly_3': '489',
        },
        includeTitle: false,
      );

      expect(
        caption,
        'តម្លៃ 2700\$\n\n'
        'កក់មុន 1350 \$\n'
        '12ខែ បង់ ១ខែ/ 162\$\n'
        '6ខែ បង់ ១ខែ / 271\$\n'
        '3ខែ បង់ 1ខែ / 489\$',
      );
    });
  });
}
