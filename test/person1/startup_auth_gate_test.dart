import 'package:wayhunter_mobile/app/navigation/wayhunter_shell.dart';
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wayhunter_mobile/app/bootstrap/foundation_services.dart';
import 'package:wayhunter_mobile/app/router/app_routes.dart';
import 'package:wayhunter_mobile/app/wayhunter_app.dart';
import 'package:wayhunter_mobile/core/auth/session_controller.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/storage/credential_store.dart';
import 'package:wayhunter_mobile/features/auth/data/identity_api.dart';
import 'package:wayhunter_mobile/features/auth/presentation/auth_flow.dart';
import 'package:wayhunter_mobile/features/auth/presentation/views/sign_in_screen.dart';
import 'package:wayhunter_mobile/shared/domain/models/navigation_refs.dart';

import 'wallet_balance_fixture.dart';

const _first = '2d9a7616-35c2-4ebf-a840-d7c69f5ad114';
const _second = 'dcae920f-4b98-43ab-9778-6aab01ae602f';
const _savedToken = 'synthetic-saved-token';

TransportResponse _json(int status, Object body) =>
    TransportResponse(status, utf8.encode(jsonEncode(body)));

class _Transport implements HttpTransport {
  final requests = <TransportRequest>[];
  String? _validatedBearer;
  FutureOr<TransportResponse> Function(TransportRequest) respond = (_) =>
      throw StateError('Unexpected network request');

  @override
  Future<TransportResponse> send(TransportRequest request) async {
    final path = request.uri.path;
    final bearer = request.headers['Authorization'];
    if (path == '/api/mobile/advertisements/active') return _json(200, []);
    // Dashboard reads follow startup verification and are outside the gate assertions.
    if (path == '/api/mobile/identity/me' &&
        bearer != null &&
        bearer == _validatedBearer) {
      return _json(200, {
        'userId': bearer == 'Bearer synthetic-second' ? _second : _first,
        'displayName': 'Synthetic visitor',
        'email': 'visitor@example.invalid',
      });
    }
    requests.add(request);
    final response = await respond(request);
    if (response.statusCode == 200 && path == '/api/mobile/identity/me') {
      _validatedBearer = bearer;
    } else if (response.statusCode == 200 &&
        path == '/api/mobile/identity/login') {
      final payload = jsonDecode(utf8.decode(response.bodyBytes)) as Map;
      _validatedBearer = 'Bearer ${payload['accessToken']}';
    }
    return response;
  }
}

class _Store implements CredentialStore {
  SessionCredential? value;
  Completer<SessionCredential?>? pendingRead;
  Future<void> Function()? beforeClear;
  bool failRead = false;
  bool failClear = false;
  int reads = 0;

  @override
  Future<SessionCredential?> read() async {
    reads++;
    if (failRead) throw const CredentialStorageException();
    return pendingRead == null ? value : await pendingRead!.future;
  }

  @override
  Future<void> clear() async {
    if (beforeClear case final wait?) await wait();
    if (failClear) throw const CredentialStorageException();
    value = null;
  }

  @override
  Future<void> write(SessionCredential credential) async => value = credential;
}

class _Harness {
  _Harness({bool saved = false}) {
    if (saved) {
      store.value = const SessionCredential(
        user: UserRef(_first),
        accessToken: _savedToken,
      );
    }
  }

  final store = _Store();
  final transport = _Transport();
  late final session = SessionController(store);
  late final api = ApiClient(
    baseUrl: Uri.https('example.invalid'),
    transport: transport,
    tokens: session,
    captureUnauthorizedHandler: session.captureUnauthorizedHandler,
  );

  Widget app({bool configured = true}) => FoundationServices(
    api: api,
    session: session,
    child: WayhunterApp.authenticated(apiConfigured: configured),
  );
}

Finder get _signIn => find.byType(SignInScreen);
Finder get _shell => find.byType(WayhunterAnimatedNavigationBar);

NavigatorState _navigator(WidgetTester tester) =>
    tester.state<NavigatorState>(find.byType(Navigator));

