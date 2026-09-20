import 'dart:async';

typedef AsyncVoidCallback = FutureOr<void> Function();

class AuthEventBus {
  AsyncVoidCallback? onUnauthorized;
}

