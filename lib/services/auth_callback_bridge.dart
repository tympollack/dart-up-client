// =============================================================================
// auth_callback_bridge.dart
//
// Receives native deep-link SSO callbacks (`io.sunshade.dartup://login-callback`)
// from cold-start CLI arguments (Windows) or platform MethodChannel events
// (Android `onNewIntent` / Windows `WM_COPYDATA`) and streams them into
// `AuthEntryGate.onLoginCallback`.
// =============================================================================

import 'dart:async';

import 'package:flutter/services.dart';

/// Bridges native auth callback URIs into a broadcast [Stream<Uri>].
class AuthCallbackBridge {
  AuthCallbackBridge({
    MethodChannel? channel,
    List<String> initialArgs = const [],
  }) : _channel = channel ?? const MethodChannel(channelName) {
    _controller = StreamController<Uri>.broadcast(onListen: _flushPending);
    for (final arg in initialArgs) {
      _enqueueIfCallback(arg);
    }
  }

  static const String channelName = 'io.sunshade.dartup/auth_callback';
  static const String callbackScheme = 'io.sunshade.dartup';

  final MethodChannel _channel;
  late final StreamController<Uri> _controller;
  final List<Uri> _pending = [];
  bool _initialized = false;
  bool _disposed = false;

  /// Broadcast stream of incoming SSO callback URIs.
  /// Pending cold-start URIs are flushed on a microtask when first listened to.
  Stream<Uri> get callbackStream => _controller.stream;

  /// Registers the platform method call handler and fetches any initial native
  /// callback URI. Safe no-op on web and headless test runners.
  Future<void> initialize() async {
    if (_initialized || _disposed) return;
    _initialized = true;

    try {
      _channel.setMethodCallHandler((MethodCall call) async {
        if (call.method == 'onAuthCallback' && call.arguments is String) {
          _enqueueIfCallback(call.arguments as String);
        }
      });
    } catch (_) {
      // No platform messenger available (e.g., headless runner).
    }

    try {
      final dynamic initial =
          await _channel.invokeMethod<dynamic>('getInitialAuthCallback');
      if (initial is String) {
        _enqueueIfCallback(initial);
      }
    } catch (_) {
      // Expected on web and platforms without native callback registration.
    }
  }

  void _enqueueIfCallback(String raw) {
    if (_disposed) return;
    final uri = Uri.tryParse(raw.trim());
    if (uri == null || uri.scheme != callbackScheme) return;
    if (_controller.hasListener) {
      _controller.add(uri);
    } else {
      _pending.add(uri);
    }
  }

  void _flushPending() {
    if (_disposed || _pending.isEmpty) return;
    final queued = List<Uri>.from(_pending);
    _pending.clear();
    scheduleMicrotask(() {
      if (_disposed) return;
      for (final uri in queued) {
        if (!_controller.isClosed) {
          _controller.add(uri);
        }
      }
    });
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _pending.clear();
    try {
      _channel.setMethodCallHandler(null);
    } catch (_) {}
    _controller.close();
  }
}
