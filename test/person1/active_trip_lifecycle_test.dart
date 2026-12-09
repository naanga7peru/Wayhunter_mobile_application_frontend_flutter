import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wayhunter_mobile/app/bootstrap/bootstrap.dart';
import 'package:wayhunter_mobile/app/bootstrap/foundation_services.dart';
import 'package:wayhunter_mobile/app/router/app_routes.dart';
import 'package:wayhunter_mobile/app/wayhunter_app.dart';
import 'package:wayhunter_mobile/core/auth/session_controller.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/storage/credential_store.dart';
import 'package:wayhunter_mobile/features/traveller/active_trip/data/current_trip_session_discovery.dart';
import 'package:wayhunter_mobile/features/traveller/active_trip/data/trip_recovery_store.dart';
import 'package:wayhunter_mobile/features/traveller/active_trip/data/trip_sessions_api.dart';
import 'package:wayhunter_mobile/features/traveller/active_trip/domain/trip_session.dart';
import 'package:wayhunter_mobile/shared/domain/models/navigation_refs.dart';

import 'wallet_balance_fixture.dart';

const _planId = '10000000-0000-0000-0000-000000000001';
const _sessionId = '10000000-0000-0000-0000-000000000002';
const _owner = '10000000-0000-0000-0000-000000000003';
const _other = '10000000-0000-0000-0000-000000000004';
const _planPath = '/api/mobile/trip-plans/$_planId';
const _startPath = '/api/mobile/trips/$_planId/sessions';
const _sessionPath = '$_startPath/$_sessionId';
const _currentSessionPath = '$_startPath/current';
const _hazardsPath = '/api/mobile/trips/$_planId/hazards';
const _args = ActiveTripArgs(
  plan: TripPlanRef(_planId),
  session: TripSessionRef(_sessionId),
);

TransportResponse _json(Object value) =>
    TransportResponse(200, utf8.encode(jsonEncode(value)));

Map<String, Object?> _session(int status) => {
  'tripPlanId': _planId,
  'sessionId': _sessionId,
  'status': status,
  'startedAtUtc': '2026-11-27T01:00:00+00:00',
  'finishedAtUtc': status == 3 ? '2026-11-27T03:00:00+00:00' : null,
};

Map<String, Object?> _plan() => {
  'tripPlanId': _planId,
  'tripName': 'Synthetic live trip',
  'startDate': '2026-11-27',
  'endDate': '2026-11-28',
  'budgetLkr': 6000,
  'vehicleType': 'Van',
  'headcount': 2,
  'rowVersion': 'AAAAAAAAAAE=',
  'stops': [],
};

class _Store implements CredentialStore {
  SessionCredential? data = const SessionCredential(
    user: UserRef(_owner),
    accessToken: 'synthetic-session-owner',
  );
  @override
  Future<SessionCredential?> read() async => data;
  @override
  Future<void> write(SessionCredential credential) async => data = credential;
  @override
  Future<void> clear() async => data = null;
}

class _RecoveryStore implements TripRecoveryStore {
  final values = <(String, String), String>{};
  bool failWrites = false;
  bool failDeletes = false;
  bool deleteBeforeFailure = false;
  Future<void>? pendingDelete;
  void Function()? onDelete;

  @override
  Future<String?> read(String owner, String trip) async =>
      values[(owner, trip)];

  @override
  Future<void> write(String owner, String trip, String? pending) async {
    if (pending == null) {
      if (failDeletes && !deleteBeforeFailure) {
        throw const ApiException(ApiError.unavailable);
      }
      values.remove((owner, trip));
      onDelete?.call();
      await pendingDelete;
      if (failDeletes) throw const ApiException(ApiError.unavailable);
    } else {
      if (failWrites) throw const ApiException(ApiError.unavailable);
      values[(owner, trip)] = pending;
    }
  }
}

class _Transport implements HttpTransport {
  final requests = <TransportRequest>[];
  late FutureOr<TransportResponse> Function(TransportRequest) handle;

  @override
  Future<TransportResponse> send(TransportRequest request) async {
    requests.add(request);
    return handle(request);
  }
}

class _FakeDiscovery implements CurrentTripSessionDiscovery {
  _FakeDiscovery(this.respond);

  final FutureOr<TripSession?> Function(TripPlanRef) respond;
  final requests = <TripPlanRef>[];

  @override
  Future<TripSession?> find(TripPlanRef plan) async {
    requests.add(plan);
    return respond(plan);
  }
}

class _Harness {
  _Harness({
    this.notifyUnauthorized = false,
    this.timeout = const Duration(seconds: 1),
  });

  final bool notifyUnauthorized;
  final Duration timeout;
  final transport = _Transport();
  final store = _Store();
  late final session = SessionController(store);
  late final api = ApiClient(
    baseUrl: Uri.https('example.invalid'),
    tokens: session,
    transport: transport,
    timeout: timeout,
    captureUnauthorizedHandler: notifyUnauthorized
        ? session.captureUnauthorizedHandler
        : null,
  );

  void mock(
    FutureOr<TransportResponse> Function(TransportRequest) respond, {
    bool handleHazards = false,
  }) {
    transport.handle = (request) {
      if (!handleHazards &&
          request.method == ApiMethod.get &&
          request.uri.path == _hazardsPath) {
        return _json([]);
      }
      return switch (request.uri.path) {
        '/api/mobile/identity/me' => _json({
          'userId':
              request.headers['Authorization'] ==
                  'Bearer synthetic-other-account'
              ? _other
              : _owner,
          'displayName': 'Synthetic visitor',
          'email': 'visitor@example.invalid',
        }),
        '/api/mobile/advertisements/active' => _json([]),
        walletBalancePath => walletBalanceResponse(),
        '/api/mobile/auth/logout' => const TransportResponse(204, []),
        '/api/mobile/identity/login' => _loginResponse(request),
        _planPath =>
          request.headers['Authorization'] == 'Bearer synthetic-session-owner'
              ? _json(_plan())
              : const TransportResponse(404, []),
        _ => respond(request),
      };
    };
  }

  TransportResponse _loginResponse(TransportRequest request) {
    final sameOwner =
        jsonDecode(request.body!)['email'] == 'visitor@example.invalid';
    return _json({
      'userId': sameOwner ? _owner : _other,
      'accessToken': sameOwner
          ? 'synthetic-session-owner'
          : 'synthetic-other-account',
      'expiresAtUtc': '2099-01-01T00:00:00Z',
    });
  }

  Future<void> open(
    WidgetTester tester, {
    TripRecoveryStore? recoveryStore,
    CurrentTripSessionDiscovery? discovery,
  }) async {
    await tester.pumpWidget(
      FoundationServices(
        api: api,
        session: session,
        tripRecovery: recoveryStore,
        tripSessionDiscovery: discovery,
        child: const WayhunterApp.authenticated(apiConfigured: true),
      ),
    );
    await tester.pumpAndSettle();
  }

  List<TransportRequest> get lifecycle => transport.requests
      .where((r) => r.uri.path.startsWith(_startPath))
      .toList();
}

Matcher _apiError(ApiError kind) =>
    isA<ApiException>().having((error) => error.kind, 'kind', kind);

const _ownerCredential = SessionCredential(
  user: UserRef(_owner),
  accessToken: 'synthetic-session-owner',
);
const _otherCredential = SessionCredential(
  user: UserRef(_other),
  accessToken: 'synthetic-other-account',
);

