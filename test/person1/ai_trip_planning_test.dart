import 'package:wayhunter_mobile/app/navigation/wayhunter_shell.dart';
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wayhunter_mobile/app/bootstrap/bootstrap.dart';
import 'package:wayhunter_mobile/app/bootstrap/foundation_services.dart';
import 'package:wayhunter_mobile/app/wayhunter_app.dart';
import 'package:wayhunter_mobile/core/auth/session_controller.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/storage/credential_store.dart';
import 'package:wayhunter_mobile/features/traveller/planning/data/ai_trip_generator.dart';
import 'package:wayhunter_mobile/features/traveller/planning/domain/ai_trip_itinerary.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/trip_editor.dart';
import 'package:wayhunter_mobile/shared/domain/models/navigation_refs.dart';

const _base = '/api/mobile/trip-plans';
const _generatePath = '$_base/ai/generate';
const _planId = '10000000-0000-0000-0000-000000000001';
const _userId = '10000000-0000-0000-0000-000000000002';
const _start = '2026-12-02';
const _end = '2026-12-04';
const _credential = SessionCredential(
  user: UserRef(_userId),
  accessToken: 'synthetic-ai-session',
);
const _editedPlan = {
  'tripPlanId': _planId,
  'tripName': 'Edited draft',
  'startDate': _start,
  'endDate': _end,
  'budgetLkr': 4000,
  'vehicleType': 'Van',
  'headcount': 2,
  'stops': [],
};
const _stop = {
  'placeName': 'Suggested Stop A',
  'providerPlaceId': 'unverified-provider-id',
  'arrivalTime': '10:30:00',
  'estimatedCostLkr': 350,
};
const _suggestion = {
  'days': [
    {
      'date': _start,
      'stops': [_stop],
    },
    {
      'date': _end,
      'stops': [
        {'placeName': 'Suggested Stop B', 'estimatedCostLkr': 150},
      ],
    },
  ],
  'estimatedTotalCostLkr': 500,
  'requiresUserReview': true,
};

class _Store implements CredentialStore {
  SessionCredential? _credentialValue = _credential;

  @override
  Future<SessionCredential?> read() async => _credentialValue;

  @override
  Future<void> write(SessionCredential credential) async =>
      _credentialValue = credential;

  @override
  Future<void> clear() async => _credentialValue = null;
}

class _Transport implements HttpTransport {
  final requests = <TransportRequest>[];
  FutureOr<TransportResponse> Function(TransportRequest)? respond;

  @override
  Future<TransportResponse> send(TransportRequest request) async {
    requests.add(request);
    return switch (request.uri.path) {
      '/api/mobile/identity/me' => _json(200, {
        'userId': _userId,
        'displayName': 'Synthetic traveller',
        'email': 'traveller@example.invalid',
      }),
      '/api/mobile/advertisements/active' => _json(200, []),
      '/api/mobile/auth/logout' => const TransportResponse(204, []),
      _ =>
        respond?.call(request) ??
            fail('Unexpected request to ${request.uri.path}'),
    };
  }
}

TransportResponse _json(int status, Object? body) =>
    TransportResponse(status, utf8.encode(jsonEncode(body)));

class _Harness {
  final session = SessionController(_Store());
  final transport = _Transport();
  late final client = ApiClient(
    baseUrl: Uri.https('example.invalid'),
    transport: transport,
    tokens: session,
    captureUnauthorizedHandler: session.captureUnauthorizedHandler,
  );

  Future<void> open(WidgetTester tester, {bool useMockHttp = false}) async {
    await tester.pumpWidget(
      FoundationServices(
        api: client,
        session: session,
        aiTripGenerationSource: useMockHttp
            ? HttpAiTripGenerationSource(client, session)
            : const PreviewAiTripGenerationSource(),
        child: const WayhunterApp.authenticated(apiConfigured: true),
      ),
    );
    await tester.pumpAndSettle();
    await _tap(tester, find.byKey(const ValueKey('home-module-traveler')));
  }

  Iterable<TransportRequest> get generations =>
      transport.requests.where((request) => request.uri.path == _generatePath);

  Iterable<TransportRequest> get writes => transport.requests.where(
    (request) => request.uri.path == _base && request.method == ApiMethod.post,
  );
}

final _aiEntry = find.text('AI Trip Planning');
final _generate = find.widgetWithText(FilledButton, 'Generate Trip');

