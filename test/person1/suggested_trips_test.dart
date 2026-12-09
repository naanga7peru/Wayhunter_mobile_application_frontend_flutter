import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wayhunter_mobile/app/bootstrap/foundation_services.dart';
import 'package:wayhunter_mobile/app/wayhunter_app.dart';
import 'package:wayhunter_mobile/core/auth/session_controller.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/network/session_api.dart';
import 'package:wayhunter_mobile/core/storage/credential_store.dart';
import 'package:wayhunter_mobile/features/traveller/planning/data/suggested_trips_api.dart';
import 'package:wayhunter_mobile/shared/domain/models/navigation_refs.dart';

const _path = '/api/mobile/trip-plans/suggested';
const _tripId = '40000000-0000-0000-0000-000000000001';
const _otherTrip = '40000000-0000-0000-0000-000000000002';
const _owner = '40000000-0000-0000-0000-000000000003';
const _other = '40000000-0000-0000-0000-000000000004';
const _ownerCredential = SessionCredential(
  user: UserRef(_owner),
  accessToken: 'synthetic-suggestions-owner',
);
const _otherCredential = SessionCredential(
  user: UserRef(_other),
  accessToken: 'synthetic-suggestions-other',
);

Map<String, Object?> _trip({
  String id = _tripId,
  String name = 'Shared hill-country trip',
}) => {
  'tripPlanId': id,
  'tripName': name,
  'startDate': '2026-10-10',
  'endDate': '2026-10-12',
  'budgetLkr': 8500.5,
  'vehicleType': 'Van',
  'headcount': 3,
  'stopCount': 2,
  'completedAtUtc': '2026-10-12T05:10:04.1234567Z',
};

TransportResponse _json(Object value) =>
    TransportResponse(200, utf8.encode(jsonEncode(value)));

Matcher _error(ApiError kind) =>
    isA<ApiException>().having((error) => error.kind, 'kind', kind);

class _Store implements CredentialStore {
  SessionCredential? credential = _ownerCredential;

  @override
  Future<SessionCredential?> read() async => credential;

  @override
  Future<void> clear() async => credential = null;

  @override
  Future<void> write(SessionCredential value) async => credential = value;
}

class _Transport implements HttpTransport {
  final requests = <TransportRequest>[];
  late FutureOr<TransportResponse> Function(TransportRequest) respond;

  @override
  Future<TransportResponse> send(TransportRequest request) async {
    requests.add(request);
    return respond(request);
  }
}

class _Harness {
  final session = SessionController(_Store());
  final transport = _Transport();
  late final client = ApiClient(
    baseUrl: Uri.https('example.invalid'),
    tokens: session,
    captureUnauthorizedHandler: session.captureUnauthorizedHandler,
    transport: transport,
  );

  SuggestedTripsApi api() => SuggestedTripsApi(SessionApi(client, session));

  List<TransportRequest> get suggestedRequests => transport.requests
      .where((request) => request.uri.path.startsWith(_path))
      .toList();

  void mock(FutureOr<TransportResponse> Function(TransportRequest) respond) {
    transport.respond = (request) => switch (request.uri.path) {
      '/api/mobile/identity/me' => _json({
        'userId':
            request.headers['Authorization'] ==
                'Bearer ${_otherCredential.accessToken}'
            ? _other
            : _owner,
        'displayName': 'Synthetic traveler',
        'email': 'traveler@example.invalid',
      }),
      '/api/mobile/advertisements/active' => _json([]),
      _ => respond(request),
    };
  }

  Future<void> openTraveller(WidgetTester tester) async {
    await tester.pumpWidget(
      FoundationServices(
        api: client,
        session: session,
        child: const WayhunterApp.authenticated(apiConfigured: true),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('home-module-traveler')));
    await tester.pumpAndSettle();
  }
}

