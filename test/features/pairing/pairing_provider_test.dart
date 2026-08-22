import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:buzz/features/pairing/pairing_provider.dart';
import 'package:buzz/features/pairing/pairing_socket.dart';
import 'package:buzz/shared/auth/auth.dart';

/// True when the test run passes `--dart-define=ALLOW_PRIVATE_RELAY=true`
/// (mirrors the app's override gate for private relay addresses).
const bool allowPrivateRelayOverride =
    bool.fromEnvironment('ALLOW_PRIVATE_RELAY');

/// Tests for [PairingNotifier]'s legacy `buzz://` payload parsing and
/// SSRF-prevention validation.
///
/// The pairing flow used to validate by calling `GET /api/users/me/profile`
/// over HTTP. That has been replaced with a NIP-42 WebSocket handshake via
/// [RelaySocket], which is constructed directly inside the provider with no
/// dependency-injection hook — so the "happy path" that exercises the
/// network is no longer mockable in a unit test.
///
/// What we still cover here:
///   - Initial state.
///   - Parsing every documented payload format (raw base64, `buzz://`
///     prefix, whitespace).
///   - Failure modes that return BEFORE any network call: invalid base64,
///     wrong shape (non-object, missing fields, missing nsec), and SSRF
///     guards (private IPs, non-http schemes).
///   - `reset()` returning to idle from an error state.
///   - M2 security-fix matrix: NIP-AB relay validation (F1) and legacy
///     payload address classification (F2).
void main() {
  group('PairingNotifier', () {
    late ProviderContainer container;
    late FakeAuthNotifier fakeAuth;

    ProviderContainer createContainer() {
      fakeAuth = FakeAuthNotifier();
      return ProviderContainer(
        overrides: [authProvider.overrideWith(() => fakeAuth)],
      );
    }

    tearDown(() => container.dispose());

    test('starts in idle state', () {
      container = createContainer();
      final state = container.read(pairingProvider);
      expect(state.status, PairingStatus.idle);
      expect(state.errorMessage, isNull);
    });

    test(
      'disconnect during connect does not null-dereference the socket',
      () async {
        final notifier = PairingNotifier(
          socketFactory:
              ({
                required wsUrl,
                required ephemeralPrivkey,
                required onMessage,
                required void Function(Object? error) onDisconnected,
              }) => _DisconnectingSocket(disconnectCallback: onDisconnected),
        );
        container = ProviderContainer(
          overrides: [pairingProvider.overrideWith(() => notifier)],
        );
        const code =
            'nostrpair://62287897da61e3fa294b4570575f7db8bea147d6631150f2e4656714c645fb1e'
            '?secret=abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789'
            '&relay=wss%3A%2F%2Fpairing.buzz.xyz&v=1';

        await container.read(pairingProvider.notifier).pair(code);

        expect(container.read(pairingProvider).status, PairingStatus.error);
        expect(
          container.read(pairingProvider).errorMessage,
          contains('internal error'),
        );
      },
    );

    test('payload missing nsec errors before contacting relay', () async {
      container = createContainer();

      // Valid payload shape but no nsec — provider should refuse without
      // attempting any network call.
      final code = _encodePairingCode();
      await container.read(pairingProvider.notifier).pair(code);

      final state = container.read(pairingProvider);
      expect(state.status, PairingStatus.error);
      expect(state.errorMessage, contains('missing nsec'));
      expect(fakeAuth.lastCommunity, isNull);
    });

    test('accepts buzz scheme prefix', () async {
      container = createContainer();

      final code = 'buzz://${_encodePairingCode()}';
      await container.read(pairingProvider.notifier).pair(code);

      final state = container.read(pairingProvider);
      expect(state.status, PairingStatus.error);
      expect(state.errorMessage, contains('missing nsec'));
      expect(fakeAuth.lastCommunity, isNull);
    });

    test('invalid base64 sets format error', () async {
      container = createContainer();

      await container.read(pairingProvider.notifier).pair('not-valid!!!');

      final state = container.read(pairingProvider);
      expect(state.status, PairingStatus.error);
      expect(state.errorMessage, contains('Invalid pairing code'));
    });

    test('base64 with valid JSON but missing fields errors', () async {
      container = createContainer();

      final code = base64Url.encode(utf8.encode(jsonEncode({'foo': 'bar'})));
      await container.read(pairingProvider.notifier).pair(code);

      final state = container.read(pairingProvider);
      expect(state.status, PairingStatus.error);
      expect(state.errorMessage, contains('Missing relayUrl'));
    });

    test('empty input errors', () async {
      container = createContainer();

      await container.read(pairingProvider.notifier).pair('');

      final state = container.read(pairingProvider);
      expect(state.status, PairingStatus.error);
    });

    test('rejects private IP relay URLs (SSRF)', () async {
      container = createContainer();

      for (final ip in [
        '10.0.0.1',
        '172.16.0.1',
        '192.168.1.1',
        '169.254.169.254',
      ]) {
        final code = _encodePairingCode(relayUrl: 'http://$ip:3000');
        await container.read(pairingProvider.notifier).pair(code);
        final state = container.read(pairingProvider);
        expect(state.status, PairingStatus.error, reason: 'should reject $ip');
        if (allowPrivateRelayOverride) {
          // Override admits private addresses in debug builds — validation
          // passes and the flow proceeds until the missing-nsec check.
          // (Legacy-path counterpart of matrix case F1-4.)
          expect(state.errorMessage, contains('missing nsec'));
        } else {
          expect(state.errorMessage, contains('private network'));
        }
        container.read(pairingProvider.notifier).reset();
      }
    });

    test('rejects non-http/https schemes', () async {
      container = createContainer();

      final code = _encodePairingCode(relayUrl: 'file:///etc/passwd');
      await container.read(pairingProvider.notifier).pair(code);

      final state = container.read(pairingProvider);
      expect(state.status, PairingStatus.error);
      expect(state.errorMessage, contains('Invalid pairing code'));
    });

    test('rejects JSON array payload', () async {
      container = createContainer();

      final code = base64Url.encode(utf8.encode(jsonEncode([1, 2, 3])));
      await container.read(pairingProvider.notifier).pair(code);

      final state = container.read(pairingProvider);
      expect(state.status, PairingStatus.error);
      expect(state.errorMessage, contains('not a JSON object'));
    });

    test('reset returns to idle from error state', () async {
      container = createContainer();

      // Trigger an error.
      await container.read(pairingProvider.notifier).pair('not-valid!!!');
      expect(container.read(pairingProvider).status, PairingStatus.error);

      container.read(pairingProvider.notifier).reset();
      expect(container.read(pairingProvider).status, PairingStatus.idle);
    });
  });

  group('M2 F1: NIP-AB relay validation (QR SSRF)', () {
    ProviderContainer? container;
    String? capturedWsUrl;

    ProviderContainer createWithConnectedSocket() {
      capturedWsUrl = null;
      container?.dispose();
      final notifier = PairingNotifier(
        socketFactory: ({
          required wsUrl,
          required ephemeralPrivkey,
          required onMessage,
          required void Function(Object? error) onDisconnected,
        }) {
          capturedWsUrl = wsUrl;
          return _ConnectedSocket(
            wsUrl: wsUrl,
            ephemeralPrivkey: ephemeralPrivkey,
            onMessage: onMessage,
            onDisconnected: onDisconnected,
          );
        },
      );
      container = ProviderContainer(
        overrides: [pairingProvider.overrideWith(() => notifier)],
      );
      return container!;
    }

    tearDown(() {
      container?.read(pairingProvider.notifier).reset();
      container?.dispose();
      container = null;
    });

    test('F1-1: rejects private IPv4 relay (no override)', () async {
      for (final relay in ['ws://10.0.0.1', 'wss://192.168.1.5']) {
        // When the override define is set, wss://192.168.1.5 becomes valid —
        // covered by F1-4 instead.
        if (relay == 'wss://192.168.1.5' && allowPrivateRelayOverride) {
          continue;
        }
        final c = createWithConnectedSocket();
        await c.read(pairingProvider.notifier).pair(_encodeNipAbCode(relay));
        final state = c.read(pairingProvider);
        expect(state.status, PairingStatus.error, reason: 'should reject $relay');
        expect(state.errorMessage, contains('Invalid pairing code'));
        expect(capturedWsUrl, isNull, reason: 'must fail before connecting');
      }
    });

    test('F1-2: rejects non-TLS relay for non-localhost (no override)',
        () async {
      final c = createWithConnectedSocket();
      await c.read(pairingProvider.notifier).pair(_encodeNipAbCode('ws://relay.example.com'));
      final state = c.read(pairingProvider);
      expect(state.status, PairingStatus.error);
      expect(state.errorMessage, contains('Invalid pairing code'));
      expect(capturedWsUrl, isNull);
    });

    test('F1-3: accepts public WSS relay and enters connection flow', () async {
      final c = createWithConnectedSocket();
      await c.read(pairingProvider.notifier).pair(_encodeNipAbCode('wss://relay.example.com'));
      final state = c.read(pairingProvider);
      expect(state.status, PairingStatus.confirmingSas,
          reason: 'validation passes and pairing proceeds');
      expect(capturedWsUrl, 'wss://relay.example.com');
      expect(state.sasCode, isNotNull);
    });

    test('F1-4: ALLOW_PRIVATE_RELAY override admits private relay (debug)',
        () async {
      if (!allowPrivateRelayOverride) {
        markTestSkipped(
            'requires --dart-define=ALLOW_PRIVATE_RELAY=true (run matrix in override mode)');
        return;
      }
      final c = createWithConnectedSocket();
      await c.read(pairingProvider.notifier).pair(_encodeNipAbCode('wss://192.168.1.5'));
      final state = c.read(pairingProvider);
      expect(state.status, PairingStatus.confirmingSas,
          reason: 'override admits private address in debug');
      expect(capturedWsUrl, 'wss://192.168.1.5');
    });

    test('F1-5: rejects non-origin forms (path/query) regardless of scheme',
        () async {
      for (final relay in [
        'wss://relay.example.com/ws',
        'wss://relay.example.com?x=1',
      ]) {
        final c = createWithConnectedSocket();
        await c.read(pairingProvider.notifier).pair(_encodeNipAbCode(relay));
        final state = c.read(pairingProvider);
        expect(state.status, PairingStatus.error, reason: 'should reject $relay');
        expect(state.errorMessage, contains('Invalid pairing code'));
        expect(capturedWsUrl, isNull);
      }
    });
  });

  group('M2 F2: legacy payload rejects private/ambiguous addresses', () {
    late ProviderContainer container;

    setUp(() {
      container = ProviderContainer(
        overrides: [
          authProvider.overrideWith(() => FakeAuthNotifier()),
        ],
      );
    });

    tearDown(() => container.dispose());

    test('F2-1: rejects 0.0.0.0', () async {
      final code = _encodePairingCode(relayUrl: 'https://0.0.0.0');
      await container.read(pairingProvider.notifier).pair(code);
      final state = container.read(pairingProvider);
      expect(state.status, PairingStatus.error);
      expect(state.errorMessage, contains('Invalid pairing code'));
    });

    test('F2-2: rejects IPv6 ULA [fc00::1]', () async {
      final code = _encodePairingCode(relayUrl: 'https://[fc00::1]');
      await container.read(pairingProvider.notifier).pair(code);
      final state = container.read(pairingProvider);
      expect(state.status, PairingStatus.error);
      expect(state.errorMessage, contains('Invalid pairing code'));
    });

    test('F2-3: rejects IPv6 link-local [fe80::1]', () async {
      final code = _encodePairingCode(relayUrl: 'https://[fe80::1]');
      await container.read(pairingProvider.notifier).pair(code);
      final state = container.read(pairingProvider);
      expect(state.status, PairingStatus.error);
      expect(state.errorMessage, contains('Invalid pairing code'));
    });

    test('F2-4: rejects legacy integer form https://2130706433', () async {
      final code = _encodePairingCode(relayUrl: 'https://2130706433');
      await container.read(pairingProvider.notifier).pair(code);
      final state = container.read(pairingProvider);
      expect(state.status, PairingStatus.error);
      expect(state.errorMessage, contains('Invalid pairing code'));
    });

    test('F2-5: rejects shortened form https://127.1', () async {
      final code = _encodePairingCode(relayUrl: 'https://127.1');
      await container.read(pairingProvider.notifier).pair(code);
      final state = container.read(pairingProvider);
      expect(state.status, PairingStatus.error);
      expect(state.errorMessage, contains('Invalid pairing code'));
    });

    test('F2-6: rejects hex form https://0x7f000001', () async {
      final code = _encodePairingCode(relayUrl: 'https://0x7f000001');
      await container.read(pairingProvider.notifier).pair(code);
      final state = container.read(pairingProvider);
      expect(state.status, PairingStatus.error);
      expect(state.errorMessage, contains('Invalid pairing code'));
    });
  });
}

