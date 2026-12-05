import 'dart:async';
import 'dart:io' show Platform;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
  } catch (_) {}
}

/// Coordinates Cloud Firestore real-time chat signals and Firebase Cloud
/// Messaging (FCM) device token sync with safe fallback when native Firebase
/// config (`google-services.json` / `GoogleService-Info.plist`) is not yet added.
class FirebaseChatService {
  FirebaseChatService({
    FirebaseFirestore? firestore,
    FirebaseMessaging? messaging,
    bool initialReady = false,
  })  : _firestoreOverride = firestore,
        _messagingOverride = messaging,
        _ready = initialReady;

  final FirebaseFirestore? _firestoreOverride;
  final FirebaseMessaging? _messagingOverride;

  bool _ready;
  bool _initializedAttempted = false;
  String? _fcmToken;
  String? _lastSyncedSessionKey;
  int? _pendingThreadId;
  void Function(int threadId)? _onNotificationThreadTap;
  void Function(RemoteMessage message)? _foregroundMessageHandler;
  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<RemoteMessage>? _foregroundMsgSub;
  StreamSubscription<RemoteMessage>? _openedAppSub;

  bool get isReady => _ready;
  String? get fcmToken => _fcmToken;

  void setForegroundMessageHandler(
      void Function(RemoteMessage message)? handler) {
    _foregroundMessageHandler = handler;
  }

  void setNotificationTapHandler(void Function(int threadId)? handler) {
    _onNotificationThreadTap = handler;
    final pending = _pendingThreadId;
    if (handler != null && pending != null && pending > 0) {
      _pendingThreadId = null;
      handler(pending);
    }
  }

  void _handleNotificationThreadTap(int threadId) {
    if (threadId <= 0) return;
    final handler = _onNotificationThreadTap;
    if (handler != null) {
      handler(threadId);
    } else {
      _pendingThreadId = threadId;
    }
  }

  FirebaseFirestore get _firestore =>
      _firestoreOverride ?? FirebaseFirestore.instance;

  FirebaseMessaging get _messaging =>
      _messagingOverride ?? FirebaseMessaging.instance;

  /// Initializes Firebase Core + FCM listeners safely.
  /// Returns true when Firebase is configured natively and ready.
  Future<bool> initialize({
    void Function(int threadId)? onNotificationThreadTap,
    void Function(RemoteMessage message)? onForegroundMessage,
  }) async {
    if (_initializedAttempted) return _ready;
    _initializedAttempted = true;
    try {
      if (!_ready) {
        if (Firebase.apps.isEmpty) {
          await Firebase.initializeApp();
        }
        _ready = true;
      }

      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

      final messaging = _messaging;
      await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      _fcmToken = await messaging.getToken();

      _foregroundMsgSub?.cancel();
      _foregroundMsgSub = FirebaseMessaging.onMessage.listen((msg) {
        onForegroundMessage?.call(msg);
        _foregroundMessageHandler?.call(msg);
      });

      _openedAppSub?.cancel();
      _openedAppSub = FirebaseMessaging.onMessageOpenedApp.listen((msg) {
        final threadId = extractThreadIdFromMessage(msg.data);
        if (threadId != null && threadId > 0) {
          onNotificationThreadTap?.call(threadId);
          _handleNotificationThreadTap(threadId);
        }
      });

      final initialMsg = await messaging.getInitialMessage();
      if (initialMsg != null) {
        final threadId = extractThreadIdFromMessage(initialMsg.data);
        if (threadId != null && threadId > 0) {
          onNotificationThreadTap?.call(threadId);
          _handleNotificationThreadTap(threadId);
        }
      }
      return true;
    } catch (e) {
      _ready = false;
      debugPrint('FirebaseChatService running in REST fallback mode: $e');
      return false;
    }
  }

  /// Extracts a positive chat thread ID from an FCM payload map.
  static int? extractThreadIdFromMessage(Map<String, dynamic> data) {
    final raw = data['thread_id'] ?? data['chat_thread_id'] ?? data['threadId'];
    if (raw is int) return raw > 0 ? raw : null;
    if (raw == null) return null;
    final parsed = int.tryParse(raw.toString().trim());
    return (parsed != null && parsed > 0) ? parsed : null;
  }

  /// Registers the current device's FCM token for timely background chat alerts.
  Future<void> syncDeviceToken({
    required String sessionKey,
    required Future<void> Function(String token, String platform) registerToken,
  }) async {
    if (!_ready || sessionKey.isEmpty) return;
    if (_lastSyncedSessionKey == sessionKey && _fcmToken != null) return;
    _lastSyncedSessionKey = sessionKey;

    try {
      final platform = kIsWeb
          ? 'web'
          : Platform.isIOS
              ? 'ios'
              : 'android';
      final token = _fcmToken ?? await _messaging.getToken();
      _fcmToken = token;
      if (token != null && token.isNotEmpty) {
        await registerToken(token, platform);
      }

      _tokenRefreshSub?.cancel();
      _tokenRefreshSub = _messaging.onTokenRefresh.listen((nextToken) async {
        _fcmToken = nextToken;
        if (nextToken.isNotEmpty) {
          try {
            await registerToken(nextToken, platform);
          } catch (e) {
            debugPrint('Failed to sync refreshed FCM token: $e');
          }
        }
      });
    } catch (e) {
      debugPrint('Failed to sync FCM token: $e');
    }
  }

  void clearSessionSync() {
    _lastSyncedSessionKey = null;
    _tokenRefreshSub?.cancel();
    _tokenRefreshSub = null;
  }

  /// Emits real-time signals whenever Firestore updates [threadId] or its messages.
  Stream<int> watchThreadUpdates(int threadId) {
    if (!_ready || threadId <= 0) {
      return const Stream<int>.empty();
    }
    return _firestore
        .collection('chat_threads')
        .doc('$threadId')
        .snapshots()
        .map((_) => threadId)
        .handleError((Object e) {
      debugPrint('Firestore chat_threads/$threadId listener notice: $e');
    });
  }

  /// Emits real-time signals whenever the inbox thread collection changes.
  Stream<void> watchInboxUpdates() {
    if (!_ready) {
      return const Stream<void>.empty();
    }
    return _firestore
        .collection('chat_threads')
        .limit(50)
        .snapshots()
        .map((_) {})
        .handleError((Object e) {
      debugPrint('Firestore inbox listener notice: $e');
    });
  }

  /// Mirrors a sent message to Cloud Firestore for instant listener wakeup across devices.
  Future<void> mirrorSentMessage({
    required int threadId,
    required int messageId,
    required String senderType,
    required int senderId,
    required String message,
    required String messageType,
    String? attachmentUrl,
  }) async {
    if (!_ready || threadId <= 0) return;
    try {
      final docRef = _firestore.collection('chat_threads').doc('$threadId');
      await docRef.set(
        <String, dynamic>{
          'thread_id': threadId,
          'last_message': message,
          'last_message_type': messageType,
          'last_sender_type': senderType,
          'updated_at': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
      if (messageId > 0) {
        await docRef.collection('messages').doc('$messageId').set(
          <String, dynamic>{
            'id': messageId,
            'sender_type': senderType,
            'sender_id': senderId,
            'message': message,
            'message_type': messageType,
            if (attachmentUrl != null && attachmentUrl.isNotEmpty)
              'attachment_url': attachmentUrl,
            'created_at': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );
      }
    } catch (e) {
      debugPrint('Firestore mirrorSentMessage notice: $e');
    }
  }

  void dispose() {
    _tokenRefreshSub?.cancel();
    _foregroundMsgSub?.cancel();
    _openedAppSub?.cancel();
  }
}