NavigatorState _navigator(WidgetTester tester) =>
    tester.state<NavigatorState>(find.byType(Navigator));

Future<void> _tap(WidgetTester tester, String label) async {
  final target = find.text(label).first;
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _openPlan(
  WidgetTester tester, {
  String planId = _planId,
  bool settle = true,
}) async {
  unawaited(
    _navigator(
      tester,
    ).pushNamed<void>(AppRoutes.tripPlan, arguments: TripPlanRef(planId)),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }
}

Future<void> _openProfile(WidgetTester tester) async {
  unawaited(_navigator(tester).pushNamed<void>(AppRoutes.profile));
  await tester.pumpAndSettle();
}

Future<void> _signOutFromProfile(WidgetTester tester) async {
  await _openProfile(tester);
  await tester.tap(find.byTooltip('Settings'));
  await tester.pumpAndSettle();
  await _tap(tester, 'Sign out');
}

Future<void> _signIn(
  WidgetTester tester, {
  required String email,
  required String password,
}) async {
  final fields = find.byType(TextFormField);
  expect(fields, findsNWidgets(2));
  await tester.enterText(fields.first, email);
  await tester.enterText(fields.last, password);
  tester.view.resetViewInsets();
  await tester.pumpAndSettle();
  final signIn = find.widgetWithText(FilledButton, 'Sign In');
  await tester.ensureVisible(signIn);
  await tester.tap(signIn);
  await tester.pumpAndSettle();
}

Future<void> _scrollToActiveText(WidgetTester tester, String text) async {
  final list = find.byType(ListView).first;
  final scrollable = find
      .descendant(of: list, matching: find.byType(Scrollable))
      .first;
  await tester.scrollUntilVisible(
    find.text(text),
    150,
    scrollable: scrollable,
    maxScrolls: 10,
  );
}

Future<void> _openActive(
  WidgetTester tester, [
  ActiveTripArgs args = _args,
]) async {
  unawaited(
    _navigator(tester).pushNamed<void>(AppRoutes.activeTrip, arguments: args),
  );
  await tester.pumpAndSettle();
}

Finder _recoveryIdField() => find.descendant(
  of: find.byType(AlertDialog),
  matching: find.byType(TextFormField),
);

Future<void> _recoverManually(WidgetTester tester) async {
  await _tap(tester, 'Recover with session ID');
  await tester.enterText(_recoveryIdField(), '  $_sessionId  ');
  await _tap(tester, 'Check session');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'discovery flag defaults off and keeps the existing saved trip UI',
    (tester) async {
      expect(const AppConfig().enableTripSessionDiscovery, isFalse);
      expect(AppConfig.fromEnvironment().enableTripSessionDiscovery, isFalse);
      final h = _Harness();
      h.mock((request) => fail('Unexpected request: ${request.uri.path}'));
      await h.open(tester);
      await _openPlan(tester);
      expect(find.text('Start trip'), findsOneWidget);
      expect(find.text('Recover with session ID'), findsOneWidget);
      expect(find.text('Checking trip status…'), findsNothing);
      expect(h.lifecycle, isEmpty);
    },
  );

  for (final (status, label) in [(1, 'Active'), (2, 'Paused')]) {
    testWidgets('discovery opens the same $label session with a GET', (
      tester,
    ) async {
      final h = _Harness();
      final discovery = _FakeDiscovery(
        (_) => TripSession.fromJson(_session(status)),
      );
      h.mock((request) {
        expect(request.method, ApiMethod.get);
        expect(request.uri.path, '$_sessionPath/recover');
        return _json(_session(status));
      });
      await h.open(tester, discovery: discovery);
      await _openPlan(tester);
      expect(discovery.requests.single.id, _planId);
      expect(find.text('Start trip'), findsNothing);
      expect(find.text('Recover with session ID'), findsOneWidget);
      await _tap(tester, 'Open trip');
      expect(find.text(label), findsOneWidget);
      expect(h.lifecycle.single.method, ApiMethod.get);
    });
  }

  testWidgets(
    'discovery finds an open session again after the owner signs in',
    (tester) async {
      final h = _Harness();
      final discovery = _FakeDiscovery(
        (_) => TripSession.fromJson(_session(1)),
      );
      h.mock((request) {
        expect(request.method, ApiMethod.get);
        expect(request.uri.path, '$_sessionPath/recover');
        return _json(_session(1));
      });
      await h.open(tester, discovery: discovery);
      await _openPlan(tester);
      _navigator(tester).pop();
      await tester.pumpAndSettle();
      await _signOutFromProfile(tester);
      await _signIn(
        tester,
        email: 'visitor@example.invalid',
        password: 'SyntheticPass42',
      );

      await _openPlan(tester);
      expect(discovery.requests.map((plan) => plan.id), [_planId, _planId]);
      await _tap(tester, 'Open trip');
      expect(find.text('Active'), findsOneWidget);
      expect(h.lifecycle.single.method, ApiMethod.get);
    },
  );

  testWidgets(
    'discovery keeps Start unavailable while loading, then allows one explicit Start on null',
    (tester) async {
      final h = _Harness();
      final pendingDiscovery = Completer<TripSession?>();
      final pendingStart = Completer<TransportResponse>();
      h.mock((request) {
        if (request.uri.path == _startPath) {
          expect(request.method, ApiMethod.post);
          return pendingStart.future;
        }
        expect(request.uri.path, '$_sessionPath/recover');
        expect(request.method, ApiMethod.get);
        return _json(_session(1));
      });
      await h.open(
        tester,
        discovery: _FakeDiscovery((_) => pendingDiscovery.future),
      );
      await _openPlan(tester, settle: false);
      expect(find.text('Checking trip status…'), findsOneWidget);
      expect(find.text('Start trip'), findsNothing);
      expect(find.text('Recover with session ID'), findsOneWidget);
      expect(h.lifecycle, isEmpty);
      pendingDiscovery.complete(null);
      await tester.pumpAndSettle();
      final start = find.text('Start trip');
      expect(start, findsOneWidget);
      expect(h.lifecycle, isEmpty);
      await tester.tap(start);
      await tester.tap(start);
      await tester.pump();
      expect(h.lifecycle, hasLength(1));
      pendingStart.complete(_json(_session(1)));
      await tester.pumpAndSettle();
      expect(find.text('Active'), findsOneWidget);
      expect(
        h.lifecycle.where((request) => request.method == ApiMethod.post),
        hasLength(1),
      );
    },
  );

  testWidgets(
    'HTTP discovery retries a network failure and never starts a trip',
    (tester) async {
      final h = _Harness();
      var attempts = 0;
      h.mock((request) {
        expect(request.uri.path, _currentSessionPath);
        expect(request.method, ApiMethod.get);
        expect(
          request.headers['Authorization'],
          'Bearer synthetic-session-owner',
        );
        expect(request.body, isNull);
        if (++attempts == 1) throw const TransportFailure();
        return _json({'session': null});
      });
      await h.open(tester, discovery: HttpCurrentTripSessionDiscovery(h.api));
      await _openPlan(tester);
      expect(
        find.text('Could not reach the trip service. Check your connection.'),
        findsOneWidget,
      );
      expect(find.text('Start trip'), findsNothing);
      expect(find.text('Recover with session ID'), findsOneWidget);
      await tester.tap(find.text('Retry trip status'));
      await tester.pumpAndSettle();
      expect(attempts, 2);
      expect(find.text('Start trip'), findsOneWidget);
      expect(h.lifecycle.map((request) => request.method), [
        ApiMethod.get,
        ApiMethod.get,
      ]);
    },
  );

  for (final (code, message) in [
    (
      404,
      'This session could not be recovered. It may have ended or is no longer available.',
    ),
    (
      503,
      'The trip service is unavailable. Try recovering when it is back online.',
    ),
  ]) {
    testWidgets(
      'HTTP discovery $code leaves Start unavailable and preserves manual recovery',
      (tester) async {
        final h = _Harness();
        h.mock(
          (request) => switch (request.uri.path) {
            _currentSessionPath => TransportResponse(code, const []),
            '$_sessionPath/recover' => _json(_session(1)),
            _ => fail('Unexpected request: ${request.uri.path}'),
          },
        );
        await h.open(tester, discovery: HttpCurrentTripSessionDiscovery(h.api));
        await _openPlan(tester);
        expect(find.text(message), findsOneWidget);
        expect(find.text('Start trip'), findsNothing);
        await _recoverManually(tester);
        expect(find.text('Active'), findsOneWidget);
        expect(h.lifecycle.map((request) => request.method), [
          ApiMethod.get,
          ApiMethod.get,
        ]);
      },
    );
  }

  testWidgets('HTTP discovery 401 uses the existing sign-in expiry flow', (
    tester,
  ) async {
    final h = _Harness(notifyUnauthorized: true);
    h.mock((request) {
      expect(request.uri.path, _currentSessionPath);
      return const TransportResponse(401, []);
    });
    await h.open(tester, discovery: HttpCurrentTripSessionDiscovery(h.api));
    await _openPlan(tester);
    expect(find.text('Your session ended. Sign in again.'), findsOneWidget);
    expect(h.session.state.status, SessionStatus.expired);
    expect(h.lifecycle.single.method, ApiMethod.get);
  });

  for (final (status, label) in [(1, 'Active'), (2, 'Paused')]) {
    testWidgets(
      'pending Start discovers and confirms the same $label session',
      (tester) async {
        final h = _Harness();
        final store = _RecoveryStore()
          ..values[(_owner, _planId)] = pendingTripStart;
        final confirmation = Completer<TransportResponse>();
        h.mock((request) {
          expect(request.method, ApiMethod.get);
          expect(
            request.headers['Authorization'],
            'Bearer synthetic-session-owner',
          );
          expect(store.values[(_owner, _planId)], pendingTripStart);
          return switch (request.uri.path) {
            _currentSessionPath => _json({'session': _session(status)}),
            '$_sessionPath/recover' => confirmation.future,
            _ => fail('Unexpected lifecycle request'),
          };
        });
        await h.open(
          tester,
          discovery: HttpCurrentTripSessionDiscovery(h.api),
          recoveryStore: store,
        );
        await _openPlan(tester, settle: false);
        expect(h.lifecycle.map((r) => r.uri.path), [
          _currentSessionPath,
          '$_sessionPath/recover',
        ]);
        expect(store.values[(_owner, _planId)], pendingTripStart);
        expect(find.text('Active Trip'), findsNothing);
        final start = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Start trip'),
        );
        expect(start.onPressed, isNull);

        confirmation.complete(_json(_session(status)));
        await tester.pumpAndSettle();
        expect(find.text('Active Trip'), findsOneWidget);
        expect(find.text(label), findsOneWidget);
        expect(store.values, isEmpty);
        expect(h.lifecycle, hasLength(2));
      },
    );
  }

  for (final (label, response, message) in [
    ('empty', _json({'session': null}), 'No open session was verified'),
    (
      '401',
      const TransportResponse(401, []),
      'Your session ended. Sign in again.',
    ),
    (
      '404',
      const TransportResponse(404, []),
      'This session could not be recovered',
    ),
    (
      '503',
      const TransportResponse(503, []),
      'The trip service is unavailable',
    ),
    ('malformed', const TransportResponse(200, [123]), 'invalid trip session'),
    (
      'another trip',
      _json({
        'session': {..._session(1), 'tripPlanId': _other},
      }),
      'invalid trip session',
    ),
  ]) {
    testWidgets('pending Start stays unresolved after $label discovery', (
      tester,
    ) async {
      final h = _Harness(notifyUnauthorized: true);
      final store = _RecoveryStore()
        ..values[(_owner, _planId)] = pendingTripStart;
      h.mock((request) {
        expect(request.uri.path, _currentSessionPath);
        expect(request.method, ApiMethod.get);
        return response;
      });
      await h.open(
        tester,
        discovery: HttpCurrentTripSessionDiscovery(h.api),
        recoveryStore: store,
      );
      await _openPlan(tester);
      expect(store.values[(_owner, _planId)], pendingTripStart);
      expect(find.textContaining(message), findsOneWidget);
      expect(find.text('Active Trip'), findsNothing);
      expect(h.lifecycle, hasLength(1));
      if (label != '401') {
        expect(find.text('Retry trip status'), findsOneWidget);
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Start trip'),
              )
              .onPressed,
          isNull,
        );
      }
    });
  }

  testWidgets(
    'pending Start timeout retries discovery and a mismatched recovery keeps it blocked',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(800, 1000);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final h = _Harness();
      final store = _RecoveryStore()
        ..values[(_owner, _planId)] = pendingTripStart;
      final missing = Completer<TransportResponse>();
      var lookups = 0;
      h.mock((request) {
        expect(request.method, ApiMethod.get);
        return switch (request.uri.path) {
          _currentSessionPath =>
            ++lookups == 1 ? missing.future : _json({'session': _session(1)}),
          '$_sessionPath/recover' => _json({
            ..._session(1),
            'sessionId': _other,
          }),
          _ => fail('Unexpected lifecycle request'),
        };
      });
      await h.open(
        tester,
        discovery: HttpCurrentTripSessionDiscovery(h.api),
        recoveryStore: store,
      );
      await _openPlan(tester, settle: false);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.textContaining('Check your connection'), findsOneWidget);
      expect(store.values[(_owner, _planId)], pendingTripStart);
      await _tap(tester, 'Retry trip status');
      expect(h.lifecycle.map((r) => r.uri.path), [
        _currentSessionPath,
        _currentSessionPath,
        '$_sessionPath/recover',
      ]);
      expect(find.textContaining('invalid trip session'), findsOneWidget);
      expect(store.values[(_owner, _planId)], pendingTripStart);
      expect(find.text('Active Trip'), findsNothing);
      missing.complete(_json({'session': null}));
    },
  );

  for (final replace in [false, true]) {
    testWidgets(
      'late Start confirmation is dropped after ${replace ? 'account switch' : 'logout'}',
      (tester) async {
        final h = _Harness();
        final store = _RecoveryStore()
          ..values[(_owner, _planId)] = pendingTripStart;
        final confirmation = Completer<TransportResponse>();
        h.mock((request) {
          expect(request.method, ApiMethod.get);
          return switch (request.uri.path) {
            _currentSessionPath => _json({'session': _session(1)}),
            '$_sessionPath/recover' => confirmation.future,
            _ => fail('Unexpected lifecycle request'),
          };
        });
        await h.open(
          tester,
          discovery: HttpCurrentTripSessionDiscovery(h.api),
          recoveryStore: store,
        );
        await _openPlan(tester, settle: false);
        expect(h.lifecycle, hasLength(2));
        if (replace) {
          await h.session.authenticate(_otherCredential);
        } else {
          await h.session.clear();
        }
        confirmation.complete(_json(_session(1)));
        await tester.pumpAndSettle();
        expect(find.text('Active Trip'), findsNothing);
        expect(store.values, {(_owner, _planId): pendingTripStart});
        expect(h.lifecycle, hasLength(2));
      },
    );
  }

  testWidgets(
    'lost Start on the open plan triggers discovery without a second POST',
    (tester) async {
      final h = _Harness();
      final store = _RecoveryStore();
      var lookups = 0;
      h.mock((request) {
        switch (request.uri.path) {
          case _currentSessionPath:
            expect(request.method, ApiMethod.get);
            return _json({'session': ++lookups == 1 ? null : _session(1)});
          case _startPath:
            expect(request.method, ApiMethod.post);
            expect(store.values[(_owner, _planId)], pendingTripStart);
            throw const TransportFailure();
          case '$_sessionPath/recover':
            expect(request.method, ApiMethod.get);
            expect(store.values[(_owner, _planId)], pendingTripStart);
            return _json(_session(1));
          default:
            fail('Unexpected lifecycle request');
        }
      });
      await h.open(
        tester,
        discovery: HttpCurrentTripSessionDiscovery(h.api),
        recoveryStore: store,
      );
      await _openPlan(tester);
      await _tap(tester, 'Start trip');
      expect(find.text('Active Trip'), findsOneWidget);
      expect(store.values, isEmpty);
      expect(h.lifecycle.map((r) => r.method), [
        ApiMethod.get,
        ApiMethod.post,
        ApiMethod.get,
        ApiMethod.get,
      ]);
    },
  );

  testWidgets(
    'disposed pending-Start screen cannot use a late discovery result',
    (tester) async {
      final h = _Harness();
      final store = _RecoveryStore()
        ..values[(_owner, _planId)] = pendingTripStart;
      final discovery = Completer<TransportResponse>();
      h.mock((request) {
        expect(request.uri.path, _currentSessionPath);
        expect(request.method, ApiMethod.get);
        return discovery.future;
      });
      await h.open(
        tester,
        discovery: HttpCurrentTripSessionDiscovery(h.api),
        recoveryStore: store,
      );
      await _openPlan(tester, settle: false);
      await tester.pageBack();
      await tester.pumpAndSettle();
      discovery.complete(_json({'session': _session(1)}));
      await tester.pumpAndSettle();
      expect(find.text('Active Trip'), findsNothing);
      expect(store.values[(_owner, _planId)], pendingTripStart);
      expect(h.lifecycle, hasLength(1));
    },
  );

  for (final marker in [pendingTripStart, _sessionId]) {
    testWidgets(
      'discovery preserves the pending ${marker == pendingTripStart ? 'Start' : 'Finish'} guard',
      (tester) async {
        final h = _Harness();
        final store = _RecoveryStore()..values[(_owner, _planId)] = marker;
        h.mock((request) {
          expect(request.method, ApiMethod.get);
          expect(request.uri.path, '$_sessionPath/recover');
          return _json(_session(1));
        });
        await h.open(
          tester,
          discovery: _FakeDiscovery((_) => null),
          recoveryStore: store,
        );
        await _openPlan(tester);
        expect(store.values[(_owner, _planId)], marker);
        expect(h.lifecycle, isEmpty);
        if (marker == pendingTripStart) {
          final start = tester.widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Start trip'),
          );
          expect(start.onPressed, isNull);
          await _recoverManually(tester);
        } else {
          expect(find.text('Start trip'), findsNothing);
          await _tap(tester, 'Recover trip');
        }
        expect(find.text('Active'), findsOneWidget);
        expect(h.lifecycle.single.uri.path, '$_sessionPath/recover');
      },
    );
  }

  test(
    'HTTP discovery requires an explicit envelope and validates the returned session',
    () async {
      final h = _Harness();
      await h.session.restore();
      final api = TripSessionsApi(
        h.api,
        h.session,
        discovery: HttpCurrentTripSessionDiscovery(h.api),
      );
      for (final value in [
        null,
        <String, Object?>{},
        {'session': _session(3)},
        {
          'session': {..._session(1), 'tripPlanId': _other},
        },
      ]) {
        h.mock((_) => TransportResponse(200, utf8.encode(jsonEncode(value))));
        await expectLater(
          api.discoverCurrent(_args.plan),
          throwsA(_apiError(ApiError.invalidResponse)),
        );
      }
      h.mock((_) => const TransportResponse(204, []));
      await expectLater(
        api.discoverCurrent(_args.plan),
        throwsA(_apiError(ApiError.invalidResponse)),
      );
      h.mock((_) => _json({'session': null}));
      expect(await api.discoverCurrent(_args.plan), isNull);
      h.mock((_) => _json({'session': _session(2)}));
      expect(
        (await api.discoverCurrent(_args.plan))?.reference.session.id,
        _sessionId,
      );
      expect(
        h.lifecycle.map((request) => request.method),
        everyElement(ApiMethod.get),
      );
    },
  );

  test(
    'late discovery after logout or account switch cannot update a new session adapter',
    () async {
      for (final switchAccount in [false, true]) {
        final h = _Harness();
        await h.session.restore();
        final pending = Completer<TripSession?>();
        final old = TripSessionsApi(
          h.api,
          h.session,
          discovery: _FakeDiscovery((_) => pending.future),
        );
        final response = old.discoverCurrent(_args.plan);
        final rejected = expectLater(
          response,
          throwsA(_apiError(ApiError.unauthorized)),
        );
        await h.session.clear();
        if (switchAccount) await h.session.authenticate(_otherCredential);
        pending.complete(TripSession.fromJson(_session(1)));
        await rejected;
        expect(old.known(_args.plan), isNull);
        if (switchAccount) {
          final replacement = TripSessionsApi(
            h.api,
            h.session,
            discovery: _FakeDiscovery((_) => null),
          );
          expect(await replacement.discoverCurrent(_args.plan), isNull);
          expect(replacement.known(_args.plan), isNull);
        }
      }
    },
  );

  testWidgets(
    'changing saved trips discards a late discovery for the previous plan',
    (tester) async {
      final h = _Harness();
      final pending = Completer<TripSession?>();
      final discovery = _FakeDiscovery(
        (plan) => plan.id == _planId ? pending.future : null,
      );
      h.mock((request) {
        expect(request.uri.path, '/api/mobile/trip-plans/$_other');
        return _json({
          ..._plan(),
          'tripPlanId': _other,
          'tripName': 'Other trip',
        });
      });
      await h.open(tester, discovery: discovery);
      await _openPlan(tester, settle: false);
      expect(find.text('Checking trip status…'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await _openPlan(tester, planId: _other);
      expect(find.text('Other trip'), findsOneWidget);
      expect(find.text('Start trip'), findsOneWidget);
      pending.complete(TripSession.fromJson(_session(1)));
      await tester.pumpAndSettle();
      expect(find.text('Open trip'), findsNothing);
      expect(find.text('Start trip'), findsOneWidget);
      expect(discovery.requests.map((plan) => plan.id), [_planId, _other]);
      expect(h.lifecycle, isEmpty);
    },
  );

  testWidgets(
    'Start 401 expires the session and the same owner can start after signing in',
    (tester) async {
      final h = _Harness(notifyUnauthorized: true);
      final store = _RecoveryStore();
      var attempts = 0;
      h.mock((request) {
        if (request.uri.path == '$_sessionPath/recover') {
          return _json(_session(1));
        }
        expect(request.uri.path, _startPath);
        expect(request.method, ApiMethod.post);
        expect(store.values[(_owner, _planId)], pendingTripStart);
        return ++attempts == 1
            ? const TransportResponse(401, [])
            : _json(_session(1));
      });
      await h.open(tester, recoveryStore: store);
      await _openPlan(tester);
      await _tap(tester, 'Start trip');
      expect(find.text('Your session ended. Sign in again.'), findsOneWidget);
      expect(h.session.state.status, SessionStatus.expired);
      expect(h.store.data, isNull);
      expect(store.values, isEmpty);

      await _signIn(
        tester,
        email: 'visitor@example.invalid',
        password: 'SyntheticPass42',
      );
      expect(h.session.state.user?.id, _owner);
      await _openPlan(tester);
      expect(find.text('Recover with session ID'), findsOneWidget);
      await _tap(tester, 'Start trip');
      expect(find.text('Active Trip'), findsOneWidget);
      expect(attempts, 2);
    },
  );

  for (final (status, name, action) in [
    (1, 'Active', 'Pause trip'),
    (2, 'Paused', 'Resume trip'),
  ]) {
    testWidgets('saved trip with no cached session can recover $name', (
      tester,
    ) async {
      final h = _Harness();
      h.mock((request) {
        expect(request.method, ApiMethod.get);
        expect(request.uri.path, '$_sessionPath/recover');
        expect(
          request.headers['Authorization'],
          'Bearer synthetic-session-owner',
        );
        expect(request.body, isNull);
        return _json(_session(status));
      });
      await h.open(tester);
      await _openPlan(tester);
      expect(find.text('Recover with session ID'), findsOneWidget);
      expect(h.lifecycle, isEmpty);

      final before = h.transport.requests.length;
      await _recoverManually(tester);
      expect(find.text('Active Trip'), findsOneWidget);
      expect(find.text(name), findsOneWidget);
      expect(find.text(action), findsOneWidget);
      expect(h.lifecycle, hasLength(1));
      expect(
        h.transport.requests.skip(before).map((request) => request.method),
        everyElement(ApiMethod.get),
      );
    });
  }

  testWidgets('manual recovery validates empty and malformed session IDs', (
    tester,
  ) async {
    final h = _Harness();
    h.mock((_) => fail('Invalid input must not send a request.'));
    await h.open(tester);
    await _openPlan(tester);
    final before = h.transport.requests.length;
    await _tap(tester, 'Recover with session ID');
    await _tap(tester, 'Check session');
    expect(find.text('Enter the session ID.'), findsOneWidget);

    final field = _recoveryIdField();
    for (final invalid in ['bad-id', '00000000-0000-0000-0000-000000000000']) {
      await tester.enterText(field, invalid);
      await _tap(tester, 'Check session');
      expect(find.text('Enter a valid session ID (UUID).'), findsOneWidget);
      expect(find.byType(AlertDialog), findsOneWidget);
    }
    expect(h.transport.requests, hasLength(before));
  });

  testWidgets(
    'same owner can recover a confirmed session after sign-out and sign-in',
    (tester) async {
      final h = _Harness(notifyUnauthorized: true);
      final recoveryStore = _RecoveryStore();
      h.mock((request) {
        return switch (request.uri.path) {
          _startPath => _json(_session(1)),
          '$_sessionPath/recover' => _json(_session(1)),
          _ => fail('Unexpected request path: ${request.uri.path}'),
        };
      });
      await h.open(tester, recoveryStore: recoveryStore);
      await _openPlan(tester);
      await _tap(tester, 'Start trip');
      expect(find.text('Active'), findsOneWidget);
      expect(recoveryStore.values, isEmpty);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Open trip'), findsOneWidget);
      expect(find.text('Recover with session ID'), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await _signOutFromProfile(tester);
      expect(h.session.state.status, SessionStatus.signedOut);
      await _signIn(
        tester,
        email: 'visitor@example.invalid',
        password: 'SyntheticPass42',
      );
      expect(h.session.state.user?.id, _owner);

      await _openPlan(tester);
      expect(find.text('Start trip'), findsOneWidget);
      expect(find.text('Recover with session ID'), findsOneWidget);
      final before = h.lifecycle.length;
      await _recoverManually(tester);
      expect(find.text('Active'), findsOneWidget);
      final recovery = h.lifecycle.skip(before).single;
      expect(recovery.method, ApiMethod.get);
      expect(recovery.uri.path, '$_sessionPath/recover');
      expect(
        h.lifecycle.where((request) => request.method == ApiMethod.post),
        hasLength(1),
      );
      expect(h.lifecycle.first.uri.path, _startPath);
    },
  );

  test(
    'Finish 403 clears its marker after a definite owner rejection',
    () async {
      final h = _Harness(notifyUnauthorized: true);
      await h.session.restore();
      final store = _RecoveryStore();
      final api = TripSessionsApi(h.api, h.session, recoveryStore: store);
      h.mock((request) {
        expect(request.uri.path, '$_sessionPath/finish');
        expect(store.values[(_owner, _planId)], _sessionId);
        return const TransportResponse(403, []);
      });
      await expectLater(
        api.change(_args, TripSessionAction.finish),
        throwsA(_apiError(ApiError.forbidden)),
      );
      expect(h.session.state.status, SessionStatus.authenticated);
      expect(store.values, isEmpty);
      expect(api.finishNeedsVerification(_args.plan), isFalse);
      final replacement = TripSessionsApi(
        h.api,
        h.session,
        recoveryStore: store,
      );
      await replacement.loadRecovery(_args.plan);
      expect(replacement.finishNeedsVerification(_args.plan), isFalse);
    },
  );

  test(
    'Start keeps its marker for conflict, server failure and an invalid receipt',
    () async {
      for (final (response, kind) in [
        (const TransportResponse(409, []), ApiError.conflict),
        (const TransportResponse(503, []), ApiError.server),
        (_json({'sessionId': _sessionId}), ApiError.invalidResponse),
      ]) {
        final h = _Harness();
        await h.session.restore();
        final store = _RecoveryStore();
        h.mock((_) => response);
        final api = TripSessionsApi(h.api, h.session, recoveryStore: store);
        await expectLater(api.start(_args.plan), throwsA(_apiError(kind)));
        expect(store.values, {(_owner, _planId): pendingTripStart});
      }
    },
  );

  test(
    'Start timeout retains the marker in the secure-storage adapter',
    () async {
      const channel = MethodChannel(
        'plugins.it_nomads.com/flutter_secure_storage',
      );
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final values = <String, String>{};
      messenger.setMockMethodCallHandler(channel, (call) async {
        final key = call.arguments['key'] as String;
        switch (call.method) {
          case 'read':
            return values[key];
          case 'write':
            values[key] = call.arguments['value'] as String;
            return null;
          default:
            fail('Unexpected secure storage operation');
        }
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final h = _Harness(timeout: const Duration(milliseconds: 20));
      await h.session.restore();
      const store = SecureTripRecoveryStore('trip-timeout-fixture');
      final pending = Completer<TransportResponse>();
      h.mock((_) => pending.future);
      final api = TripSessionsApi(h.api, h.session, recoveryStore: store);
      await expectLater(
        api.start(_args.plan),
        throwsA(_apiError(ApiError.timeout)),
      );
      expect(values.values, [pendingTripStart]);
      final replacement = TripSessionsApi(
        h.api,
        h.session,
        recoveryStore: store,
      );
      await expectLater(
        replacement.start(_args.plan),
        throwsA(_apiError(ApiError.conflict)),
      );
      expect(h.lifecycle, hasLength(1));
      pending.complete(const TransportResponse(401, []));
      expect(values.values, [pendingTripStart]);
    },
  );

  test(
    'a delayed trip 401 clears only the dispatching owner’s marker',
    () async {
      final h = _Harness(notifyUnauthorized: true);
      await h.session.restore();
      final store = _RecoveryStore();
      final dispatched = Completer<void>();
      final response = Completer<TransportResponse>();
      h.mock((request) {
        if (request.headers['Authorization'] ==
            'Bearer synthetic-session-owner') {
          dispatched.complete();
          return response.future;
        }
        throw const TransportFailure();
      });
      final first = TripSessionsApi(h.api, h.session, recoveryStore: store);
      final rejected = expectLater(
        first.start(_args.plan),
        throwsA(_apiError(ApiError.unauthorized)),
      );
      await dispatched.future;
      await h.session.authenticate(_otherCredential);
      final second = TripSessionsApi(h.api, h.session, recoveryStore: store);
      await expectLater(
        second.start(_args.plan),
        throwsA(_apiError(ApiError.network)),
      );
      response.complete(const TransportResponse(401, []));
      await rejected;
      expect(store.values, {(_other, _planId): pendingTripStart});
      expect(h.session.currentSessionRejected, isFalse);
      expect(h.session.state.user?.id, _other);
    },
  );

  test(
    'same-owner replacement cannot reconcile or write during older cleanup',
    () async {
      final h = _Harness(notifyUnauthorized: true);
      await h.session.restore();
      final store = _RecoveryStore();
      final rejectedResponse = Completer<TransportResponse>();
      final dispatched = Completer<void>();
      final cleanup = Completer<void>();
      final deleting = Completer<void>();
      store
        ..pendingDelete = cleanup.future
        ..onDelete = deleting.complete;
      h.mock((_) {
        dispatched.complete();
        return rejectedResponse.future;
      });
      final old = TripSessionsApi(h.api, h.session, recoveryStore: store);
      final rejected = expectLater(
        old.start(_args.plan),
        throwsA(_apiError(ApiError.unauthorized)),
      );
      await dispatched.future;
      await h.session.authenticate(_ownerCredential);
      rejectedResponse.complete(const TransportResponse(401, []));
      // Wait until the fake delete takes effect but has not yet acknowledged it.
      await deleting.future;
      expect(store.values, isEmpty);

      final replacement = TripSessionsApi(
        h.api,
        h.session,
        recoveryStore: store,
      );
      await expectLater(
        replacement.recover(_args),
        throwsA(_apiError(ApiError.conflict)),
      );
      await expectLater(
        replacement.start(_args.plan),
        throwsA(_apiError(ApiError.conflict)),
      );
      expect(h.lifecycle, hasLength(1));
      cleanup.complete();
      await rejected;

      h.mock((_) => throw const TransportFailure());
      await expectLater(
        replacement.start(_args.plan),
        throwsA(_apiError(ApiError.network)),
      );
      expect(store.values, {(_owner, _planId): pendingTripStart});
      expect(h.session.currentSessionRejected, isFalse);
      expect(h.lifecycle, hasLength(2));
    },
  );

  for (final deleteBeforeFailure in [false, true]) {
    test(
      'failed cleanup blocks a replacement adapter (delete took effect: $deleteBeforeFailure)',
      () async {
        final h = _Harness(notifyUnauthorized: true);
        await h.session.restore();
        final store = _RecoveryStore()
          ..deleteBeforeFailure = deleteBeforeFailure;
        h.mock((_) {
          store.failDeletes = true;
          store.failWrites = true;
          return const TransportResponse(401, []);
        });
        final api = TripSessionsApi(h.api, h.session, recoveryStore: store);
        await expectLater(
          api.start(_args.plan),
          throwsA(_apiError(ApiError.unavailable)),
        );
        expect(
          store.values[(_owner, _planId)],
          deleteBeforeFailure ? null : pendingTripStart,
        );
        await h.session.authenticate(_ownerCredential);
        final replacement = TripSessionsApi(
          h.api,
          h.session,
          recoveryStore: store,
        );
        await replacement.loadRecovery(_args.plan);
        expect(replacement.startNeedsVerification(_args.plan), isTrue);
        await expectLater(
          replacement.start(_args.plan),
          throwsA(_apiError(ApiError.conflict)),
        );
        expect(h.lifecycle, hasLength(1));
      },
    );
  }

  test(
    'an unconfirmed Start on disk blocks another Start until a verified GET',
    () async {
      final h = _Harness();
      await h.session.restore();
      final store = _RecoveryStore();
      TripSessionsApi api() =>
          TripSessionsApi(h.api, h.session, recoveryStore: store);
      final conflict = isA<ApiException>().having(
        (e) => e.kind,
        'kind',
        ApiError.conflict,
      );
      store.failWrites = true;
      await expectLater(api().start(_args.plan), throwsA(isA<ApiException>()));
      expect(h.lifecycle, isEmpty);
      store.failWrites = false;
      h.mock((request) {
        expect(request.uri.path, _startPath);
        expect(store.values[(_owner, _planId)], pendingTripStart);
        throw const TransportFailure();
      });
      await expectLater(api().start(_args.plan), throwsA(isA<ApiException>()));
      final relaunched = api();
      await expectLater(relaunched.open(_args.plan), throwsA(conflict));
      expect(relaunched.startNeedsVerification(_args.plan), isTrue);
      h.mock((request) {
        expect(request.method, ApiMethod.get);
        expect(request.uri.path, '$_sessionPath/recover');
        return _json(_session(1));
      });
      expect(
        (await relaunched.recover(_args)).status,
        TripSessionStatus.active,
      );
      expect((await relaunched.open(_args.plan)).session.id, _sessionId);
      expect(store.values, isEmpty);
      expect(h.lifecycle.map((r) => r.method), [ApiMethod.post, ApiMethod.get]);
    },
  );

  test(
    'a lost Finish persists its ID and a recovery 404 keeps mutations blocked',
    () async {
      final h = _Harness();
      await h.session.restore();
      final store = _RecoveryStore();
      TripSessionsApi api() =>
          TripSessionsApi(h.api, h.session, recoveryStore: store);
      final active = api();
      h.mock((request) {
        if (request.method == ApiMethod.get) {
          return const TransportResponse(404, []);
        }
        expect(store.values[(_owner, _planId)], _sessionId);
        throw const TransportFailure();
      });
      await expectLater(
        active.change(_args, TripSessionAction.finish),
        throwsA(isA<ApiException>()),
      );
      final relaunched = api();
      expect((await relaunched.open(_args.plan)).session.id, _sessionId);
      await expectLater(
        relaunched.recover(_args),
        throwsA(isA<ApiException>()),
      );
      await expectLater(
        relaunched.change(_args, TripSessionAction.finish),
        throwsA(isA<ApiException>()),
      );
      expect(store.values[(_owner, _planId)], _sessionId);
      expect(h.lifecycle.map((r) => r.method), [ApiMethod.post, ApiMethod.get]);
    },
  );

  testWidgets(
    'Safe Check-in retries a lost receipt and confirms the same logical check-in',
    (tester) async {
      final h = _Harness();
      var checks = 0;
      h.mock((request) {
        if (request.uri.path == '$_sessionPath/recover') {
          return _json(_session(1));
        }
        expect(request.uri.path, '$_sessionPath/im-safe');
        expect(request.method, ApiMethod.post);
        expect(request.body, isNull);
        expect(
          request.headers['Authorization'],
          'Bearer synthetic-session-owner',
        );
        if (++checks == 1) throw const TransportFailure();
        return _json({
          'checkInId': _other,
          'tripPlanId': _planId,
          'sessionId': _sessionId,
          'userId': _owner,
          'checkedInAtUtc': '2026-11-27T02:00:00Z',
          'created': false,
        });
      });
      await h.open(tester);
      await _openActive(tester);
      await _tap(tester, "I'm Safe");
      expect(
        find.textContaining('Check-in could not be confirmed'),
        findsOneWidget,
      );
      await _tap(tester, "I'm Safe");
      expect(find.textContaining('Safe check-in recorded'), findsOneWidget);
      expect(find.text("I'm Safe"), findsNothing);
      expect(checks, 2);
    },
  );

  testWidgets(
    'active trip reads route-matched hazards and ignores unverified warnings',
    (tester) async {
      final h = _Harness();
      h.mock((request) {
        if (request.uri.path == '$_sessionPath/recover') {
          return _json(_session(1));
        }
        expect(request.method, ApiMethod.get);
        expect(request.uri.path, _hazardsPath);
        return _json([
          {
            'hazardId': _other,
            'status': 1,
            'isVerified': false,
            'hasPhotoEvidence': true,
            'photoCapturedAtUtc': '2025-11-27T01:00:00Z',
            'reportedAtUtc': '2025-11-27T02:00:00Z',
            'expiresAtUtc': '2025-11-28T02:00:00Z',
            'description': 'Expired test warning',
          },
        ]);
      }, handleHazards: true);
      await h.open(tester);
      await _openActive(tester);
      expect(find.text('Expired test warning'), findsNothing);
      expect(h.lifecycle.map((request) => request.method), [ApiMethod.get]);
    },
  );

  testWidgets(
    'saved trip starts once, recovers, pauses, resumes and completes from server DTO',
    (tester) async {
      final h = _Harness();
      final created = Completer<TransportResponse>();
      h.mock((request) {
        expect(
          request.headers['Authorization'],
          'Bearer synthetic-session-owner',
        );
        expect(request.body, isNull);
        expect(
          request.method,
          request.uri.path.endsWith('/recover')
              ? ApiMethod.get
              : ApiMethod.post,
        );
        return switch (request.uri.path) {
          _startPath => created.future,
          '$_sessionPath/recover' ||
          '$_sessionPath/resume' => _json(_session(1)),
          '$_sessionPath/pause' => _json(_session(2)),
          '$_sessionPath/finish' => _json(_session(3)),
          _ => fail('Unexpected path: ${request.uri.path}'),
        };
      });
      await h.open(tester);
      await _openPlan(tester);
      final start = find.widgetWithText(FilledButton, 'Start trip');
      await tester.tap(start);
      await tester.tap(start);
      await tester.pump();
      expect(h.lifecycle, hasLength(1));
      expect(tester.widget<FilledButton>(start).onPressed, isNull);
      created.complete(_json(_session(1)));
      await tester.pumpAndSettle();
      expect(find.text('Active'), findsOneWidget);
      expect(find.textContaining('Started 2026-11-27'), findsOneWidget);
      expect(h.lifecycle.last.uri.path, '$_sessionPath/recover');

      await _tap(tester, 'Pause trip');
      expect(find.text('Paused'), findsOneWidget);
      expect(find.text('Pause trip'), findsNothing);
      await _tap(tester, 'Resume trip');
      expect(find.text('Active'), findsOneWidget);
      await tester.tap(find.byTooltip('Refresh trip status'));
      await tester.pumpAndSettle();
      expect(h.lifecycle.last.method, ApiMethod.get);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      await _tap(tester, 'Open trip');
      expect(h.lifecycle.last.uri.path, '$_sessionPath/recover');
      expect(h.lifecycle.where((r) => r.uri.path == _startPath), hasLength(1));

      await _tap(tester, 'Finish trip');
      expect(find.text('Completed Trip'), findsOneWidget);
      expect(find.text('Finish trip'), findsNothing);
      await _tap(tester, 'Back to saved trip');
      await _tap(tester, 'View completed trip');
      expect(find.text('Completed Trip'), findsOneWidget);
      expect(h.lifecycle.last.uri.path, '$_sessionPath/finish');
    },
  );

  testWidgets(
    'confirmed completion opens authenticated memories for its trip',
    (tester) async {
      final h = _Harness();
      const memoriesPath = '/api/mobile/trips/$_planId/memories';
      var completed = false;
      h.mock((request) {
        if (request.uri.path == memoriesPath) {
          expect(request.method, ApiMethod.get);
          expect(
            request.headers['Authorization'],
            'Bearer synthetic-session-owner',
          );
          return _json([]);
        }
        return switch (request.uri.path) {
          '$_sessionPath/recover' => _json(_session(completed ? 3 : 1)),
          '$_sessionPath/finish' => () {
            completed = true;
            return _json(_session(3));
          }(),
          _ => fail('Unexpected path: ${request.uri.path}'),
        };
      });
      await h.open(tester);
      await _openActive(tester);
      await _tap(tester, 'Finish trip');
      expect(find.text('Completed Trip'), findsOneWidget);

      await _scrollToActiveText(tester, 'Add memories');
      await _tap(tester, 'Add memories');
      expect(find.text('No memories yet'), findsOneWidget);
      expect(
        h.transport.requests.where((r) => r.uri.path == memoriesPath),
        hasLength(2),
      );
      _navigator(tester).pop();
      await tester.pumpAndSettle();
      expect(find.text('Completed Trip'), findsOneWidget);
    },
  );

  testWidgets(
    'action conflict recovers current status and duplicate taps send one mutation',
    (tester) async {
      final h = _Harness();
      final pending = Completer<TransportResponse>();
      var recoveries = 0;
      h.mock(
        (request) => switch (request.uri.path) {
          '$_sessionPath/recover' => _json(_session(++recoveries == 1 ? 1 : 2)),
          '$_sessionPath/pause' => pending.future,
          _ => fail('Unexpected route'),
        },
      );
      await h.open(tester);
      await _openActive(tester);
      final pause = find.widgetWithText(FilledButton, 'Pause trip');
      await tester.tap(pause);
      await tester.tap(pause);
      await tester.pump();
      expect(tester.widget<FilledButton>(pause).onPressed, isNull);
      pending.complete(const TransportResponse(409, []));
      await tester.pumpAndSettle();
      expect(find.text('Paused'), findsOneWidget);
      expect(
        find.text('Current session status recovered from the server.'),
        findsOneWidget,
      );
      expect(h.lifecycle.map((r) => r.uri.path), [
        '$_sessionPath/recover',
        '$_sessionPath/pause',
        '$_sessionPath/recover',
      ]);
    },
  );

  testWidgets(
    'timed-out Finish with recovery 404 never reports completion or replays',
    (tester) async {
      final h = _Harness();
      final pending = Completer<TransportResponse>();
      var recoveries = 0;
      h.mock(
        (request) => switch (request.uri.path) {
          '$_sessionPath/recover' =>
            ++recoveries == 1
                ? _json(_session(2))
                : const TransportResponse(404, []),
          '$_sessionPath/finish' => pending.future,
          _ => fail('Unexpected route'),
        },
      );
      await h.open(tester);
      await _openActive(tester);
      expect(find.text('Paused'), findsOneWidget);
      await tester.tap(find.text('Finish trip'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text('Trip session unavailable'), findsOneWidget);
      expect(find.text('Completed Trip'), findsNothing);
      expect(find.text('Trip memories'), findsNothing);
      expect(find.text('Finish trip'), findsNothing);
      await _tap(tester, 'Retry');
      expect(
        h.lifecycle.where((r) => r.uri.path.endsWith('/finish')),
        hasLength(1),
      );
      pending.complete(_json(_session(3)));
    },
  );

  testWidgets(
    'unconfirmed Start stays blocked until read-only recovery succeeds',
    (tester) async {
      final h = _Harness();
      h.mock((request) {
        if (request.uri.path == '$_sessionPath/recover') {
          expect(request.method, ApiMethod.get);
          return _json(_session(1));
        }
        expect(request.uri.path, _startPath);
        expect(request.method, ApiMethod.post);
        throw const TransportFailure();
      });
      await h.open(tester);
      await _openPlan(tester);
      await _tap(tester, 'Start trip');
      expect(
        find.textContaining('Recovery requires a session ID'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Start trip'),
            )
            .onPressed,
        isNull,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      await _openPlan(tester);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Start trip'),
            )
            .onPressed,
        isNull,
      );
      expect(h.lifecycle, hasLength(1));
      await _recoverManually(tester);
      expect(find.text('Active'), findsOneWidget);
      expect(h.lifecycle.map((request) => request.method), [
        ApiMethod.post,
        ApiMethod.get,
      ]);
    },
  );

  for (final (code, message) in [
    (401, 'Your sign-in session expired or is no longer authorized.'),
    (403, 'Your account cannot access this trip session.'),
    (
      404,
      'This session could not be recovered. It may have ended or is no longer available.',
    ),
    (
      503,
      'The trip service is unavailable. Try recovering when it is back online.',
    ),
  ]) {
    testWidgets('manual recovery HTTP $code hides actions and supports retry', (
      tester,
    ) async {
      final h = _Harness();
      h.mock((_) => TransportResponse(code, const []));
      await h.open(tester);
      await _openPlan(tester);
      await _recoverManually(tester);
      expect(find.text(message), findsOneWidget);
      expect(find.text('Pause trip'), findsNothing);
      expect(find.text('Resume trip'), findsNothing);
      expect(find.text('Finish trip'), findsNothing);
      h.mock((_) => _json(_session(1)));
      await _tap(tester, 'Check session');
      expect(find.text('Active'), findsOneWidget);
      expect(
        h.lifecycle.map((request) => request.method),
        everyElement(ApiMethod.get),
      );
      expect(h.lifecycle.map((request) => request.uri.path), [
        '$_sessionPath/recover',
        '$_sessionPath/recover',
      ]);
    });
  }

  testWidgets('manual recovery 401 expires the current sign-in', (
    tester,
  ) async {
    final h = _Harness(notifyUnauthorized: true);
    h.mock((_) => const TransportResponse(401, []));
    await h.open(tester);
    await _openPlan(tester);
    await _recoverManually(tester);
    expect(find.text('Your session ended. Sign in again.'), findsOneWidget);
    expect(h.session.state.status, SessionStatus.expired);
    expect(h.lifecycle.single.method, ApiMethod.get);
    expect(h.lifecycle.single.uri.path, '$_sessionPath/recover');
  });

  testWidgets('manual recovery retries a network failure with GET', (
    tester,
  ) async {
    final h = _Harness();
    h.mock((_) => throw const TransportFailure());
    await h.open(tester);
    await _openPlan(tester);
    await _recoverManually(tester);
    expect(
      find.text('Could not reach the trip service. Check your connection.'),
      findsOneWidget,
    );
    expect(find.text('Finish trip'), findsNothing);
    h.mock((_) => _json(_session(1)));
    await _tap(tester, 'Check session');
    expect(find.text('Active'), findsOneWidget);
    expect(h.lifecycle.map((request) => request.method), [
      ApiMethod.get,
      ApiMethod.get,
    ]);
  });

  testWidgets(
    'invalid route IDs are rejected and account switch cannot recover a private trip',
    (tester) async {
      final h = _Harness();
      h.mock((_) => _json(_session(1)));
      await h.open(tester);
      await _openActive(
        tester,
        const ActiveTripArgs(
          plan: TripPlanRef(_planId),
          session: TripSessionRef('bad-id'),
        ),
      );
      expect(h.lifecycle, isEmpty);
      expect(find.text('Active Trip'), findsNothing);
      _navigator(tester).pop();
      await tester.pumpAndSettle();
      await _openActive(tester);
      expect(find.text('Synthetic live trip'), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      await _openProfile(tester);
      await _tap(tester, 'View Wallet');
      expect(find.text('$fixtureSpendableCoins'), findsOneWidget);
      _navigator(tester).pop();
      await tester.pumpAndSettle();
      await _signOutFromProfile(tester);
      await _signIn(
        tester,
        email: 'other@example.invalid',
        password: 'SyntheticPassword42',
      );
      await _openActive(tester);
      expect(find.text('Trip session unavailable'), findsOneWidget);
      expect(find.text('Synthetic live trip'), findsNothing);
      expect(h.lifecycle, hasLength(1));
    },
  );

  test(
    'rejects malformed/mismatched DTOs and drops late private responses after clearing',
    () async {
      final h = _Harness();
      await h.session.restore();
      final api = TripSessionsApi(h.api, h.session);
      final invalid = isA<ApiException>().having(
        (e) => e.kind,
        'kind',
        ApiError.invalidResponse,
      );
      h.mock((_) => _json({..._session(1), 'sessionId': _other}));
      await expectLater(api.recover(_args), throwsA(invalid));
      h.mock((_) => _json({..._session(3), 'finishedAtUtc': null}));
      await expectLater(api.recover(_args), throwsA(invalid));
      final pending = Completer<TransportResponse>();
      h.mock((_) => pending.future);
      final response = api.recover(_args);
      final assertion = expectLater(
        response,
        throwsA(
          isA<ApiException>().having(
            (e) => e.kind,
            'kind',
            ApiError.unauthorized,
          ),
        ),
      );
      await h.session.clear();
      pending.complete(_json(_session(1)));
      await assertion;
      expect(api.known(_args.plan), isNull);
      h.session.dispose();
    },
  );
}
