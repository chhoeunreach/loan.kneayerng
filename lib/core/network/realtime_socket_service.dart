import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

/// Lightweight Pusher/Laravel-Reverb compatible WebSocket client using `dart:io`
/// so real-time chat & live location updates work without extra package dependencies.
class RealtimeSocketService {
  WebSocket? _socket;
  StreamSubscription<dynamic>? _sub;
  Timer? _pingTimer;
  Timer? _reconnectTimer;

  bool _connected = false;
  bool _disposed = false;
  String? _activeUrl;
  final Set<String> _channels = <String>{};
  final _eventsController =
      StreamController<Map<String, dynamic>>.broadcast();

  bool get isConnected => _connected;
  Stream<Map<String, dynamic>> get events => _eventsController.stream;

  Future<void> connect({
    required String baseUrl,
    String appKey = 'kneayerng-loan',
    String? bearerToken,
  }) async {
    if (_disposed) return;
    final wsUrl = _buildSocketUrl(baseUrl, appKey);
    if (_activeUrl == wsUrl && _connected) return;
    _activeUrl = wsUrl;

    await disconnect(clearChannels: false);

    try {
      final headers = <String, dynamic>{
        if (bearerToken != null && bearerToken.isNotEmpty)
          'Authorization': 'Bearer $bearerToken',
      };
      _socket = await WebSocket.connect(wsUrl, headers: headers)
          .timeout(const Duration(seconds: 6));
      _connected = true;

      _sub = _socket!.listen(
        _handleMessage,
        onDone: _scheduleReconnect,
        onError: (_) => _scheduleReconnect(),
        cancelOnError: true,
      );

      for (final channel in _channels) {
        _sendSubscribe(channel);
      }

      _pingTimer?.cancel();
      _pingTimer = Timer.periodic(const Duration(seconds: 25), (_) {
        _sendRaw({'event': 'pusher:ping', 'data': <String, dynamic>{}});
      });
    } catch (e) {
      _connected = false;
      debugPrint('RealtimeSocketService connect skipped (fallback active): $e');
      _scheduleReconnect();
    }
  }

  void subscribe(String channel) {
    _channels.add(channel);
    if (_connected) {
      _sendSubscribe(channel);
    }
  }

  void unsubscribe(String channel) {
    _channels.remove(channel);
    if (_connected) {
      _sendRaw({
        'event': 'pusher:unsubscribe',
        'data': {'channel': channel},
      });
    }
  }

  void _sendSubscribe(String channel) {
    _sendRaw({
      'event': 'pusher:subscribe',
      'data': {'channel': channel},
    });
  }

  void _handleMessage(dynamic raw) {
    if (raw is! String) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        final eventName = decoded['event']?.toString() ?? '';
        if (eventName == 'pusher:pong') return;
        _eventsController.add(decoded);
      }
    } catch (_) {
      // Ignore malformed socket frames.
    }
  }

  void _sendRaw(Map<String, dynamic> payload) {
    try {
      _socket?.add(jsonEncode(payload));
    } catch (_) {
      _connected = false;
    }
  }

  void _scheduleReconnect() {
    _connected = false;
    _pingTimer?.cancel();
    if (_disposed || _activeUrl == null) return;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 8), () {
      if (_disposed || _activeUrl == null) return;
      final currentUrl = _activeUrl!;
      _activeUrl = null;
      connect(baseUrl: currentUrl);
    });
  }

  String _buildSocketUrl(String baseUrl, String appKey) {
    if (baseUrl.startsWith('ws://') || baseUrl.startsWith('wss://')) {
      return baseUrl;
    }
    final uri = Uri.parse(baseUrl);
    final scheme = uri.scheme == 'https' ? 'wss' : 'ws';
    final portPart = uri.hasPort ? ':${uri.port}' : '';
    return '$scheme://${uri.host}$portPart/app/$appKey?protocol=7&client=flutter&version=1.0';
  }

  Future<void> disconnect({bool clearChannels = true}) async {
    _connected = false;
    _pingTimer?.cancel();
    _reconnectTimer?.cancel();
    await _sub?.cancel();
    _sub = null;
    try {
      await _socket?.close();
    } catch (_) {}
    _socket = null;
    if (clearChannels) {
      _channels.clear();
      _activeUrl = null;
    }
  }

  Future<void> dispose() async {
    _disposed = true;
    await disconnect();
    await _eventsController.close();
  }
}
