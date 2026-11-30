import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wayhunter_mobile/app/bootstrap/foundation_services.dart';
import 'package:wayhunter_mobile/app/router/app_router.dart';
import 'package:wayhunter_mobile/app/router/app_routes.dart';
import 'package:wayhunter_mobile/core/auth/session_controller.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/services/device_interfaces.dart';
import 'package:wayhunter_mobile/core/storage/credential_store.dart';
import 'package:wayhunter_mobile/shared/domain/models/navigation_refs.dart';

const _nearby = '/api/mobile/trip-plans/nearby';
const _weather = '/api/mobile/trip-plans/weather';
const _forecast = '$_weather/forecast';
const _placeDetails = '/api/mobile/trip-plans/places/test_place';
const _firstOwner = '10000000-0000-0000-0000-000000000001';
const _secondOwner = '10000000-0000-0000-0000-000000000002';
const _place = {
  'providerPlaceId': 'test_place',
  'name': 'Seaside café',
  'latitude': 6.928,
  'longitude': 79.86,
  'providerName': 'GooglePlaces',
};

void main() {
  testWidgets(
    'Nearby opens from Traveller and reuses read-only Place Details',
    (tester) async {
      final h = _Harness()
        ..transport.respond = (request) => switch (request.uri.path) {
          _nearby => _json(_nearbyResult()),
          _placeDetails => _json({..._place, 'isVerified': false}),
          _ => fail('Unexpected request'),
        };
      await h.open(tester, 'Nearby Places');
      expect(h.location.reads, 0);
      expect(h.transport.requests, isEmpty);

      await _tap(tester, 'Find nearby places');
      expect(h.transport.requests.single.uri.path, _nearby);
      expect(h.transport.requests.single.uri.queryParameters, {
        'latitude': '6.927',
        'longitude': '79.86',
        'category': 'food',
      });
      expect(
        h.transport.requests.single.headers['Authorization'],
        'Bearer owner-one',
      );
      expect(find.text('Food within 1000 m'), findsOneWidget);
      expect(find.text('Unverified external suggestions.'), findsOneWidget);
      expect(find.text('GooglePlaces · 6.92800, 79.86000'), findsOneWidget);
      await _tap(tester, 'Seaside café');
      expect(find.text('Place details'), findsOneWidget);
      expect(find.text('Seaside café'), findsOneWidget);
      expect(find.text('Use this place'), findsNothing);
      expect(h.transport.requests.last.uri.path, _placeDetails);
      expect(h.transport.requests.length, 2);
    },
  );

  testWidgets('Nearby category selection and double taps send one lookup', (
    tester,
  ) async {
    final reply = Completer<TransportResponse>();
    final h = _Harness()..transport.respond = (_) => reply.future;
    await h.open(tester, 'Nearby Places');
    await tester.tap(
      find.byWidgetPredicate((widget) => widget is DropdownButtonFormField),
    );
    await tester.pumpAndSettle();
    await _tap(tester, 'Hospitals');
    final search = find.text('Find nearby places');
    await tester.tap(search);
    await tester.tap(search);
    await tester.pump();
    expect(h.location.reads, 1);
    expect(
      h.transport.requests.single.uri.queryParameters['category'],
      'hospital',
    );
    final progress = tester.widget<CircularProgressIndicator>(
      find.byType(CircularProgressIndicator),
    );
    expect(progress.semanticsLabel, 'Finding nearby places');
    reply.complete(_json(_nearbyResult(places: [])));
    await tester.pumpAndSettle();
    expect(find.text('No nearby places found'), findsOneWidget);
  });

  testWidgets('denied permission and disabled GPS never call the backend', (
    tester,
  ) async {
    final h = _Harness()..location.permission = DevicePermissionStatus.denied;
    await h.open(tester, 'Nearby Places');
    await _tap(tester, 'Find nearby places');
    expect(
      find.text('Allow location permission to use your current location.'),
      findsOneWidget,
    );
    expect(h.location.prompts, 1);
    expect(h.location.reads, 0);
    expect(h.transport.requests, isEmpty);

    h.location.permission = DevicePermissionStatus.granted;
    h.location.failure = const LocationReadException(
      LocationFailure.serviceDisabled,
    );
    await _tap(tester, 'Retry');
    expect(find.textContaining('Turn on device Location'), findsOneWidget);
    expect(h.transport.requests, isEmpty);
  });

  testWidgets(
    'Nearby retry handles offline, bad payload and provider failure',
    (tester) async {
      final h = _Harness();
      h.transport.respond = (_) => switch (h.transport.requests.length) {
        1 => throw const TransportFailure(),
        2 => _json(
          _nearbyResult(
            places: [
              {..._place, 'latitude': 91},
            ],
          ),
        ),
        3 => const TransportResponse(503, []),
        _ => _json(_nearbyResult()),
      };
      await h.open(tester, 'Nearby Places');
      await _tap(tester, 'Find nearby places');
      expect(
        find.textContaining('Check your internet connection'),
        findsOneWidget,
      );
      await _tap(tester, 'Retry');
      expect(
        find.text('The service returned unexpected data.'),
        findsOneWidget,
      );
      await _tap(tester, 'Retry');
      expect(
        find.text('The provider is unavailable right now.'),
        findsOneWidget,
      );
      await _tap(tester, 'Retry');
      expect(find.text('Seaside café'), findsOneWidget);
      expect(h.transport.requests.length, 4);
    },
  );

  testWidgets('Weather shows Celsius, stale timestamps and explicit forecast', (
    tester,
  ) async {
    final h = _Harness()
      ..transport.respond = (request) => switch (request.uri.path) {
        _weather => _json(_current(status: 'stale')),
        _forecast => _json(_forecastResult()),
        _ => fail('Unexpected request'),
      };
    await h.open(tester, 'Weather');
    expect(h.location.reads, 0);
    await _tap(tester, 'Use current location');
    expect(find.text('28.5 °C · Cloudy'), findsOneWidget);
    expect(find.textContaining('Stale weather'), findsOneWidget);
    expect(find.textContaining('Observed '), findsOneWidget);
    expect(find.textContaining('Cached '), findsOneWidget);
    expect(h.transport.requests.single.uri.path, _weather);
    await _tap(tester, 'Load forecast');
    expect(find.text('24 °C · Light rain'), findsOneWidget);
    expect(find.textContaining('Retrieved '), findsOneWidget);
    expect(find.textContaining('(local time)'), findsNWidgets(4));
    expect(h.transport.requests.last.uri.path, _forecast);
    expect(h.transport.requests.last.uri.queryParameters, {
      'latitude': '6.927',
      'longitude': '79.86',
    });
    expect(h.location.reads, 1);
  });

  testWidgets(
    'Forecast retry preserves valid current weather and handles empty data',
    (tester) async {
      final h = _Harness();
      h.transport.respond = (request) => switch (request.uri.path) {
        _weather => _json(_current()),
        _forecast when h.transport.requests.length == 2 =>
          const TransportResponse(503, []),
        _forecast when h.transport.requests.length == 3 => _json({
          ..._forecastResult(),
          'latitude': 42,
        }),
        _forecast => _json(_forecastResult(forecasts: [])),
        _ => fail('Unexpected request'),
      };
      await h.open(tester, 'Weather');
      await _tap(tester, 'Use current location');
      await _tap(tester, 'Load forecast');
      expect(
        find.text('The provider is unavailable right now.'),
        findsOneWidget,
      );
      await _tap(tester, 'Retry');
      expect(
        find.text('The service returned unexpected data.'),
        findsOneWidget,
      );
      await _tap(tester, 'Retry');
      expect(find.text('No forecast available'), findsOneWidget);
      expect(find.text('28.5 °C · Cloudy'), findsOneWidget);
      expect(
        h.transport.requests.where((r) => r.uri.path == _weather).length,
        1,
      );
    },
  );

  for (final (status, label) in [
    (401, 'Session expired'),
    (403, 'Access denied'),
    (404, 'This service is unavailable on the connected backend.'),
    (429, 'Daily lookup limit reached'),
    (500, 'The server could not complete the lookup.'),
    (503, 'The provider is unavailable right now.'),
  ]) {
    testWidgets(
      'Weather handles HTTP $status without showing fabricated data',
      (tester) async {
        final h = _Harness()
          ..transport.respond = (_) => TransportResponse(status, []);
        await h.open(tester, 'Weather');
        await _tap(tester, 'Use current location');
        expect(find.text(label), findsOneWidget);
        expect(find.textContaining('°C'), findsNothing);
        expect(h.transport.requests.length, 1);
      },
    );
  }

  testWidgets(
    'Weather ignores a late current lookup from an older device location',
    (tester) async {
      final pending = Completer<TransportResponse>();
      final h = _Harness();
      h.transport.respond = (request) =>
          request.uri.queryParameters['latitude'] == '6.927'
          ? pending.future
          : _json(_current(condition: 'Clear', latitude: 7));
      await h.open(tester, 'Weather');
      final action = find.text('Use current location');
      await tester.tap(action);
      await tester.pump();
      await tester.pump();
      h.location.latitude = 7;
      await _tap(tester, 'Use current location');
      expect(find.text('28.5 °C · Clear'), findsOneWidget);
      pending.complete(_json(_current(condition: 'Old location')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Old location'), findsNothing);
    },
  );

  testWidgets('account switch and logout suppress pending Nearby results', (
    tester,
  ) async {
    final pending = Completer<TransportResponse>();
    final h = _Harness()..transport.respond = (_) => pending.future;
    await h.open(tester, 'Nearby Places');
    await tester.tap(find.text('Find nearby places'));
    await tester.pump();
    expect(h.transport.requests.length, 1);
    await h.signIn(_secondOwner, 'owner-two');
    pending.complete(_json(_nearbyResult()));
    await tester.pumpAndSettle();
    expect(find.text('Seaside café'), findsNothing);
    expect(h.transport.requests.length, 1);
    await h.session.clear();
    await tester.pumpAndSettle();
    expect(find.text('Session expired'), findsOneWidget);
  });

  testWidgets('logout during Weather location read prevents a lookup', (
    tester,
  ) async {
    final pending = Completer<LocationSample>();
    final h = _Harness()..location.pending = pending.future;
    await h.open(tester, 'Weather');
    await tester.tap(find.text('Use current location'));
    await tester.pump();
    expect(h.location.reads, 1);
    await h.session.clear();
    pending.complete(h.location.sample);
    await tester.pumpAndSettle();
    expect(find.text('Session expired'), findsOneWidget);
    expect(h.transport.requests, isEmpty);
  });
}

Future<void> _tap(WidgetTester tester, String label) async {
  final target = find.text(label).hitTestable();
  if (target.evaluate().isEmpty) await tester.ensureVisible(find.text(label));
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Map<String, Object?> _nearbyResult({List<Object?> places = const [_place]}) => {
  'radiusMeters': 1000,
  'hunterVerified': false,
  'places': places,
};

Map<String, Object?> _current({
  String status = 'fresh',
  String condition = 'Cloudy',
  double latitude = 6.927,
}) => {
  'status': status,
  'fromCache': status == 'stale',
  'cachedAtUtc': '2026-11-29T09:00:00+00:00',
  'observation': {
    'latitude': latitude,
    'longitude': 79.86,
    'temperatureCelsius': 28.5,
    'condition': condition,
    'observedAtUtc': '2026-11-29T08:00:00+00:00',
    'providerName': 'OpenWeatherMap',
  },
};

Map<String, Object?> _forecastResult({
  List<Object?> forecasts = const [
    {
      'forecastAtUtc': '2026-11-29T11:00:00+00:00',
      'temperatureCelsius': 24,
      'condition': 'Light rain',
    },
  ],
}) => {
  'status': 'fresh',
  'latitude': 6.927,
  'longitude': 79.86,
  'retrievedAtUtc': '2026-11-29T09:00:00+00:00',
  'providerName': 'OpenWeatherMap',
  'forecasts': forecasts,
};

TransportResponse _json(Object? value) =>
    TransportResponse(200, utf8.encode(jsonEncode(value)));

class _Harness {
  final _Transport transport = _Transport();
  final _Device location = _Device();
  final SessionController session = SessionController(_Store());

  Future<void> signIn(String owner, String token) => session.authenticate(
    SessionCredential(user: UserRef(owner), accessToken: token),
  );

  Future<void> open(WidgetTester tester, String action) async {
    await tester.binding.setSurfaceSize(const Size(800, 1150));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await signIn(_firstOwner, 'owner-one');
    final router = AppRouter((_) {});
    await tester.pumpWidget(
      FoundationServices(
        api: ApiClient(
          baseUrl: Uri.https('example.invalid'),
          transport: transport,
          tokens: session,
          captureUnauthorizedHandler: session.captureUnauthorizedHandler,
        ),
        session: session,
        location: location,
        permissions: location,
        child: MaterialApp(
          onGenerateRoute: router.onGenerateRoute,
          home: Scaffold(
            body: Builder(
              builder: (context) =>
                  router.destination(context, AppRoutes.traveller),
            ),
          ),
        ),
      ),
    );
    await _tap(tester, action);
  }
}

class _Device implements DevicePermissions, CurrentLocation {
  DevicePermissionStatus permission = DevicePermissionStatus.granted;
  LocationReadException? failure;
  Future<LocationSample>? pending;
  double latitude = 6.927;
  int prompts = 0;
  int reads = 0;

  LocationSample get sample => LocationSample(
    latitude: latitude,
    longitude: 79.86,
    accuracyMeters: 10,
    capturedAt: DateTime.utc(2026, 11, 29),
  );

  @override
  Future<DevicePermissionStatus> check(DevicePermission _) async => permission;

  @override
  Future<DevicePermissionStatus> request(DevicePermission _) async {
    prompts++;
    return permission;
  }

  @override
  Future<LocationSample> read() async {
    reads++;
    if (failure case final error?) throw error;
    return pending ?? sample;
  }
}

class _Transport implements HttpTransport {
  final requests = <TransportRequest>[];
  FutureOr<TransportResponse> Function(TransportRequest) respond = (_) =>
      fail('Unexpected backend request');

  @override
  Future<TransportResponse> send(TransportRequest request) async {
    expect(request.method, ApiMethod.get);
    expect(request.body, isNull);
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