Future<void> _tap(WidgetTester tester, String label) async {
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

void main() {
  test(
    'adapter sends only bounded authenticated GETs and decodes the preview contract',
    () async {
      final h = _Harness();
      await h.session.restore();
      h.mock(
        (request) => request.uri.path == _path
            ? _json([_trip(), _trip(id: _otherTrip, name: 'Second suggestion')])
            : _json(_trip()),
      );
      final api = h.api();

      final list = await api.list();
      expect(list.map((trip) => trip.id), [_tripId, _otherTrip]);
      final trip = await api.get(_tripId);
      expect(trip.information.name, 'Shared hill-country trip');
      expect(trip.information.budget, 8500.5);
      expect(trip.stopCount, 2);
      expect(
        trip.completedAtUtc,
        DateTime.utc(2026, 10, 12, 5, 10, 4, 123, 456),
      );

      await api.list(limit: 50);
      await expectLater(api.list(limit: 51), throwsRangeError);
      await expectLater(api.list(limit: 0), throwsRangeError);
      await expectLater(api.get('invalid'), throwsA(_error(ApiError.notFound)));
      expect(h.suggestedRequests.map((r) => r.uri.path), [
        _path,
        '$_path/$_tripId',
        _path,
      ]);
      expect(h.suggestedRequests.map((r) => r.uri.queryParameters['limit']), [
        '20',
        null,
        '50',
      ]);
      for (final request in h.transport.requests) {
        expect(request.method, ApiMethod.get);
        expect(request.body, isNull);
        expect(
          request.headers['Authorization'],
          'Bearer ${_ownerCredential.accessToken}',
        );
      }
    },
  );

  test(
    'adapter separates empty results from malformed previews and mismatched details',
    () async {
      final h = _Harness();
      await h.session.restore();
      final api = h.api();
      h.mock((_) => _json([]));
      expect(await api.list(), isEmpty);
      for (final value in [
        {'items': []},
        [_trip()..remove('budgetLkr')],
        [
          {..._trip(), 'stopCount': -1},
        ],
      ]) {
        h.mock((_) => _json(value));
        await expectLater(
          api.list(),
          throwsA(_error(ApiError.invalidResponse)),
        );
      }
      h.mock((_) => _json([_trip(), _trip(id: _otherTrip)]));
      await expectLater(
        api.list(limit: 1),
        throwsA(_error(ApiError.invalidResponse)),
      );
      h.mock((_) => _json(_trip(id: _otherTrip)));
      await expectLater(
        api.get(_tripId),
        throwsA(_error(ApiError.invalidResponse)),
      );
    },
  );

  for (final switchAccount in [false, true]) {
    test(
      'late response is discarded after ${switchAccount ? 'account switch' : 'logout'}',
      () async {
        final h = _Harness();
        await h.session.restore();
        final pending = Completer<TransportResponse>();
        h.mock((_) => pending.future);
        final previous = h.api();
        final request = previous.list();
        final discarded = expectLater(
          request,
          throwsA(_error(ApiError.unauthorized)),
        );
        await h.session.clear();
        if (switchAccount) await h.session.authenticate(_otherCredential);
        pending.complete(_json([_trip()]));
        await discarded;

        await expectLater(
          previous.get(_tripId),
          throwsA(_error(ApiError.unauthorized)),
        );
        expect(h.suggestedRequests, hasLength(1));
        if (switchAccount) {
          h.mock((request) {
            expect(
              request.headers['Authorization'],
              'Bearer ${_otherCredential.accessToken}',
            );
            return _json([]);
          });
          expect(await h.api().list(), isEmpty);
        }
      },
    );
  }

  testWidgets(
    'Traveller opens the bounded list and read-only details, then Back',
    (tester) async {
      final h = _Harness();
      h.mock(
        (request) => switch (request.uri.path) {
          _path => _json([_trip()]),
          '$_path/$_tripId' => _json({
            ..._trip(),
            'stops': [
              {'name': 'Private stop name', 'orderIndex': 0},
            ],
            'ownerUserId': _other,
          }),
          _ => fail('Unexpected request: ${request.uri.path}'),
        },
      );
      await h.openTraveller(tester);
      expect(find.text('Create New Trip'), findsOneWidget);
      expect(find.text('My Plans'), findsOneWidget);
      await _tap(tester, 'Suggested Trips');
      expect(find.text('Shared hill-country trip'), findsOneWidget);
      expect(find.text('2 stops'), findsOneWidget);
      await _tap(tester, 'Shared hill-country trip');
      expect(find.text('Suggested Trip Details'), findsOneWidget);
      expect(find.text('2026-10-10 to 2026-10-12'), findsOneWidget);
      expect(find.text('Budget LKR 8500.5'), findsOneWidget);
      expect(find.textContaining('Completed '), findsOneWidget);
      expect(find.text('2 stops'), findsOneWidget);
      expect(find.text('Private stop name'), findsNothing);
      expect(find.text(_tripId), findsNothing);
      expect(find.text(_other), findsNothing);
      expect(
        find.text('Saving this suggestion is unavailable'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Copy trip', findRichText: true),
        findsNothing,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Suggested Trips'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Create New Trip'), findsOneWidget);
      expect(h.suggestedRequests.map((r) => r.uri.path), [
        _path,
        '$_path/$_tripId',
      ]);
      expect(
        h.transport.requests.map((r) => r.method),
        everyElement(ApiMethod.get),
      );
    },
  );

  testWidgets(
    'suggestion fallback opens a blank trip editor without sending a write',
    (tester) async {
      final h = _Harness();
      h.mock(
        (request) => switch (request.uri.path) {
          _path => _json([_trip()]),
          '$_path/$_tripId' => _json(_trip()),
          _ => fail('Unexpected request: ${request.uri.path}'),
        },
      );
      await h.openTraveller(tester);
      await _tap(tester, 'Suggested Trips');
      await _tap(tester, 'Shared hill-country trip');
      final create = find.text('Create a new trip');
      await tester.ensureVisible(create);
      await tester.pumpAndSettle();
      await tester.tap(create);
      await tester.pumpAndSettle();

      expect(find.text('Create New Trip'), findsOneWidget);
      expect(
        tester
            .widgetList<TextFormField>(find.byType(TextFormField))
            .map((field) => field.controller?.text),
        everyElement(isEmpty),
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Suggested Trip Details'), findsOneWidget);
      expect(h.suggestedRequests, hasLength(2));
      expect(
        h.transport.requests.map((r) => r.method),
        everyElement(ApiMethod.get),
      );
    },
  );

  testWidgets(
    'malformed suggestion details remain an error without a save action',
    (tester) async {
      final h = _Harness();
      h.mock(
        (request) => switch (request.uri.path) {
          _path => _json([_trip()]),
          '$_path/$_tripId' => _json(_trip()..remove('stopCount')),
          _ => fail('Unexpected request: ${request.uri.path}'),
        },
      );
      await h.openTraveller(tester);
      await _tap(tester, 'Suggested Trips');
      await _tap(tester, 'Shared hill-country trip');
      expect(
        find.text('Wayhunter returned an invalid suggested trip response.'),
        findsOneWidget,
      );
      expect(find.text('Create a new trip'), findsNothing);
      expect(find.text('Save to My Plans'), findsNothing);
      expect(
        h.suggestedRequests.map((r) => r.method),
        everyElement(ApiMethod.get),
      );
    },
  );

  testWidgets('late suggestion details are hidden after account replacement', (
    tester,
  ) async {
    final h = _Harness();
    final pending = Completer<TransportResponse>();
    h.mock(
      (request) => switch (request.uri.path) {
        _path => _json([_trip()]),
        '$_path/$_tripId' => pending.future,
        _ => fail('Unexpected request: ${request.uri.path}'),
      },
    );
    await h.openTraveller(tester);
    await _tap(tester, 'Suggested Trips');
    await tester.tap(find.text('Shared hill-country trip'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(
      tester
          .widget<CircularProgressIndicator>(
            find.byType(CircularProgressIndicator),
          )
          .semanticsLabel,
      'Loading suggested trip details',
    );

    await h.session.authenticate(_otherCredential);
    pending.complete(_json(_trip()));
    await tester.pumpAndSettle();

    expect(find.text('Shared hill-country trip'), findsNothing);
    expect(find.text('Saving this suggestion is unavailable'), findsNothing);
    expect(find.text('Create a new trip'), findsNothing);
    expect(h.suggestedRequests, hasLength(2));
    expect(
      h.suggestedRequests.map((r) => r.method),
      everyElement(ApiMethod.get),
    );
  });

  testWidgets('loading and a successful empty list are distinct', (
    tester,
  ) async {
    final h = _Harness();
    final pending = Completer<TransportResponse>();
    h.mock((_) => pending.future);
    await h.openTraveller(tester);
    await tester.tap(find.text('Suggested Trips'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final loading = tester.widget<CircularProgressIndicator>(
      find.byType(CircularProgressIndicator),
    );
    expect(loading.semanticsLabel, 'Loading suggested trips');
    expect(find.text('No suggested trips yet'), findsNothing);
    pending.complete(_json([]));
    await tester.pumpAndSettle();
    expect(find.text('No suggested trips yet'), findsOneWidget);
    expect(h.suggestedRequests.single.uri.queryParameters, {'limit': '20'});
  });

  testWidgets(
    'network and server failures remain errors until Retry succeeds',
    (tester) async {
      final h = _Harness();
      var attempt = 0;
      h.mock((_) {
        if (++attempt == 1) throw const TransportFailure();
        if (attempt == 2) return const TransportResponse(503, []);
        return _json([_trip()]);
      });
      await h.openTraveller(tester);
      await _tap(tester, 'Suggested Trips');
      expect(find.text('Check your connection and try again.'), findsOneWidget);
      expect(find.text('No suggested trips yet'), findsNothing);
      await _tap(tester, 'Retry');
      expect(find.textContaining('temporarily unavailable'), findsOneWidget);
      expect(find.text('No suggested trips yet'), findsNothing);
      await _tap(tester, 'Retry');
      expect(find.text('Shared hill-country trip'), findsOneWidget);
      expect(h.suggestedRequests.map((r) => r.method), [
        ApiMethod.get,
        ApiMethod.get,
        ApiMethod.get,
      ]);
    },
  );

  for (final (status, message) in [
    (403, 'Your account cannot access this suggested trip information.'),
    (404, 'This suggested trip is no longer available.'),
  ]) {
    testWidgets('detail HTTP $status offers a controlled error and retry', (
      tester,
    ) async {
      final h = _Harness();
      var allowDetails = false;
      h.mock(
        (request) => request.uri.path == _path
            ? _json([_trip()])
            : allowDetails
            ? _json(_trip())
            : TransportResponse(status, const []),
      );
      await h.openTraveller(tester);
      await _tap(tester, 'Suggested Trips');
      await _tap(tester, 'Shared hill-country trip');
      expect(find.text(message), findsOneWidget);
      expect(find.text('No suggested trips yet'), findsNothing);
      allowDetails = true;
      await _tap(tester, 'Retry');
      expect(find.text('Suggested Trip Details'), findsOneWidget);
    });
  }

  testWidgets(
    'a 401 sends the user through the existing expired sign-in flow',
    (tester) async {
      final h = _Harness();
      h.mock((_) => const TransportResponse(401, []));
      await h.openTraveller(tester);
      await _tap(tester, 'Suggested Trips');
      expect(find.text('Your session ended. Sign in again.'), findsOneWidget);
      expect(find.text('No suggested trips yet'), findsNothing);
      expect(h.session.state.status, SessionStatus.expired);
      expect(h.suggestedRequests.single.method, ApiMethod.get);
    },
  );
}