Future<void> _show(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      150,
      scrollable: find
          .byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                widget.axisDirection == AxisDirection.down,
          )
          .first,
    );
  }
  await tester.ensureVisible(finder);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.pumpAndSettle();
  await _show(tester, finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder _input(String label) => find.widgetWithText(TextFormField, label);

Future<void> _enter(WidgetTester tester, String label, String value) async {
  final field = _input(label);
  await _show(tester, field);
  await tester.enterText(field, value);
  await tester.pump();
}

Future<void> _preferences(WidgetTester tester) async {
  await _tap(tester, _aiEntry);
  await _fillPreferences(tester);
}

Future<void> _fillPreferences(WidgetTester tester) async {
  for (final entry in const {
    'Start location': '  Input origin  ',
    'Destination': 'Input destination',
    'Start date': _start,
    'End date': _end,
    'Budget (LKR)': '4000',
    'Vehicle type': 'Van',
    'Group size': '2',
    'Preferences (optional)': '  A scenic route  ',
  }.entries) {
    await _enter(tester, entry.key, entry.value);
  }
}

Future<void> _beginPendingGeneration(WidgetTester tester) async {
  await _show(tester, _generate);
  final generate = tester.widget<FilledButton>(_generate).onPressed!;
  generate();
  generate();
  await tester.pump();
  expect(tester.widget<FilledButton>(_generate).onPressed, isNull);
  expect(find.bySemanticsLabel('Generating trip'), findsOneWidget);
}

void main() {
  testWidgets('Traveller opens the default local preview and can discard it', (
    tester,
  ) async {
    expect(const AppConfig().enableLiveAiTripGeneration, isFalse);
    expect(AppConfig.fromEnvironment().enableLiveAiTripGeneration, isFalse);
    final h = _Harness();
    await h.open(tester);
    expect(find.text('Create New Trip'), findsOneWidget);
    expect(find.text('My Plans'), findsOneWidget);
    expect(find.text('Suggested Trips'), findsOneWidget);
    await _tap(tester, _aiEntry);
    expect(
      find.text('Mock preview. Generate Trip uses a local sample.'),
      findsOneWidget,
    );
    await _fillPreferences(tester);
    await _tap(tester, _generate);
    expect(find.text('Review AI suggestion'), findsOneWidget);
    expect(find.text('Input destination'), findsOneWidget);
    expect(h.generations, isEmpty);
    expect(h.writes, isEmpty);
    await _tap(tester, find.text('Discard suggestion'));
    expect(_aiEntry, findsOneWidget);
    expect(find.text('Input destination'), findsOneWidget);
    expect(find.text('Review AI suggestion'), findsNothing);
    expect(
      h.transport.requests.every((r) => r.method == ApiMethod.get),
      isTrue,
    );
  });

  testWidgets('Invalid preferences are caught before generation', (
    tester,
  ) async {
    final h = _Harness();
    await h.open(tester, useMockHttp: true);
    await _tap(tester, _aiEntry);
    await _enter(tester, 'Start date', _end);
    await _enter(tester, 'End date', _start);
    await _enter(tester, 'Budget (LKR)', '-10');
    await _enter(tester, 'Group size', '0');
    await _tap(tester, _generate);
    expect(find.text('Enter a start location.'), findsOneWidget);
    expect(find.text('Enter a destination.'), findsOneWidget);
    expect(
      find.text('End date must be on or after start date.'),
      findsOneWidget,
    );
    expect(find.textContaining('Enter a nonnegative amount'), findsOneWidget);
    expect(find.textContaining('Enter a valid group size'), findsOneWidget);
    expect(h.generations, isEmpty);
  });

  testWidgets('Review seeds an editable draft and only explicit Save writes', (
    tester,
  ) async {
    final h = _Harness();
    h.transport.respond = (request) {
      if (request.uri.path == _generatePath) {
        expect(request.method, ApiMethod.post);
        expect(request.uri.hasQuery, isFalse);
        expect(request.headers['Authorization'], 'Bearer synthetic-ai-session');
        expect(jsonDecode(request.body!), {
          'startLocation': 'Input origin',
          'destination': 'Input destination',
          'startDate': _start,
          'endDate': _end,
          'budgetLkr': 4000,
          'vehicleType': 'Van',
          'headcount': 2,
          'preferences': 'A scenic route',
        });
        return _json(200, _suggestion);
      }
      if (request.uri.path == '$_base/$_planId') {
        expect(request.method, ApiMethod.get);
        return _json(200, _editedPlan);
      }
      expect(request.uri.path, _base);
      expect(request.method, ApiMethod.post);
      expect(
        jsonDecode(request.body!),
        {..._editedPlan}
          ..removeWhere((key, _) => key == 'tripPlanId' || key == 'stops')
          ..['initialStops'] = [
            {'name': 'Suggested Stop B'},
            {'name': 'Edited stop'},
          ],
      );
      return _json(201, _editedPlan);
    };
    await h.open(tester, useMockHttp: true);
    await _preferences(tester);
    await _tap(tester, _generate);
    expect(find.text('Review AI suggestion'), findsOneWidget);
    expect(find.text('Estimated total LKR 500'), findsOneWidget);
    expect(find.text('Arrival 10:30:00 · Estimated LKR 350'), findsOneWidget);
    expect(find.text('unverified-provider-id'), findsNothing);
    expect(h.writes, isEmpty);

    await _tap(tester, find.text('Review and edit'));
    expect(find.byType(TripEditor), findsOneWidget);
    expect(find.text('Create New Trip'), findsOneWidget);
    expect(find.text('Input destination'), findsOneWidget);
    await _enter(tester, 'Trip name', 'Edited draft');
    await _tap(tester, find.text('Next \u00B7 Build Route'));
    expect(find.text('Search a place'), findsOneWidget);
    expect(find.text('Pick on map'), findsOneWidget);
    await _tap(tester, find.byTooltip('Edit Suggested Stop A'));
    await _enter(tester, 'Stop name', 'Edited stop');
    await _tap(tester, find.text('Update stop'));
    await _tap(tester, find.byTooltip('Move Suggested Stop B up'));
    await _tap(tester, find.text('Review trip'));
    expect(find.text('1. Suggested Stop B'), findsOneWidget);
    expect(find.text('2. Edited stop'), findsOneWidget);
    expect(h.writes, isEmpty);
    await _tap(tester, find.text('Save trip'));
    expect(h.generations, hasLength(1));
    expect(h.writes, hasLength(1));
  });

  for (final (status, code, title) in [
    (400, 'INVALID_AI_TRIP_REQUEST', 'Trip preferences were rejected'),
    (429, 'AI_DAILY_LIMIT_REACHED', 'Daily AI limit reached'),
    (503, 'AI_TRIP_UNAVAILABLE', 'AI provider unavailable'),
    (502, 'INVALID_AI_RESPONSE', 'No usable suggestion'),
  ]) {
    testWidgets('AI generation handles HTTP $status', (tester) async {
      final h = _Harness();
      h.transport.respond = (request) {
        expect(request.uri.path, _generatePath);
        return _json(status, {'code': code});
      };
      await h.open(tester, useMockHttp: true);
      await _preferences(tester);
      await _tap(tester, _generate);
      await _show(tester, find.text(title));
      expect(find.text(title), findsOneWidget);
      expect(find.text('Review and edit'), findsNothing);
      expect(h.writes, isEmpty);
    });
  }

  testWidgets('AI generation retries a timeout and a connection failure', (
    tester,
  ) async {
    final h = _Harness();
    var attempts = 0;
    h.transport.respond = (request) {
      expect(request.uri.path, _generatePath);
      switch (++attempts) {
        case 1:
          return _json(504, {'code': 'AI_PROVIDER_TIMEOUT'});
        case 2:
          throw const TransportFailure();
        default:
          return _json(200, _suggestion);
      }
    };
    await h.open(tester, useMockHttp: true);
    await _preferences(tester);
    await _tap(tester, _generate);
    expect(find.text('Generation timed out'), findsOneWidget);
    await _tap(tester, find.text('Retry'));
    expect(find.text('Connection interrupted'), findsOneWidget);
    await _tap(tester, find.text('Retry'));
    expect(find.text('Review AI suggestion'), findsOneWidget);
    expect(h.generations, hasLength(3));
    expect(h.generations.map((r) => r.body).toSet(), hasLength(1));
    expect(h.writes, isEmpty);
  });

  testWidgets('An AI generation 401 expires the session', (tester) async {
    final h = _Harness();
    h.transport.respond = (request) {
      expect(request.uri.path, _generatePath);
      return const TransportResponse(401, []);
    };
    await h.open(tester, useMockHttp: true);
    await _preferences(tester);
    await _tap(tester, _generate);
    expect(find.text('Your session ended. Sign in again.'), findsOneWidget);
    expect(h.session.state.status, SessionStatus.expired);
    expect(h.writes, isEmpty);
  });

  testWidgets('An empty AI proposal cannot enter the editor', (tester) async {
    final h = _Harness();
    h.transport.respond = (_) => _json(200, {..._suggestion, 'days': []});
    await h.open(tester, useMockHttp: true);
    await _preferences(tester);
    await _tap(tester, _generate);
    expect(find.text('No usable suggestion'), findsOneWidget);
    expect(find.text('Review and edit'), findsNothing);
    expect(h.writes, isEmpty);
  });

  test('AI parsing rejects malformed or out-of-range proposals', () {
    final request = AiTripRequest(
      startLocation: 'Origin',
      destination: 'Destination',
      startDate: DateTime.parse(_start),
      endDate: DateTime.parse(_end),
      budgetLkr: 0,
      vehicleType: 'Van',
      headcount: 1,
    );
    final day = {
      'date': _start,
      'stops': [_stop],
    };
    for (final json in [
      {..._suggestion, 'requiresUserReview': false},
      {..._suggestion, 'estimatedTotalCostLkr': -1},
      {
        ..._suggestion,
        'days': [day, day],
      },
      {
        ..._suggestion,
        'days': [
          {...day, 'date': '2026-12-05'},
        ],
      },
      {
        ..._suggestion,
        'days': [
          {...day, 'stops': []},
        ],
      },
      {
        ..._suggestion,
        'days': [
          {
            ...day,
            'stops': [
              {'placeName': 'Incomplete'},
            ],
          },
        ],
      },
      {
        ..._suggestion,
        'days': [
          {
            ...day,
            'stops': [
              {..._stop, 'arrivalTime': '25:00:00'},
            ],
          },
        ],
      },
    ]) {
      expect(
        () => AiTripItinerary.fromJson(json, request),
        throwsA(
          isA<ApiException>().having(
            (error) => error.kind,
            'kind',
            ApiError.invalidResponse,
          ),
        ),
      );
    }
  });

  test('An oversized UTF-8 request never reaches the transport', () async {
    final h = _Harness();
    addTearDown(h.session.dispose);
    await h.session.restore();
    final generator = AiTripGenerator(
      HttpAiTripGenerationSource(h.client, h.session),
    );
    final request = AiTripRequest(
      startLocation: 'Origin',
      destination: 'Destination',
      startDate: DateTime.parse(_start),
      endDate: DateTime.parse(_end),
      budgetLkr: 0,
      vehicleType: 'Van',
      headcount: 1,
      preferences: 'é' * 8192,
    );
    await expectLater(
      generator.generate(request),
      throwsA(
        isA<ApiException>().having((e) => e.statusCode, 'statusCode', 413),
      ),
    );
    expect(h.transport.requests, isEmpty);
  });

  testWidgets('Duplicate suggested stops can be corrected before review', (
    tester,
  ) async {
    final h = _Harness();
    h.transport.respond = (_) => _json(200, {
      ..._suggestion,
      'days': [
        {
          'date': _start,
          'stops': [
            _stop,
            {..._stop, 'placeName': 'SUGGESTED STOP A'},
          ],
        },
      ],
    });
    await h.open(tester, useMockHttp: true);
    await _preferences(tester);
    await _tap(tester, _generate);
    await _tap(tester, find.text('Review and edit'));
    await _tap(tester, find.text('Continue'));
    await _tap(tester, find.text('Review trip'));
    expect(
      find.text('Rename or remove duplicate stops before reviewing.'),
      findsOneWidget,
    );
    expect(find.text('Save trip'), findsNothing);
    await _tap(tester, find.byTooltip('Remove SUGGESTED STOP A'));
    await _tap(tester, find.text('Review trip'));
    expect(find.text('Save trip'), findsOneWidget);
    expect(h.writes, isEmpty);
  });

  testWidgets(
    'Pending generation rejects duplicate activation and late data on back',
    (tester) async {
      final h = _Harness();
      final pending = Completer<TransportResponse>();
      h.transport.respond = (_) => pending.future;
      await h.open(tester, useMockHttp: true);
      await _preferences(tester);
      await _beginPendingGeneration(tester);
      expect(h.generations, hasLength(1));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      pending.complete(_json(200, _suggestion));
      await tester.pumpAndSettle();
      expect(find.text('Create New Trip'), findsOneWidget);
      expect(find.text('Review AI suggestion'), findsNothing);
      expect(h.writes, isEmpty);
    },
  );

  for (final switchAccount in [false, true]) {
    testWidgets(
      'Pending generation discards data on ${switchAccount ? 'account switch' : 'sign-out'}',
      (tester) async {
        final h = _Harness();
        final pending = Completer<TransportResponse>();
        h.transport.respond = (_) => pending.future;
        await h.open(tester, useMockHttp: true);
        await _preferences(tester);
        await _beginPendingGeneration(tester);
        if (switchAccount) {
          await h.session.authenticate(
            const SessionCredential(
              user: UserRef('10000000-0000-0000-0000-000000000009'),
              accessToken: 'synthetic-replacement-session',
            ),
          );
        } else {
          await h.session.clear();
        }
        pending.complete(_json(200, _suggestion));
        await tester.pumpAndSettle();
        expect(find.byType(WayhunterAnimatedNavigationBar), findsNothing);
        expect(find.text('Review AI suggestion'), findsNothing);
        expect(h.generations, hasLength(1));
        expect(h.writes, isEmpty);
      },
    );
  }
}
