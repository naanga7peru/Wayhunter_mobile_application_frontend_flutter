import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wayhunter_mobile/app/bootstrap/bootstrap.dart';
import 'package:wayhunter_mobile/app/bootstrap/foundation_services.dart';
import 'package:wayhunter_mobile/app/navigation/wayhunter_shell.dart';
import 'package:wayhunter_mobile/app/router/app_router.dart';
import 'package:wayhunter_mobile/app/router/app_routes.dart';
import 'package:wayhunter_mobile/app/wayhunter_module.dart';
import 'package:wayhunter_mobile/core/auth/session_controller.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/storage/credential_store.dart';
import 'package:wayhunter_mobile/core/theme/wayhunter_theme.dart';
import 'package:wayhunter_mobile/shared/domain/models/navigation_refs.dart';

const _owner = '20000000-0000-0000-0000-000000000001';
const _other = '20000000-0000-0000-0000-000000000002';
const _item = '20000000-0000-0000-0000-000000000003';
const _home = '/api/mobile/home';
const _profile = '/api/mobile/identity/me';
const _ads = '/api/mobile/advertisements/active';
const _trip = '/api/mobile/trip-plans/$_item';
const _game = '/api/mobile/games/$_item';

void main() {
  testWidgets(
    'flag defaults off and preserves profile, banner, and shortcuts',
    (tester) async {
      expect(const AppConfig().enableHomeDashboardReads, isFalse);
      expect(AppConfig.fromEnvironment().enableHomeDashboardReads, isFalse);
      final harness = _Harness();
      await harness.open(tester, enabled: false);
      await tester.pumpAndSettle();
      expect(find.text('Hi, Legacy profile'), findsOneWidget);
      expect(find.text('Standalone banner'), findsOneWidget);
      expect(find.text('My profile'), findsOneWidget);
      expect(find.text('Notifications'), findsOneWidget);
      expect(
        harness.transport.requests.map((request) => request.uri.path),
        unorderedEquals([_profile, _ads]),
      );
      expect(
        harness.transport.requests
            .singleWhere((r) => r.uri.path == _ads)
            .uri
            .queryParameters,
        {'placement': 'HomeBanner'},
      );
    },
  );

  testWidgets('renders the projection and both ad placements using only GETs', (
    tester,
  ) async {
    final harness = _Harness()
      ..dashboard = () => _json(_projection(full: true));
    await harness.open(tester);
    await tester.pumpAndSettle();
    for (final label in [
      'Hi, First owner',
      'Projection bio',
      '2,450 spendable Coins',
      '100 reserved Coins',
      '2,550 posted Coins',
      '4,000 lifetime-earned Coins',
      'Coastal trip',
      '2 stops',
      'Published games',
      'Harbour game',
      'A clue trail',
      '25 min',
      'Approved Hunter places',
      'Bay viewpoint',
      'Bay District',
      'Advertisement',
      'Projection banner',
      'Sponsored',
      'Sponsored trail',
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(find.text('Unexpected private field'), findsNothing);
    final request = harness.transport.requests.single;
    expect(request.uri.path, _home);
    expect(request.uri.hasQuery, isFalse);
    expect(request.headers['Authorization'], 'Bearer mocked-session');
    expect(request.body, isNull);
    await tester.ensureVisible(find.text('Sponsored trail'));
    await tester.tap(find.text('Sponsored trail'));
    await tester.pump();
    expect(harness.transport.requests, hasLength(1));
    await tester.pump(const Duration(seconds: 15));
    await tester.pumpAndSettle();
    expect(find.text('Standalone banner'), findsOneWidget);
    expect(find.text('Refreshed sponsor'), findsOneWidget);
    expect(harness.transport.requests.map((request) => request.uri.path), [
      _home,
      _ads,
      _ads,
    ]);
    expect(
      harness.transport.requests.skip(1).map((r) => r.uri.queryParameters),
      unorderedEquals([
        {'placement': 'HomeBanner'},
        {'placement': 'SponsoredPoi'},
      ]),
    );
  });

  testWidgets(
    'shows an authenticated empty projection and omits missing fields',
    (tester) async {
      final harness = _Harness();
      await harness.open(tester);
      await tester.pumpAndSettle();
      expect(find.text('Hi, First owner'), findsOneWidget);
      expect(find.text('No dashboard summaries'), findsOneWidget);
      expect(find.text('Coins wallet'), findsNothing);
      expect(find.text('No active advertisements'), findsOneWidget);
      expect(find.text('Sponsored'), findsNothing);
      expect(find.text('No active sponsored places'), findsOneWidget);
    },
  );

  testWidgets('keeps a published game when its optional details are absent', (
    tester,
  ) async {
    final harness = _Harness()
      ..dashboard = () => _json({
        ..._projection(),
        'availableGames': [
          {'gameId': _item, 'title': 'Game without details'},
          {'gameId': _item},
          {
            'gameId': _item,
            'title': 'Expired game',
            'expiresAtUtc': '2000-01-01T00:00:00Z',
          },
        ],
      });
    await harness.open(tester);
    await tester.pumpAndSettle();
    expect(find.text('Game without details'), findsOneWidget);
    expect(find.text('Expired game'), findsNothing);
    expect(find.textContaining(' min'), findsNothing);
    expect(find.textContaining('Expires'), findsNothing);
    expect(find.text('No dashboard summaries'), findsNothing);
  });

  testWidgets(
    'loading keeps navigation visible and a rebuild reuses the read',
    (tester) async {
      final pending = Completer<TransportResponse>();
      final harness = _Harness()..dashboard = () => pending.future;
      await harness.open(tester);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is CircularProgressIndicator &&
              widget.semanticsLabel == 'Loading Home dashboard',
        ),
        findsOneWidget,
      );
      expect(find.text('Choose your adventure'), findsOneWidget);
      expect(find.byType(WayhunterAnimatedNavigationBar), findsOneWidget);
      harness.rebuild.value++;
      await tester.pump();
      expect(harness.homeRequests, hasLength(1));
      pending.complete(_json(_projection()));
      await tester.pumpAndSettle();
      expect(find.text('Hi, First owner'), findsOneWidget);
    },
  );

  testWidgets('network failure and backend unavailable can retry the GET', (
    tester,
  ) async {
    final harness = _Harness();
    harness.dashboard = () => switch (harness.homeRequests.length) {
      1 => throw const TransportFailure(),
      2 => const TransportResponse(503, []),
      _ => _json(_projection(full: true)),
    };
    await harness.open(tester);
    await tester.pumpAndSettle();
    expect(find.text('Could not load Home dashboard'), findsOneWidget);
    expect(find.text('Check your connection and try again.'), findsOneWidget);
    expect(find.text('No dashboard summaries'), findsNothing);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Home dashboard unavailable'), findsOneWidget);
    expect(find.text('No dashboard summaries'), findsNothing);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Coastal trip'), findsOneWidget);
    expect(harness.homeRequests, hasLength(3));
  });

  for (final (status, message) in [
    (401, 'Session expired'),
    (403, 'Home dashboard access denied'),
  ]) {
    testWidgets('shows the safe state for HTTP $status', (tester) async {
      final harness = _Harness()
        ..dashboard = () => TransportResponse(status, []);
      await harness.open(tester);
      await tester.pumpAndSettle();
      expect(find.text(message), findsOneWidget);
      expect(find.text('Retry'), findsNothing);
      expect(find.text('No dashboard summaries'), findsNothing);
      expect(harness.transport.requests, hasLength(1));
    });
  }

  testWidgets(
    'rejects another owner projection and does not display its data',
    (tester) async {
      final harness = _Harness()
        ..dashboard = () => _json(_projection(owner: _other, full: true));
      await harness.open(tester);
      await tester.pumpAndSettle();
      expect(find.text('Home dashboard access denied'), findsOneWidget);
      expect(find.text('Hi, Second owner'), findsNothing);
      expect(find.text('Coins wallet'), findsNothing);
    },
  );

  testWidgets('a missing required list is an error instead of empty data', (
    tester,
  ) async {
    final harness = _Harness()
      ..dashboard = () => _json(_projection()..remove('upcomingTrips'));
    await harness.open(tester);
    await tester.pumpAndSettle();
    expect(
      find.text('The server returned unexpected dashboard data.'),
      findsOneWidget,
    );
    expect(find.text('No dashboard summaries'), findsNothing);
  });

  testWidgets('dashboard opens supported routes with the backend IDs', (
    tester,
  ) async {
    final harness = _Harness();
    harness.dashboard = () => _json(_projection(full: true));
    harness.details = (request) => switch (request.uri.path) {
      _trip => _json({
        'tripPlanId': _item,
        'tripName': 'Coastal trip',
        'startDate': '2099-01-01',
        'endDate': '2099-01-03',
        'budgetLkr': 1500,
        'vehicleType': 'Van',
        'headcount': 3,
        'rowVersion': 'AAAAAAAAAAE=',
        'stops': [],
      }),
      '/api/mobile/hunter/places' => _json([]),
      _ => const TransportResponse(404, []),
    };
    await harness.open(tester);
    await tester.pumpAndSettle();

    Future<void> openAndReturn(String action, String title) async {
      final target = find.text(action);
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
      expect(find.text(title), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
    }

    await openAndReturn('Coastal trip', 'Saved trip');
    expect(harness.transport.requests.last.uri.path, _trip);
    await openAndReturn('Harbour game', 'Game not found');
    expect(harness.transport.requests.last.uri.path, _game);
    await openAndReturn('Open wallet', 'Wallet');
    expect(
      harness.transport.requests.any(
        (r) => r.uri.path.contains('/coins-wallet/'),
      ),
      isTrue,
    );
    await openAndReturn(
      'Browse published discoveries',
      'No published discoveries',
    );
    expect(
      harness.transport.requests.last.uri.path,
      '/api/mobile/hunter/places',
    );
    expect(find.text('Individual place details unavailable'), findsOneWidget);
    await openAndReturn('My profile', 'Legacy profile');
    harness.navigator.currentState!.pushNamed<void>(
      AppRoutes.userProfile,
      arguments: const UserRef(_other),
    );
    await tester.pumpAndSettle();
    expect(find.text('User profile unavailable'), findsOneWidget);
  });

  testWidgets('missing trip and invalid game IDs show read-only summaries', (
    tester,
  ) async {
    final harness = _Harness()
      ..dashboard = () {
        final dto = _projection(full: true);
        (dto['upcomingTrips'] as List<Map<String, Object?>>).single.remove(
          'tripPlanId',
        );
        (dto['availableGames'] as List<Map<String, Object?>>).single['gameId'] =
            'invalid';
        return _json(dto);
      };
    await harness.open(tester);
    await tester.pumpAndSettle();
    expect(find.text('Trip details unavailable'), findsOneWidget);
    expect(find.text('Game details unavailable'), findsOneWidget);
    expect(find.widgetWithText(ListTile, 'Coastal trip'), findsNothing);
    expect(find.widgetWithText(ListTile, 'Harbour game'), findsNothing);
    expect(harness.transport.requests.single.uri.path, _home);
  });

  testWidgets(
    'late sponsored refresh is dropped on account switch and logout',
    (tester) async {
      final pending = Completer<TransportResponse>();
      final harness = _Harness();
      harness.dashboard = () => _json(_projection(full: true));
      harness.sponsorRefresh = () => pending.future;
      await harness.open(tester);
      await tester.pumpAndSettle();
      expect(find.text('Sponsored trail'), findsOneWidget);
      await tester.pump(const Duration(seconds: 15));
      expect(
        harness.transport.requests.any(
          (r) => r.uri.queryParameters['placement'] == 'SponsoredPoi',
        ),
        isTrue,
      );
      harness.dashboard = () => _json(_projection(owner: _other));
      await harness.signIn(_other);
      await tester.pumpAndSettle();
      pending.complete(_json([_ad('Late sponsor', 2)]));
      await tester.pumpAndSettle();
      expect(find.text('Hi, Second owner'), findsOneWidget);
      expect(find.text('Sponsored trail'), findsNothing);
      expect(find.text('Late sponsor'), findsNothing);
      await harness.session.clear();
      await tester.pumpAndSettle();
      expect(find.text('Hi, Second owner'), findsNothing);
      expect(find.text('No active sponsored places'), findsNothing);
    },
  );

  testWidgets('account replacement drops an older in-flight response', (
    tester,
  ) async {
    final first = Completer<TransportResponse>();
    final second = Completer<TransportResponse>();
    final harness = _Harness();
    harness.dashboard = () =>
        harness.homeRequests.length == 1 ? first.future : second.future;
    await harness.open(tester);
    await harness.signIn(_other);
    await tester.pump();
    await tester.pump();
    expect(harness.homeRequests, hasLength(2));
    second.complete(_json(_projection(owner: _other)));
    await tester.pumpAndSettle();
    expect(find.text('Hi, Second owner'), findsOneWidget);
    first.complete(_json(_projection(full: true)));
    await tester.pumpAndSettle();
    expect(find.text('Hi, Second owner'), findsOneWidget);
    expect(find.text('Hi, First owner'), findsNothing);
    expect(find.text('Projection banner'), findsNothing);
    await harness.session.clear();
    await tester.pumpAndSettle();
    expect(find.text('Hi, Second owner'), findsNothing);
  });

  testWidgets('projection and existing module actions fit on a 320 px screen', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final harness = _Harness()
      ..dashboard = () => _json(_projection(full: true));
    await harness.open(tester);
    await tester.pumpAndSettle();
    for (final module in ModuleId.values) {
      final tile = find.widgetWithText(ListTile, module.title);
      await tester.ensureVisible(tile);
      await tester.tap(tile);
      await tester.pumpAndSettle();
    }
    expect(harness.selections, ModuleId.values);
    await tester.ensureVisible(find.text('Sponsored trail'));
    expect(find.text('Sponsored trail').hitTestable(), findsOneWidget);
    expect(find.byType(WayhunterAnimatedNavigationBar), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Map<String, Object?> _projection({String owner = _owner, bool full = false}) =>
    {
      'profile': {
        'userId': owner,
        'displayName': owner == _owner ? 'First owner' : 'Second owner',
        if (full) 'bio': 'Projection bio',
        'extraField': 'Unexpected private field',
      },
      if (full)
        'wallet': {
          'postedCoins': 2550,
          'reservedCoins': 100,
          'spendableCoins': 2450,
          'lifetimeEarnedCoins': 4000,
        },
      'upcomingTrips': [
        if (full)
          {
            'tripPlanId': _item,
            'name': 'Coastal trip',
            'startDate': '2099-01-01',
            'endDate': '2099-01-03',
            'stopCount': 2,
          },
      ],
      'availableGames': [
        if (full)
          {
            'gameId': _item,
            'title': 'Harbour game',
            'description': 'A clue trail',
            'durationMinutes': 25,
            'expiresAtUtc': '2099-01-05T00:00:00Z',
          },
      ],
      'approvedHunterPlaces': [
        if (full)
          {
            'submissionId': _item,
            'placeName': 'Bay viewpoint',
            'district': 'Bay District',
            'latitude': 6.5,
            'longitude': 80.1,
          },
      ],
      'homeBanners': [if (full) _ad('Projection banner', 1)],
      'sponsoredPois': [if (full) _ad('Sponsored trail', 2)],
    };

Map<String, Object?> _ad(String title, int placement) => {
  'id': _item,
  'title': title,
  'imageUrl': 'https://images.example.invalid/banner.png',
  'destinationUrl': 'https://example.invalid/offer',
  'startAtUtc': '2025-01-01T00:00:00Z',
  'endAtUtc': '2099-01-01T00:00:00Z',
  'isEnabled': true,
  'placement': placement,
  'status': 1,
};

TransportResponse _json(Object? value) =>
    TransportResponse(200, utf8.encode(jsonEncode(value)));

class _Harness {
  final selections = <ModuleId>[];
  final rebuild = ValueNotifier(0);
  final transport = _Transport();
  final session = SessionController(_Store());
  final navigator = GlobalKey<NavigatorState>();
  FutureOr<TransportResponse> Function() dashboard = () => _json(_projection());
  FutureOr<TransportResponse> Function() sponsorRefresh = () =>
      _json([_ad('Refreshed sponsor', 2)]);
  FutureOr<TransportResponse> Function(TransportRequest)? details;
  Iterable<TransportRequest> get homeRequests =>
      transport.requests.where((request) => request.uri.path == _home);

  Future<void> signIn(String owner) => session.authenticate(
    SessionCredential(user: UserRef(owner), accessToken: 'mocked-session'),
  );

  Future<void> open(WidgetTester tester, {bool enabled = true}) async {
    await signIn(_owner);
    final router = AppRouter(selections.add);
    transport.respond = (request) => switch (request.uri.path) {
      _home => dashboard(),
      _profile => _json({
        'userId': _owner,
        'displayName': 'Legacy profile',
        'email': 'owner@example.invalid',
      }),
      _ads when request.uri.queryParameters['placement'] == 'SponsoredPoi' =>
        sponsorRefresh(),
      _ads => _json([_ad('Standalone banner', 1)]),
      _ =>
        details?.call(request) ??
            fail('Unexpected request: ${request.uri.path}'),
    };
    await tester.pumpWidget(
      FoundationServices(
        api: ApiClient(
          baseUrl: Uri.https('example.invalid'),
          transport: transport,
          tokens: session,
        ),
        session: session,
        enableHomeDashboardReads: enabled,
        child: MaterialApp(
          navigatorKey: navigator,
          theme: WayhunterTheme.light,
          onGenerateRoute: router.onGenerateRoute,
          home: ValueListenableBuilder(
            valueListenable: rebuild,
            builder: (_, _, _) => WayhunterShell(
              router: router,
              module: null,
              tab: 0,
              onSelectTab: (_) {},
            ),
          ),
        ),
      ),
    );
  }
}

class _Transport implements HttpTransport {
  final requests = <TransportRequest>[];
  late FutureOr<TransportResponse> Function(TransportRequest) respond;

  @override
  Future<TransportResponse> send(TransportRequest request) async {
    expect(
      request.method,
      ApiMethod.get,
      reason: 'Home reads must never mutate',
    );
    requests.add(request);
    return respond(request);
  }
}

class _Store implements CredentialStore {
  @override
  Future<SessionCredential?> read() async => null;

  @override
  Future<void> write(SessionCredential credential) async {}

  @override
  Future<void> clear() async {}
}