Future<void> _tap(WidgetTester tester, String label) async {
  final target = find.text(label).first;
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _login(WidgetTester tester, String email) async {
  final fields = find.byType(TextFormField);
  await tester.enterText(fields.first, email);
  await tester.enterText(fields.last, 'SyntheticPass42');
  await tester.tap(find.widgetWithText(FilledButton, 'Sign In'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'protected 401 ends the current session while 403 leaves the shell',
    (tester) async {
      final harness = _Harness(saved: true);
      var status = 403;
      harness.transport.respond = (request) {
        if (request.uri.path == '/api/mobile/identity/me') {
          return _json(200, {'userId': _first});
        }
        expect(request.headers['Authorization'], 'Bearer $_savedToken');
        return TransportResponse(status, const []);
      };
      await tester.pumpWidget(harness.app());
      await tester.pumpAndSettle();
      Future<Object?> read() => harness.api.request(ApiMethod.get, [
        'api',
        'mobile',
        'notifications',
      ], requiresSession: true);
      await expectLater(read(), throwsA(isA<ApiException>()));
      await tester.pumpAndSettle();
      expect(_shell, findsOneWidget);
      status = 401;
      await expectLater(read(), throwsA(isA<ApiException>()));
      await tester.pumpAndSettle();
      expect(_shell, findsNothing);
      expect(_signIn, findsOneWidget);
      expect(find.text('Your session ended. Sign in again.'), findsOneWidget);
      expect(harness.store.value, isNull);
    },
  );

  test(
    'a delayed protected 401 cannot mark a replacement session rejected',
    () async {
      final harness = _Harness(saved: true);
      await harness.session.restore();
      final pending = Completer<TransportResponse>();
      harness.transport.respond = (_) => pending.future;
      final response = expectLater(
        harness.api.request(ApiMethod.get, [
          'api',
          'mobile',
          'notifications',
        ], requiresSession: true),
        throwsA(isA<ApiException>()),
      );
      await harness.session.authenticate(
        const SessionCredential(
          user: UserRef(_second),
          accessToken: _savedToken,
        ),
      );
      pending.complete(const TransportResponse(401, []));
      await response;
      expect(harness.session.currentSessionRejected, isFalse);
      expect(harness.session.state.user?.id, _second);
      expect(harness.store.value?.user.id, _second);
    },
  );

  test(
    'logout reports remote 204 and separately clears local credentials',
    () async {
      final harness = _Harness(saved: true);
      addTearDown(harness.session.dispose);
      await harness.session.restore();
      final revocation = Completer<TransportResponse>();
      harness.transport.respond = (_) => revocation.future;

      final result = AuthFlow.logout(IdentityApi(harness.api), harness.session);
      final request = harness.transport.requests.single;
      expect(request.method, ApiMethod.post);
      expect(request.uri.path, '/api/mobile/auth/logout');
      expect(request.headers['Authorization'], 'Bearer $_savedToken');
      expect(request.body, isNull);
      expect(harness.session.state.status, SessionStatus.authenticated);
      expect(harness.store.value?.user.id, _first);

      revocation.complete(const TransportResponse(204, []));
      expect(await result, isTrue);
      expect(harness.session.state.status, SessionStatus.signedOut);
      expect(harness.session.accessToken, isNull);
      expect(harness.store.value, isNull);
    },
  );

  test(
    'logout clears local credentials even when revocation loses the network',
    () async {
      final harness = _Harness(saved: true);
      addTearDown(harness.session.dispose);
      await harness.session.restore();
      harness.transport.respond = (_) => throw const TransportFailure();

      final revoked = await AuthFlow.logout(
        IdentityApi(harness.api),
        harness.session,
      );
      expect(
        harness.transport.requests.single.uri.path,
        '/api/mobile/auth/logout',
      );
      expect(revoked, isFalse);
      expect(harness.session.state.status, SessionStatus.signedOut);
      expect(harness.session.accessToken, isNull);
      expect(harness.store.value, isNull);
    },
  );

  for (final (status, revoked) in [
    (204, true),
    (503, false),
    (401, false),
    (null, false),
  ]) {
    test('pending logout must preserve a directly authenticated replacement '
        'session after ${status ?? 'network failure'}', () async {
      final harness = _Harness(saved: true);
      addTearDown(harness.session.dispose);
      await harness.session.restore();
      final revocation = Completer<TransportResponse>();
      harness.transport.respond = (_) => revocation.future;
      final logout = AuthFlow.logout(IdentityApi(harness.api), harness.session);
      expect(
        harness.transport.requests.single.uri.path,
        '/api/mobile/auth/logout',
      );

      const replacement = SessionCredential(
        user: UserRef(_second),
        accessToken: _savedToken,
      );
      await harness.session.authenticate(replacement);
      final replacementState = harness.session.state;
      expect(harness.store.value, same(replacement));
      if (status == null) {
        revocation.completeError(const TransportFailure());
      } else {
        revocation.complete(TransportResponse(status, const []));
      }
      expect(await logout, revoked);

      expect(harness.session.state, same(replacementState));
      expect(harness.session.currentSessionRejected, isFalse);
      expect(harness.store.value, same(replacement));
    });
  }

  test(
    'replacement credentials wait for an in-progress logout deletion',
    () async {
      final harness = _Harness(saved: true);
      addTearDown(harness.session.dispose);
      await harness.session.restore();
      final clearing = Completer<void>();
      final release = Completer<void>();
      harness.store.beforeClear = () {
        harness.store.beforeClear = null;
        clearing.complete();
        return release.future;
      };
      harness.transport.respond = (_) => const TransportResponse(204, []);
      final logout = AuthFlow.logout(IdentityApi(harness.api), harness.session);
      await clearing.future;
      expect(harness.session.state.status, SessionStatus.signedOut);

      const replacement = SessionCredential(
        user: UserRef(_second),
        accessToken: _savedToken,
      );
      final signIn = harness.session.authenticate(replacement);
      await Future<void>.delayed(Duration.zero);
      expect(harness.session.state.status, SessionStatus.signedOut);
      expect(harness.store.value?.user.id, _first);

      release.complete();
      expect(await logout, isTrue);
      await signIn;
      expect(harness.session.state.user?.id, _second);
      expect(harness.store.value, same(replacement));
    },
  );

  testWidgets('fresh installation restores once and opens Sign In', (
    tester,
  ) async {
    final harness = _Harness();
    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();
    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();
    expect(_signIn, findsOneWidget);
    expect(_shell, findsNothing);
    expect(harness.store.reads, 1);
    expect(harness.transport.requests, isEmpty);
  });

  testWidgets('missing API origin shows configuration unavailable', (
    tester,
  ) async {
    final harness = _Harness(saved: true);
    await tester.pumpWidget(harness.app(configured: false));
    await tester.pumpAndSettle();
    expect(find.text('Authentication is unavailable'), findsOneWidget);
    expect(_shell, findsNothing);
    expect(harness.store.reads, 0);
  });

  testWidgets('saved session waits for /me then enables Person 2 navigation', (
    tester,
  ) async {
    final harness = _Harness(saved: true);
    final verification = Completer<TransportResponse>();
    harness.transport.respond = (request) {
      if (request.uri.path == '/api/mobile/hunter/submissions') {
        expect(request.method, ApiMethod.get);
        expect(request.headers['Authorization'], 'Bearer $_savedToken');
        return _json(200, []);
      }
      if (request.uri.path == walletBalancePath) {
        expect(request.method, ApiMethod.get);
        expect(request.headers['Authorization'], 'Bearer $_savedToken');
        return walletBalanceResponse();
      }
      return verification.future;
    };
    await tester.pumpWidget(harness.app());
    await tester.pump();
    final request = harness.transport.requests.single;
    expect(request.method, ApiMethod.get);
    expect(request.uri.path, '/api/mobile/identity/me');
    expect(request.headers['Authorization'], 'Bearer $_savedToken');
    expect(_shell, findsNothing);

    verification.complete(_json(200, {'userId': _first}));
    await tester.pumpAndSettle();
    expect(_shell, findsOneWidget);
    await _tap(tester, 'Profile');
    await _tap(tester, 'Wallet');
    expect(find.text('$fixtureSpendableCoins'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await _tap(tester, 'My Hunts');
    expect(find.text('No hunts yet'), findsOneWidget);
    expect(harness.store.reads, 1);
  });

  for (final (description, response) in [
    ('rejected', const TransportResponse(401, [])),
    ('forbidden', const TransportResponse(403, [])),
    ('mismatched', _json(200, {'userId': _second})),
  ]) {
    testWidgets('$description credential is cleared before Sign In', (
      tester,
    ) async {
      final harness = _Harness(saved: true);
      harness.transport.respond = (_) => response;
      await tester.pumpWidget(harness.app());
      await tester.pumpAndSettle();
      expect(_signIn, findsOneWidget);
      expect(_shell, findsNothing);
      expect(harness.store.value, isNull);
      expect(harness.session.accessToken, isNull);
    });
  }

  testWidgets(
    'network failure keeps credentials and retries /me without rereading',
    (tester) async {
      final harness = _Harness(saved: true);
      harness.transport.respond = (_) => throw const TransportFailure();
      await tester.pumpWidget(harness.app());
      await tester.pumpAndSettle();
      expect(find.text('Could not verify your session'), findsOneWidget);
      expect(_shell, findsNothing);
      expect(harness.store.value?.accessToken, _savedToken);
      harness.transport.respond = (_) => _json(200, {'userId': _first});
      await _tap(tester, 'Retry');
      expect(_shell, findsOneWidget);
      expect(harness.store.reads, 1);
      expect(harness.transport.requests, hasLength(2));
    },
  );

  testWidgets('signed out named destinations never build protected screens', (
    tester,
  ) async {
    final harness = _Harness();
    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();

    for (final name in [
      AppRoutes.home,
      AppRoutes.hunter,
      AppRoutes.games,
      AppRoutes.traveller,
      AppRoutes.wallet,
      AppRoutes.myHunts,
      AppRoutes.myGames,
      AppRoutes.leaderboard,
      AppRoutes.profile,
    ]) {
      unawaited(_navigator(tester).pushNamed<void>(name));
      await tester.pumpAndSettle();
      expect(find.text('Sign in to access this page'), findsOneWidget);
      expect(_shell, findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(_signIn, findsOneWidget);
    }
  });

  testWidgets('login and logout replace history and isolate the next account', (
    tester,
  ) async {
    final harness = _Harness();
    harness.transport.respond = (request) {
      if (request.uri.path == '/api/mobile/hunter/places') {
        expect(request.method, ApiMethod.get);
        expect(request.headers['Authorization'], 'Bearer synthetic-first');
        return _json(200, []);
      }
      if (request.uri.path == '/api/mobile/auth/logout') {
        expect(request.headers['Authorization'], 'Bearer synthetic-first');
        return const TransportResponse(503, []);
      }
      expect(request.uri.path, '/api/mobile/identity/login');
      final first =
          jsonDecode(request.body!)['email'] == 'first@example.invalid';
      return _json(200, {
        'userId': first ? _first : _second,
        'accessToken': first ? 'synthetic-first' : 'synthetic-second',
        'expiresAtUtc': '2099-01-01T00:00:00Z',
      });
    };
    tester.binding.platformDispatcher.defaultRouteNameTestValue =
        AppRoutes.wallet;
    addTearDown(
      tester.binding.platformDispatcher.clearDefaultRouteNameTestValue,
    );
    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();
    expect(_signIn, findsOneWidget);
    expect(_shell, findsNothing);
    await _login(tester, 'first@example.invalid');
    expect(_shell, findsOneWidget);
    expect(harness.session.state.user?.id, _first);

    await _tap(tester, 'Location Hunter');
    final protectedNavigator = _navigator(tester);
    unawaited(protectedNavigator.pushNamed<void>(AppRoutes.profile));
    await tester.pumpAndSettle();
    expect(protectedNavigator.canPop(), isTrue);
    await _tap(tester, 'Sign out');
    expect(protectedNavigator.mounted, isFalse);
    expect(_signIn, findsOneWidget);
    expect(harness.store.value, isNull);
    expect(
      find.textContaining('Server revocation could not be confirmed'),
      findsOneWidget,
    );
    expect(_navigator(tester).canPop(), isFalse);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_shell, findsNothing);

    await _login(tester, 'second@example.invalid');
    expect(harness.session.state.user?.id, _second);
    expect(
      tester.widget<WayhunterAnimatedNavigationBar>(_shell).selectedIndex,
      0,
    );
    expect(find.text('Modules'), findsOneWidget);
    expect(_navigator(tester).canPop(), isFalse);
  });

  testWidgets('signing out during a pending secure read discards the restore', (
    tester,
  ) async {
    final harness = _Harness(saved: true);
    final restored = harness.store.value;
    final pending = harness.store.pendingRead = Completer<SessionCredential?>();
    await tester.pumpWidget(harness.app());
    await tester.pump();
    await tester.tap(find.text('Sign out'));
    await tester.pump();
    expect(_shell, findsNothing);
    pending.complete(restored);
    await tester.pumpAndSettle();
    expect(_signIn, findsOneWidget);
    expect(harness.store.value, isNull);
    expect(harness.transport.requests, isEmpty);
  });

  testWidgets(
    'Sign In waits for logout cleanup and a late A 401 leaves B signed in',
    (tester) async {
      final harness = _Harness(saved: true);
      final revocation = Completer<TransportResponse>();
      final oldRequest = Completer<TransportResponse>();
      harness.transport.respond = (request) => switch (request.uri.path) {
        '/api/mobile/identity/me' => _json(200, {'userId': _first}),
        '/api/mobile/notifications' => oldRequest.future,
        '/api/mobile/auth/logout' => revocation.future,
        '/api/mobile/identity/login' => _json(200, {
          'userId': _second,
          'accessToken': 'synthetic-second',
          'expiresAtUtc': '2099-01-01T00:00:00Z',
        }),
        _ => throw StateError('Unexpected route'),
      };
      await tester.pumpWidget(harness.app());
      await tester.pumpAndSettle();
      final oldResult = harness.api
          .request(ApiMethod.get, [
            'api',
            'mobile',
            'notifications',
          ], requiresSession: true)
          .then<Object?>((value) => value, onError: (Object error) => error);
      await _tap(tester, 'Profile');
      await tester.tap(find.text('Sign out'));
      await tester.pump();
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is CircularProgressIndicator &&
              widget.semanticsLabel == 'Clearing your session',
        ),
        findsOneWidget,
      );
      expect(_signIn, findsNothing);
      expect(_shell, findsNothing);

      final release = Completer<void>();
      harness.store.beforeClear = () => release.future;
      revocation.complete(const TransportResponse(204, []));
      await tester.pump();
      expect(harness.session.state.status, SessionStatus.signedOut);
      expect(harness.store.value?.user.id, _first);
      expect(_signIn, findsNothing);
      harness.store.beforeClear = null;
      release.complete();
      await tester.pumpAndSettle();
      expect(_signIn, findsOneWidget);
      expect(harness.store.value, isNull);
      expect(
        find.textContaining('Server revocation could not be confirmed'),
        findsNothing,
      );

      await _login(tester, 'second@example.invalid');
      oldRequest.complete(const TransportResponse(401, []));
      expect(
        await oldResult,
        isA<ApiException>().having((error) => error.statusCode, 'status', 401),
      );
      await tester.pumpAndSettle();
      expect(_shell, findsOneWidget);
      expect(harness.session.state.user?.id, _second);
      expect(harness.session.currentSessionRejected, isFalse);
      expect(harness.store.value?.user.id, _second);
    },
  );

  testWidgets('signing out during /me ignores its late success', (
    tester,
  ) async {
    final harness = _Harness(saved: true);
    final verification = Completer<TransportResponse>();
    harness.transport.respond = (request) => request.method == ApiMethod.get
        ? verification.future
        : const TransportResponse(204, []);
    await tester.pumpWidget(harness.app());
    await tester.pump();
    await _tap(tester, 'Sign out');
    verification.complete(_json(200, {'userId': _first}));
    await tester.pumpAndSettle();
    expect(_signIn, findsOneWidget);
    expect(_shell, findsNothing);
    expect(harness.store.value, isNull);
    expect(harness.transport.requests, hasLength(2));
  });

  testWidgets('secure read failure is explicit and recoverable', (
    tester,
  ) async {
    final harness = _Harness();
    harness.store.failRead = true;
    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();
    expect(find.text('Could not read secure session storage'), findsOneWidget);
    expect(_shell, findsNothing);
    harness.store.failRead = false;
    await _tap(tester, 'Retry');
    expect(_signIn, findsOneWidget);
    expect(harness.store.reads, 2);
  });

  testWidgets(
    'failed durable logout hides the shell and requires a clear retry',
    (tester) async {
      final harness = _Harness(saved: true);
      harness.transport.respond = (request) => request.method == ApiMethod.get
          ? _json(200, {'userId': _first})
          : const TransportResponse(204, []);
      await tester.pumpWidget(harness.app());
      await tester.pumpAndSettle();
      await _tap(tester, 'Profile');
      harness.store.failClear = true;
      await _tap(tester, 'Sign out');
      expect(
        find.text('Could not clear secure session storage'),
        findsOneWidget,
      );
      expect(_signIn, findsNothing);
      expect(_shell, findsNothing);
      expect(harness.session.accessToken, isNull);
      expect(harness.store.value, isNotNull);
      harness.store.failClear = false;
      await _tap(tester, 'Retry');
      expect(harness.store.value, isNull);
      expect(_signIn, findsOneWidget);
      expect(harness.transport.requests, hasLength(2));
    },
  );
}
