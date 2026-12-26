import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sd_client/hub/auth_entry_gate.dart';
import 'package:sd_client/hub/hub_client.dart';
import 'package:sd_client/services/auth_callback_bridge.dart';
import 'package:sd_client/services/cookie_reader/cookie_reader_native.dart';
import 'package:sd_client/services/sso_auth_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PR-30: AuthCallbackBridge native SSO deep-link wiring', () {
    const channel = MethodChannel(AuthCallbackBridge.channelName);

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      HubClient.accessToken = null;
    });

    test('Buffers cold-start CLI callback args and flushes on listen', () async {
      final bridge = AuthCallbackBridge(
        channel: channel,
        initialArgs: const [
          '--flag',
          'https://ignored.example.com/callback',
          'io.sunshade.dartup://login-callback?access_token=cli_tok_123',
        ],
      );

      final received = <Uri>[];
      final sub = bridge.callbackStream.listen(received.add);
      await Future<void>.delayed(Duration.zero);

      expect(received.length, equals(1));
      expect(received.single.queryParameters['access_token'], equals('cli_tok_123'));

      await sub.cancel();
      bridge.dispose();
    });

    test('Handles getInitialAuthCallback and warm onAuthCallback events via MethodChannel', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (MethodCall call) async {
        if (call.method == 'getInitialAuthCallback') {
          return 'io.sunshade.dartup://login-callback?access_token=init_tok';
        }
        return null;
      });

      final bridge = AuthCallbackBridge(channel: channel);
      await bridge.initialize();

      final received = <Uri>[];
      final sub = bridge.callbackStream.listen(received.add);
      await Future<void>.delayed(Duration.zero);

      // Deliver warm callback over the binary messenger
      final data = const StandardMethodCodec().encodeMethodCall(
        const MethodCall(
          'onAuthCallback',
          'io.sunshade.dartup://login-callback?access_token=warm_tok',
        ),
      );
      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(AuthCallbackBridge.channelName, data, (_) {});
      await Future<void>.delayed(Duration.zero);

      expect(
        received.map((u) => u.queryParameters['access_token']).toList(),
        equals(['init_tok', 'warm_tok']),
      );

      await sub.cancel();
      bridge.dispose();
    });

    testWidgets('Delivers cold-start native callback URI into AuthEntryGate', (tester) async {
      final authService = SsoAuthService(reader: NativeCookieReader());
      final bridge = AuthCallbackBridge(
        channel: channel,
        initialArgs: const [
          'io.sunshade.dartup://login-callback?access_token=gate_tok_777',
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: AuthEntryGate(
            authService: authService,
            onLoginCallback: bridge.callbackStream,
            child: const Text('GAME_READY'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('GAME_READY'), findsOneWidget);
      expect(HubClient.accessToken, equals('gate_tok_777'));

      bridge.dispose();
    });

    test('No-ops safely when no platform channel handler exists', () async {
      final bridge = AuthCallbackBridge(channel: channel);
      await bridge.initialize();
      bridge.dispose();
    });
  });
}