/// Encode a NIP-AB pairing URI (the shape a QR code carries).
String _encodeNipAbCode(String relayWsUrl) {
  return 'nostrpair://62287897da61e3fa294b4570575f7db8bea147d6631150f2e4656714c645fb1e'
      '?secret=abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789'
      '&relay=${Uri.encodeComponent(relayWsUrl)}&v=1';
}

/// Encode a credentials payload the same way the desktop app would.
String _encodePairingCode({
  String relayUrl = 'http://test:3000',
  String? pubkey,
  String? nsec,
}) {
  final json = <String, dynamic>{
    'relayUrl': relayUrl,
    // ignore: use_null_aware_elements
    if (pubkey != null) 'pubkey': pubkey,
    // ignore: use_null_aware_elements
    if (nsec != null) 'nsec': nsec,
  };
  return base64Url.encode(utf8.encode(jsonEncode(json)));
}

/// A fake [AuthNotifier] that records calls instead of touching secure storage.
class FakeAuthNotifier extends AsyncNotifier<AuthState>
    implements AuthNotifier {
  Community? lastCommunity;
  bool signedOut = false;

  @override
  Future<AuthState> build() async =>
      const AuthState(status: AuthStatus.unauthenticated);

  @override
  Future<void> signOut() async {
    signedOut = true;
    state = const AsyncData(AuthState(status: AuthStatus.unauthenticated));
  }

  @override
  Future<void> authenticateWithCommunity(Community community) async {
    lastCommunity = community;
    state = AsyncData(
      AuthState(status: AuthStatus.authenticated, community: community),
    );
  }
}

class _DisconnectingSocket extends PairingSocket {
  final void Function(Object? error) disconnectCallback;

  _DisconnectingSocket({required this.disconnectCallback})
    : super(
        wsUrl: 'ws://unused',
        ephemeralPrivkey:
            '09b3065e3570a3a4054660dccd66e12774a99a904fdb0ca02dbc6c3136249506',
        onMessage: (_) {},
        onDisconnected: (_) {},
      );

  @override
  Future<void> connect() async {
    disconnectCallback(Exception('Connection closed'));
  }
}

/// A [PairingSocket] that reaches the connected state without touching the
/// network, for exercising the NIP-AB flow past relay validation.
class _ConnectedSocket extends PairingSocket {
  _ConnectedSocket({
    required super.wsUrl,
    required super.ephemeralPrivkey,
    required super.onMessage,
    required super.onDisconnected,
  });

  @override
  Future<void> connect() async {}

  @override
  bool get isConnected => true;
}
