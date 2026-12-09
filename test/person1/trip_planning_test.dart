import 'package:wayhunter_mobile/app/navigation/wayhunter_shell.dart';
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
// The platform interface replaces the native Google Maps view in widget tests.
// ignore: depend_on_referenced_packages
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'package:wayhunter_mobile/app/bootstrap/foundation_services.dart';
import 'package:wayhunter_mobile/app/wayhunter_app.dart';
import 'package:wayhunter_mobile/core/auth/session_controller.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/services/device_interfaces.dart';
import 'package:wayhunter_mobile/core/storage/credential_store.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_states.dart';
import 'package:wayhunter_mobile/features/traveller/active_trip/data/trip_sessions_api.dart';
import 'package:wayhunter_mobile/features/traveller/planning/data/trip_plans_api.dart';
import 'package:wayhunter_mobile/features/traveller/planning/domain/trip_plan.dart';
import 'package:wayhunter_mobile/features/traveller/planning/domain/trip_route_preview.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/traveller_screens.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/trip_editor.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/trip_route_review.dart';
import 'package:wayhunter_mobile/shared/domain/models/navigation_refs.dart';

const _id = '10000000-0000-0000-0000-000000000001';
const _stopA = '10000000-0000-0000-0000-000000000002';
const _stopB = '10000000-0000-0000-0000-000000000003';
const _owner = '10000000-0000-0000-0000-000000000004';
const _version = 'AAAAAAAAAAE=';
const _nextVersion = 'AAAAAAAAAAI=';
const _base = '/api/mobile/trip-plans';
const _placeSearchPath = '$_base/places/search';
const _placeId = 'provider-Place_1';
const _placeDetailsPath = '$_base/places/$_placeId';
const _place = {
  'providerPlaceId': _placeId,
  'name': 'Jaffna Fort',
  'latitude': 9.661,
  'longitude': 80.01,
  'providerName': 'GooglePlaces',
  'isVerified': false,
};
const _previewPath = '$_base/routes/preview';
const _routePreview = {
  'routeGeometry': [
    {'latitude': 7.5, 'longitude': 80},
    {'latitude': 8, 'longitude': 81.5},
  ],
  'distanceKm': 42.5,
  'estimatedDurationMinutes': 52,
  'providerName': 'GoogleRoutes',
  'encodedPolyline': null,
  'trafficAware': false,
};

Map<String, Object?> _stop(String id, String name, int index) => {
  'stopId': id,
  'name': name,
  'orderIndex': index,
  'placeId': null,
  'latitude': null,
  'longitude': null,
};

Map<String, Object?> _plan({
  String name = 'Synthetic trip',
  String version = _version,
  List<Map<String, Object?>> stops = const [],
}) => {
  'tripPlanId': _id,
  'tripName': name,
  'startDate': '2026-11-27',
  'endDate': '2026-11-28',
  'budgetLkr': 8500.50,
  'vehicleType': 'Van',
  'headcount': 3,
  'rowVersion': version,
  'stops': stops,
};

List<Map<String, Object?>> _pinnedStops() => [
  {..._stop(_stopB, 'End', 1), 'latitude': 8, 'longitude': 81.5},
  {..._stop(_stopA, 'Start', 0), 'latitude': 7.5, 'longitude': 80},
];

TransportResponse _json(int status, Object data) =>
    TransportResponse(status, utf8.encode(jsonEncode(data)));

class _TripTransport implements HttpTransport {
  final requests = <TransportRequest>[];
  late FutureOr<TransportResponse> Function(TransportRequest) respond;

  @override
  Future<TransportResponse> send(TransportRequest request) async {
    requests.add(request);
    return respond(request);
  }
}

class _MemoryStore implements CredentialStore {
  SessionCredential? value;
  @override
  Future<SessionCredential?> read() async => value;
  @override
  Future<void> write(SessionCredential credential) async => value = credential;
  @override
  Future<void> clear() async => value = null;
}

class _Harness {
  _Harness({this.handleUnauthorized = false});

  final bool handleUnauthorized;
  final store = _MemoryStore();
  final transport = _TripTransport();
  late final session = SessionController(store);
  late final client = ApiClient(
    baseUrl: Uri.https('example.invalid'),
    transport: transport,
    tokens: session,
    captureUnauthorizedHandler: handleUnauthorized
        ? session.captureUnauthorizedHandler
        : null,
  );

  SessionCredential get credential => const SessionCredential(
    user: UserRef(_owner),
    accessToken: 'synthetic-owner',
  );
  TripPlansApi get api => TripPlansApi(client, session);

  Future<void> open(WidgetTester tester, {_PickerServices? picker}) async {
    store.value = credential;
    await tester.pumpWidget(
      FoundationServices(
        api: client,
        session: session,
        maps: picker ?? const UnavailableDeviceServices(),
        permissions: picker ?? const UnavailableDeviceServices(),
        location: picker ?? const UnavailableDeviceServices(),
        child: const WayhunterApp.authenticated(apiConfigured: true),
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, find.byKey(const ValueKey('home-module-traveler')));
    expect(find.text('Create New Trip'), findsOneWidget);
  }

  void mock(FutureOr<TransportResponse> Function(TransportRequest) respond) {
    transport.respond = (request) {
      if (request.uri.path == '/api/mobile/identity/me') {
        return _json(200, {
          'userId': _owner,
          'displayName': 'Synthetic visitor',
          'email': 'visitor@example.invalid',
        });
      }
      if (request.uri.path == '/api/mobile/advertisements/active') {
        return _json(200, []);
      }
      if (request.uri.path == '/api/mobile/auth/logout') {
        return const TransportResponse(204, []);
      }
      expect(request.headers['Authorization'], 'Bearer synthetic-owner');
      return respond(request);
    };
  }
}

Future<void> tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> openRouteReview(WidgetTester tester) async {
  final review = find.text('Review route');
  await tester.scrollUntilVisible(
    review,
    150,
    scrollable: find.byWidgetPredicate(
      (widget) =>
          widget is Scrollable && widget.axisDirection == AxisDirection.down,
    ),
  );
  await tap(tester, review);
}

Future<void> enter(WidgetTester tester, int index, String value) async {
  final field = find.byType(TextFormField).at(index);
  await tester.ensureVisible(field);
  await tester.enterText(field, value);
  await tester.pump();
}

Map<String, dynamic> body(TransportRequest request) =>
    jsonDecode(request.body!) as Map<String, dynamic>;

class _PickerServices
    implements MapProvider, DevicePermissions, CurrentLocation {
  MapProviderStatus mapStatus = MapProviderStatus.available;
  DevicePermissionStatus permission = DevicePermissionStatus.denied;
  DevicePermissionStatus requestResult = DevicePermissionStatus.denied;
  LocationFailure? failure;
  int permissionRequests = 0;
  int reads = 0;

  static const fix = LatLng(6.9, 79.8);

  @override
  Future<MapProviderStatus> availability() async => mapStatus;

  @override
  Future<DevicePermissionStatus> check(DevicePermission permission) async {
    expect(permission, DevicePermission.location);
    return this.permission;
  }

  @override
  Future<DevicePermissionStatus> request(DevicePermission permission) async {
    expect(permission, DevicePermission.location);
    permissionRequests++;
    return requestResult;
  }

  @override
  Future<LocationSample> read() async {
    reads++;
    if (failure case final reason?) throw LocationReadException(reason);
    return LocationSample(
      latitude: fix.latitude,
      longitude: fix.longitude,
      accuracyMeters: 5,
      capturedAt: DateTime.utc(2026),
    );
  }
}

class _PickerMap extends MethodChannelGoogleMapsFlutter {
  static const native = MethodChannel('test/traveller_picker_map');
  bool createsView = true;
  final _created = <int>{};
  final cameraUpdates = <CameraUpdate>[];

  @override
  Widget buildViewWithConfiguration(
    int creationId,
    PlatformViewCreatedCallback onPlatformViewCreated, {
    required MapWidgetConfiguration widgetConfiguration,
    MapConfiguration mapConfiguration = const MapConfiguration(),
    MapObjects mapObjects = const MapObjects(),
  }) {
    if (createsView && _created.add(creationId)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        onPlatformViewCreated(creationId);
      });
    }
    return const SizedBox.expand();
  }

  @override
  Future<void> init(int mapId) async {}

  @override
  MethodChannel channel(int mapId) => native;

  @override
  Future<void> updateGroundOverlays(
    GroundOverlayUpdates updates, {
    required int mapId,
  }) async {}

  @override
  Future<void> animateCamera(CameraUpdate update, {required int mapId}) async {
    cameraUpdates.add(update);
  }

  @override
  Future<void> moveCamera(CameraUpdate update, {required int mapId}) async {
    cameraUpdates.add(update);
  }
}

_PickerMap _mockPickerMap(WidgetTester tester) {
  final original = GoogleMapsFlutterPlatform.instance;
  final map = _PickerMap();
  GoogleMapsFlutterPlatform.instance = map;
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    _PickerMap.native,
    (_) async => null,
  );
  addTearDown(() => GoogleMapsFlutterPlatform.instance = original);
  return map;
}

Future<void> _openNewTripStops(
  WidgetTester tester,
  _Harness harness, [
  _PickerServices? picker,
]) async {
  await harness.open(tester, picker: picker);
  await tap(tester, find.text('Create New Trip'));
  await _setTripDates(tester);
  await enter(tester, 0, 'Synthetic trip');
  await enter(tester, 3, '8500.50');
  await enter(tester, 4, '3');
  await tap(tester, find.text('Next \u00B7 Build Route'));
}

Future<void> _setTripDates(
  WidgetTester tester, {
  bool useInitialDateRange = false,
}) async {
  final startDateField = find.byType(TextFormField, skipOffstage: false).at(1);
  final formScroll = find.descendant(
    of: find
        .ancestor(of: startDateField, matching: find.byType(ListView))
        .first,
    matching: find.byWidgetPredicate(
      (widget) =>
          widget is Scrollable && widget.axisDirection == AxisDirection.down,
    ),
  );
  await tester.scrollUntilVisible(startDateField, 120, scrollable: formScroll);
  await tester.tap(startDateField);
  await tester.pumpAndSettle();
  final picker = find.byType(DateRangePickerDialog);
  if (useInitialDateRange) {
    await tap(
      tester,
      find.descendant(of: picker, matching: find.text('Apply dates')),
    );
    return;
  }
  final dialog = tester.element(picker);
  final localizations = MaterialLocalizations.of(dialog);
  await tap(
    tester,
    find.descendant(
      of: picker,
      matching: find.byTooltip(localizations.inputDateModeButtonLabel),
    ),
  );
  final fields = find.descendant(of: picker, matching: find.byType(TextField));
  await tester.enterText(
    fields.at(0),
    localizations.formatCompactDate(DateTime(2026, 11, 27)),
  );
  await tester.enterText(
    fields.at(1),
    localizations.formatCompactDate(DateTime(2026, 11, 28)),
  );
  await tap(tester, find.text('Apply dates'));
}

Future<void> _enterPlaceQuery(WidgetTester tester, String query) async {
  await tester.enterText(find.widgetWithText(TextField, 'Place name'), query);
  await tester.pump();
}

Future<void> _searchForPlace(WidgetTester tester, String query) async {
  await _enterPlaceQuery(tester, query);
  await tap(tester, find.text('Search'));
}

void main() {
  testWidgets('Compact Trip Editor keeps Next and Back usable', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final h = _Harness()
      ..mock((request) {
        expect(request.method, ApiMethod.get);
        if (request.uri.path == _base ||
            request.uri.path == '$_base/suggested') {
          return _json(200, []);
        }
        fail('Unexpected trip API request: ${request.uri.path}');
      });
    await h.open(tester);
    expect(tester.takeException(), isNull);
    await tap(tester, find.text('Create New Trip'));
    expect(tester.takeException(), isNull);
    await _setTripDates(tester, useInitialDateRange: true);
    await enter(tester, 0, 'Compact trip');
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await tester.pumpAndSettle();
    for (final (index, value) in [(3, '8500'), (4, '3')]) {
      await enter(tester, index, value);
    }
    expect(tester.testTextInput.isVisible, isTrue);
    final next = find.text('Next \u00B7 Build Route');
    tester.testTextInput.hide();
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    await tester.ensureVisible(next);
    expect(next.hitTestable(), findsOneWidget);
    await tap(tester, next);
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(find.text('Build Your Route'), findsOneWidget);
    expect(
      h.transport.requests.where((request) => request.method != ApiMethod.get),
      isEmpty,
    );

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Compact trip'));
    expect(find.text('Compact trip').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  final mapFinder = find.byType(GoogleMap);
  final openPicker = find.text('Pick on map');
  final confirm = find.widgetWithText(FilledButton, 'Confirm location');
  final useGps = find.text('Use current location');

  testWidgets('Place search validates input and submits a trimmed query', (
    tester,
  ) async {
    final h = _Harness();
    h.mock((request) {
      expect(request.method, ApiMethod.get);
      expect(request.uri.path, _placeSearchPath);
      expect(request.uri.queryParameters, {'query': 'Jaffna & coast'});
      expect(request.body, isNull);
      return _json(200, []);
    });
    await _openNewTripStops(tester, h);
    await tap(tester, find.text('Search a place'));
    await tap(tester, find.text('Search'));
    expect(
      find.text('Enter a search term up to 200 characters.'),
      findsOneWidget,
    );
    await _enterPlaceQuery(tester, 'a' * 201);
    await tap(tester, find.text('Search'));
    expect(
      h.transport.requests.where((r) => r.uri.path == _placeSearchPath),
      isEmpty,
    );

    await _enterPlaceQuery(tester, '  Jaffna & coast  ');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.text('No places found'), findsOneWidget);
    expect(
      h.transport.requests.where((r) => r.uri.path == _placeSearchPath),
      hasLength(1),
    );
  });

  testWidgets('Place details selection returns to the editor without saving', (
    tester,
  ) async {
    final h = _Harness();
    final pending = Completer<TransportResponse>();
    final details = {..._place, 'name': 'Fort entrance', 'longitude': 180};
    h.mock((request) {
      if (request.method == ApiMethod.get) {
        if (request.uri.path == _placeSearchPath) return _json(200, [_place]);
        if (request.uri.path == _placeDetailsPath) {
          expect(request.uri.hasQuery, isFalse);
          expect(request.body, isNull);
          return pending.future;
        }
        expect(request.uri.path, '$_base/$_id');
        return _json(200, _plan());
      }
      expect(request.method, ApiMethod.post);
      expect(request.uri.path, _base);
      expect(body(request)['initialStops'], [
        {
          'name': 'Fort entrance',
          'placeId': _placeId,
          'latitude': 9.661,
          'longitude': 180,
        },
      ]);
      return _json(201, _plan());
    });

    await _openNewTripStops(tester, h);
    await tap(tester, find.text('Search a place'));
    await _searchForPlace(tester, 'Fort');
    expect(find.text('GooglePlaces'), findsOneWidget);
    await tester.tap(find.text('Jaffna Fort'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.bySemanticsLabel('Loading place details'), findsOneWidget);
    expect(find.text('Use this place'), findsNothing);
    pending.complete(_json(200, details));
    await tester.pumpAndSettle();
    expect(find.text('Fort entrance'), findsOneWidget);
    expect(find.text('9.661, 180'), findsOneWidget);
    expect(find.text('Unverified place'), findsOneWidget);
    await tap(tester, find.text('Use this place'));
    expect(find.text('Build Your Route'), findsOneWidget);
    expect(find.text('Fort entrance'), findsOneWidget);
    expect(find.text('Pick on map'), findsOneWidget);
    await tap(tester, find.text('Add stop'));
    await tap(tester, find.text('Review trip'));
    expect(find.text('1. Fort entrance'), findsOneWidget);
    expect(
      h.transport.requests.every((request) => request.method == ApiMethod.get),
      isTrue,
    );
    await tap(tester, find.text('Save trip'));
    expect(
      h.transport.requests.where((r) => r.method == ApiMethod.post),
      hasLength(1),
    );
  });

  testWidgets(
    'Saved trip selection fills the existing stop form without a write',
    (tester) async {
      final h = _Harness();
      h.mock((request) {
        expect(request.method, ApiMethod.get);
        return switch (request.uri.path) {
          _base => _json(200, [_plan()]),
          _placeSearchPath => _json(200, [_place]),
          _placeDetailsPath => _json(200, _place),
          _ => _json(200, _plan()),
        };
      });
      await h.open(tester);
      await tap(tester, find.text('My Plans'));
      await tap(tester, find.text('Synthetic trip'));
      await tester.scrollUntilVisible(
        find.text('Search places'),
        150,
        scrollable: find.byWidgetPredicate(
          (widget) =>
              widget is Scrollable &&
              widget.axisDirection == AxisDirection.down,
        ),
      );
      await tap(tester, find.text('Search a place'));
      await _searchForPlace(tester, 'Fort');
      await tap(tester, find.text('Jaffna Fort'));
      await tap(tester, find.text('Use this place'));
      expect(find.text('Jaffna Fort'), findsOneWidget);
      expect(find.text('Pick location on map'), findsOneWidget);
      expect(
        h.transport.requests.every(
          (request) => request.method == ApiMethod.get,
        ),
        isTrue,
      );
    },
  );

  testWidgets(
    'Place search retries network errors and preserves manual entry',
    (tester) async {
      final h = _Harness();
      var searches = 0;
      h.mock((request) {
        expect(request.method, ApiMethod.get);
        expect(request.uri.path, _placeSearchPath);
        expect(request.uri.queryParameters, {'query': 'Fort'});
        if (++searches == 1) throw const TransportFailure();
        return _json(503, {'code': 'PLACES_PROVIDER_UNAVAILABLE'});
      });
      await _openNewTripStops(tester, h);
      await enter(tester, 0, 'Manual destination');
      await tap(tester, find.text('Search a place'));
      await _searchForPlace(tester, 'Fort');
      expect(find.text('Check your connection and try again.'), findsOneWidget);
      await tap(tester, find.text('Retry'));
      expect(find.text('Place provider unavailable'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Manual destination'), findsOneWidget);
      await tap(tester, find.text('Add stop'));
      await tap(tester, find.text('Review trip'));
      expect(find.text('1. Manual destination'), findsOneWidget);
      expect(searches, 2);
    },
  );

  testWidgets('Place search reports an expired session on 401', (tester) async {
    final h = _Harness();
    h.mock((request) {
      expect(request.method, ApiMethod.get);
      expect(request.uri.path, _placeSearchPath);
      return const TransportResponse(401, []);
    });
    await _openNewTripStops(tester, h);
    await tap(tester, find.text('Search a place'));
    await _searchForPlace(tester, 'Fort');
    expect(find.text('Session expired'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
    expect(find.text('Search'), findsNothing);
  });

  testWidgets('A Place Details 401 returns to the sign-in gate', (
    tester,
  ) async {
    final h = _Harness(handleUnauthorized: true);
    h.mock((request) {
      expect(request.method, ApiMethod.get);
      return request.uri.path == _placeSearchPath
          ? _json(200, [_place])
          : const TransportResponse(401, []);
    });
    await _openNewTripStops(tester, h);
    await tap(tester, find.text('Search a place'));
    await _searchForPlace(tester, 'Fort');
    await tap(tester, find.text('Jaffna Fort'));
    expect(find.text('Your session ended. Sign in again.'), findsOneWidget);
    expect(h.session.state.status, SessionStatus.expired);
    expect(find.text('Use this place'), findsNothing);
  });

  testWidgets('A newer place query discards a stale search response', (
    tester,
  ) async {
    final h = _Harness();
    final pending = Completer<TransportResponse>();
    h.mock((request) {
      expect(request.method, ApiMethod.get);
      expect(request.uri.path, _placeSearchPath);
      return request.uri.queryParameters['query'] == 'Fort'
          ? pending.future
          : _json(200, []);
    });
    await _openNewTripStops(tester, h);
    await tap(tester, find.text('Search a place'));
    await _enterPlaceQuery(tester, 'Fort');
    await tester.tap(find.text('Search'));
    await tester.pump();
    expect(find.bySemanticsLabel('Searching places'), findsOneWidget);
    await _searchForPlace(tester, 'Coast');
    expect(find.text('No places found'), findsOneWidget);
    pending.complete(_json(200, [_place]));
    await tester.pumpAndSettle();
    expect(find.text('Jaffna Fort'), findsNothing);
  });

  testWidgets('Leaving Place Details discards its pending response', (
    tester,
  ) async {
    final h = _Harness();
    final pending = Completer<TransportResponse>();
    h.mock((request) {
      expect(request.method, ApiMethod.get);
      return request.uri.path == _placeSearchPath
          ? _json(200, [_place])
          : pending.future;
    });
    await _openNewTripStops(tester, h);
    await tap(tester, find.text('Search a place'));
    await _searchForPlace(tester, 'Fort');
    await tester.tap(find.text('Jaffna Fort'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    pending.complete(_json(200, {..._place, 'name': 'Stale details'}));
    await tester.pumpAndSettle();
    expect(find.text('Jaffna Fort'), findsOneWidget);
    expect(find.text('Stale details'), findsNothing);
    expect(find.text('Use this place'), findsNothing);
  });

  testWidgets('Account switching discards a pending place response', (
    tester,
  ) async {
    final h = _Harness();
    final pending = Completer<TransportResponse>();
    h.mock((request) {
      expect(request.method, ApiMethod.get);
      expect(request.uri.path, _placeSearchPath);
      return pending.future;
    });
    await _openNewTripStops(tester, h);
    await tap(tester, find.text('Search a place'));
    await _enterPlaceQuery(tester, 'Fort');
    await tester.tap(find.text('Search'));
    await tester.pump();
    await h.session.authenticate(
      const SessionCredential(
        user: UserRef('other-synthetic-user'),
        accessToken: 'other-synthetic-token',
      ),
    );
    pending.complete(_json(200, [_place]));
    await tester.pumpAndSettle();
    expect(find.byType(WayhunterAnimatedNavigationBar), findsNothing);
    expect(find.text('Search places'), findsNothing);
    expect(find.text('Jaffna Fort'), findsNothing);
    expect(
      h.transport.requests.where((r) => r.uri.path == _placeSearchPath),
      hasLength(1),
    );
  });

  testWidgets(
    'Route Review renders provider geometry and ordered saved stop markers',
    (tester) async {
      final map = _mockPickerMap(tester);
      final h = _Harness();
      h.mock((request) {
        if (request.uri.path == _base) return _json(200, [_plan()]);
        if (request.uri.path == '$_base/$_id') {
          return _json(200, _plan(stops: _pinnedStops()));
        }
        expect(request.uri.path, _previewPath);
        expect(request.method, ApiMethod.post);
        return _json(200, {
          ..._routePreview,
          'routeGeometry': [
            {'latitude': 7.51, 'longitude': 80.01},
            {'latitude': 7.7, 'longitude': 81.6},
            {'latitude': 8.01, 'longitude': 81.51},
          ],
        });
      });
      await h.open(tester, picker: _PickerServices());
      await tap(tester, find.text('My Plans'));
      await tap(tester, find.text('Synthetic trip'));
      await openRouteReview(tester);

      final routeMap = tester.widget<GoogleMap>(mapFinder);
      expect(routeMap.polylines.single.points, const [
        LatLng(7.51, 80.01),
        LatLng(7.7, 81.6),
        LatLng(8.01, 81.51),
      ]);
      expect(
        {
          for (final marker in routeMap.markers)
            marker.infoWindow.title: marker.position,
        },
        const {'1. Start': LatLng(7.5, 80), '2. End': LatLng(8, 81.5)},
      );
      expect(map.cameraUpdates.single.toJson(), [
        'newLatLngBounds',
        [
          [7.5, 80.0],
          [8.01, 81.6],
        ],
        32.0,
      ]);
      expect(find.textContaining('42.5 km'), findsOneWidget);
      expect(find.text('Google Routes'), findsOneWidget);
      expect(
        h.transport.requests
            .where((request) => request.method != ApiMethod.get)
            .map((request) => request.uri.path),
        [_previewPath],
      );
    },
  );

  testWidgets(
    'Route Review hides an already rendered route after account replacement',
    (tester) async {
      _mockPickerMap(tester);
      final h = _Harness();
      addTearDown(h.session.dispose);
      await h.session.authenticate(h.credential);
      h.mock((_) => _json(200, _routePreview));
      await tester.pumpWidget(
        FoundationServices(
          api: h.client,
          session: h.session,
          maps: _PickerServices(),
          child: MaterialApp(
            home: Scaffold(
              body: TripRouteReview(
                api: h.api,
                plan: TripPlan.fromJson(_plan(stops: _pinnedStops())),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(mapFinder, findsOneWidget);

      await h.session.authenticate(
        const SessionCredential(
          user: UserRef(_stopA),
          accessToken: 'synthetic-replacement',
        ),
      );
      await tester.pumpAndSettle();
      expect(mapFinder, findsNothing);
      expect(find.text('Synthetic trip'), findsNothing);
      expect(find.text('1. Start'), findsNothing);
      expect(find.textContaining('42.5 km'), findsNothing);
      expect(find.text('Your account cannot access route review.'), findsOne);
      expect(h.transport.requests, hasLength(1));
    },
  );

  testWidgets(
    'Route Review gates the isolated Mapbox demo on Android opt-in',
    (tester) async {
      const optedIn = bool.fromEnvironment(
        'WAYHUNTER_ENABLE_MAPBOX_ROUTE_PREVIEW',
      );
      final h = _Harness();
      addTearDown(h.session.dispose);
      await h.session.authenticate(h.credential);
      h.mock((_) => _json(200, _routePreview));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TripRouteReview(
              api: h.api,
              plan: TripPlan.fromJson(_plan(stops: _pinnedStops())),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final open = find.text('Open synthetic Mapbox preview');
      final expectDemo =
          optedIn && defaultTargetPlatform == TargetPlatform.android;
      expect(find.textContaining('42.5 km'), findsOneWidget);
      if (!expectDemo) {
        expect(open, findsNothing);
        return;
      }
      await tap(tester, open);
      expect(find.text('Mapbox synthetic route preview'), findsOneWidget);
      expect(
        find.textContaining('Mapbox configuration missing'),
        findsOneWidget,
      );
      expect(find.textContaining('42.5 km'), findsNothing);
      expect(find.text('1. Start'), findsNothing);
      expect(h.transport.requests, hasLength(1));

      await h.session.authenticate(
        const SessionCredential(
          user: UserRef(_stopA),
          accessToken: 'synthetic-replacement',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Route review access unavailable'), findsOneWidget);
      expect(find.text('Mapbox synthetic route preview'), findsNothing);
      expect(h.transport.requests, hasLength(1));
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

  testWidgets(
    'saved Route Review retries offline and provider errors without Maps',
    (tester) async {
      final h = _Harness();
      var previews = 0;
      h.mock((request) {
        if (request.uri.path == _base) return _json(200, [_plan()]);
        if (request.uri.path == '$_base/$_id') {
          return _json(200, _plan(stops: _pinnedStops()));
        }
        expect(request.method, ApiMethod.post);
        expect(request.uri.path, _previewPath);
        expect(body(request), {'orderedStops': _routePreview['routeGeometry']});
        return switch (++previews) {
          1 => throw const TransportFailure(),
          2 => const TransportResponse(503, []),
          _ => _json(200, _routePreview),
        };
      });
      await h.open(tester);
      await tap(tester, find.text('My Plans'));
      await tap(tester, find.text('Synthetic trip'));
      expect(previews, 0);
      await openRouteReview(tester);
      expect(find.text('Route estimate unavailable'), findsOneWidget);
      expect(find.text('Check your connection and try again.'), findsOneWidget);
      expect(find.textContaining('Distance'), findsNothing);
      expect(mapFinder, findsNothing);
      await tap(tester, find.text('Retry'));
      expect(find.text('Route estimate unavailable'), findsOneWidget);
      expect(mapFinder, findsNothing);
      await tap(tester, find.text('Retry'));
      expect(find.textContaining('42.5 km'), findsOneWidget);
      expect(find.textContaining('52.0 min'), findsOneWidget);
      expect(find.text('1. Start'), findsOneWidget);
      expect(find.text('2. End'), findsOneWidget);
      expect(find.text('Estimate excludes live traffic.'), findsOneWidget);
      expect(find.text('Route map unavailable.'), findsOneWidget);
      expect(mapFinder, findsNothing);
      expect(previews, 3);
    },
  );

  testWidgets(
    'Route Review skips unpinned plans and surfaces the provider quota',
    (tester) async {
      final h = _Harness();
      var pins = false;
      var previews = 0;
      h.mock((request) {
        if (request.uri.path == _base) return _json(200, [_plan()]);
        if (request.uri.path == '$_base/$_id') {
          return _json(
            200,
            _plan(
              stops: pins
                  ? _pinnedStops()
                  : [_stop(_stopA, 'Start', 0), _pinnedStops().first],
            ),
          );
        }
        expect(request.uri.path, _previewPath);
        previews++;
        return const TransportResponse(429, []);
      });
      await h.open(tester);
      await tap(tester, find.text('My Plans'));
      await tap(tester, find.text('Synthetic trip'));
      await openRouteReview(tester);
      expect(
        find.text('Route estimate needs saved map locations'),
        findsOneWidget,
      );
      expect(previews, 0);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      pins = true;
      await tap(tester, find.text('Synthetic trip'));
      await openRouteReview(tester);
      expect(find.text('Daily route preview limit reached'), findsOneWidget);
      expect(find.text('Retry'), findsNothing);
      expect(previews, 1);
    },
  );

  testWidgets(
    'Route Review keeps ordered stops and retry when geometry is incomplete',
    (tester) async {
      final h = _Harness();
      var previews = 0;
      h.mock((request) {
        if (request.uri.path == _base) return _json(200, [_plan()]);
        if (request.uri.path == '$_base/$_id') {
          return _json(200, _plan(stops: _pinnedStops()));
        }
        expect(request.uri.path, _previewPath);
        final result = Map<String, Object?>.of(_routePreview);
        if (++previews == 1) {
          result.remove('routeGeometry');
        } else {
          result['routeGeometry'] = [
            {'latitude': 7.5, 'longitude': 80},
            {'latitude': 91, 'longitude': 81},
          ];
        }
        return _json(200, result);
      });
      await h.open(tester, picker: _PickerServices());
      await tap(tester, find.text('My Plans'));
      await tap(tester, find.text('Synthetic trip'));
      await openRouteReview(tester);
      for (var attempt = 1; attempt <= 2; attempt++) {
        expect(
          find.text('The route service returned an invalid estimate.'),
          findsOneWidget,
        );
        expect(find.text('1. Start'), findsOneWidget);
        expect(find.text('2. End'), findsOneWidget);
        expect(mapFinder, findsNothing);
        if (attempt == 1) await tap(tester, find.text('Retry'));
      }
      expect(previews, 2);
    },
  );

  test('Route geometry preserves point order and is immutable', () {
    final preview = TripRoutePreview.fromJson(_routePreview);
    expect(preview.geometry, [
      (latitude: 7.5, longitude: 80.0),
      (latitude: 8.0, longitude: 81.5),
    ]);
    expect(() => preview.geometry.clear(), throwsUnsupportedError);
  });

  test(
    'Route preview rejects invalid request and malformed provider geometry',
    () async {
      final h = _Harness();
      addTearDown(h.session.dispose);
      await h.session.authenticate(h.credential);
      final api = h.api;
      final valid = TripPlan.fromJson(_plan(stops: _pinnedStops()));
      final tooMany = TripPlan(
        id: valid.id,
        information: valid.information,
        stops: List.filled(28, valid.stops.first),
        rowVersion: valid.rowVersion,
      );
      await expectLater(
        api.previewRoute(tooMany),
        throwsA(
          isA<ApiException>().having((e) => e.kind, 'kind', ApiError.rejected),
        ),
      );
      expect(h.transport.requests, isEmpty);
      for (final response in [
        _json(200, {
          ..._routePreview,
          'routeGeometry': [
            {'latitude': 7, 'longitude': 80},
            {'latitude': 92, 'longitude': 81},
          ],
        }),
        _json(200, {..._routePreview, 'estimatedDurationMinutes': -1}),
        _json(201, _routePreview),
      ]) {
        h.mock((_) => response);
        await expectLater(
          api.previewRoute(valid),
          throwsA(
            isA<ApiException>().having(
              (e) => e.kind,
              'kind',
              ApiError.invalidResponse,
            ),
          ),
        );
      }
    },
  );

  test(
    'Route preview cannot return a delayed response into a replacement session',
    () async {
      final h = _Harness();
      addTearDown(h.session.dispose);
      await h.session.authenticate(h.credential);
      final pending = Completer<TransportResponse>();
      h.mock((_) => pending.future);
      final plan = TripPlan.fromJson(_plan(stops: _pinnedStops()));
      final result = expectLater(
        h.api.previewRoute(plan),
        throwsA(
          isA<ApiException>().having(
            (e) => e.kind,
            'kind',
            ApiError.unauthorized,
          ),
        ),
      );
      await h.session.authenticate(h.credential);
      pending.complete(_json(200, _routePreview));
      await result;
      expect(h.transport.requests, hasLength(1));
    },
  );

  testWidgets(
    'confirmed pin survives draft navigation and reopens from the server',
    (tester) async {
      _mockPickerMap(tester);
      final h = _Harness();
      h.mock((request) {
        if (request.method == ApiMethod.post) {
          expect(body(request)['initialStops'], [
            {'name': 'Map stop', 'latitude': 8.0, 'longitude': 81.0},
            {'name': 'Manual stop'},
          ]);
          expect(body(request)['tripName'], 'Synthetic trip');
        }
        return _json(
          request.method == ApiMethod.post ? 201 : 200,
          _plan(
            stops: [
              {..._stop(_stopB, 'Manual stop', 1)},
              {..._stop(_stopA, 'Map stop', 0), 'latitude': 8, 'longitude': 81},
            ],
          ),
        );
      });
      final picker = _PickerServices();
      await _openNewTripStops(tester, h, picker);
      await enter(tester, 0, 'Manual stop');
      await tap(tester, find.text('Add stop'));
      await enter(tester, 0, 'Map stop');
      await tap(tester, openPicker);
      expect(find.text('Pick a stop location'), findsOneWidget);
      expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
      for (final point in [const LatLng(7, 80), const LatLng(8, 81)]) {
        tester.widget<GoogleMap>(mapFinder).onTap!(point);
        await tester.pumpAndSettle();
        expect(
          tester.widget<GoogleMap>(mapFinder).markers.single.position,
          point,
        );
      }
      expect(find.text('Selected location 8.00000, 81.00000'), findsOneWidget);
      await tap(tester, confirm);
      expect(find.text('Map stop'), findsOneWidget);
      expect(find.text('Draft pin 8.00000, 81.00000'), findsOneWidget);
      expect(picker.permissionRequests, 0);

      await tap(tester, find.text('Add stop'));
      await tap(tester, find.byTooltip('Move Map stop up'));
      await tap(tester, find.text('Back to trip information'));
      expect(find.text('Synthetic trip'), findsOneWidget);
      await tap(tester, find.text('Next \u00B7 Build Route'));
      await tap(tester, find.widgetWithText(FilledButton, 'Review trip'));
      expect(find.text('1. Map stop'), findsOneWidget);
      expect(find.text('2. Manual stop'), findsOneWidget);
      expect(find.text('Draft pin 8.00000, 81.00000'), findsOneWidget);
      expect(h.transport.requests.where((r) => r.uri.path == _base), isEmpty);
      await tap(tester, find.text('Save trip'));
      expect(find.text('Saved trip'), findsOneWidget);
      expect(find.text('Saved pin 8.00000, 81.00000'), findsOneWidget);
    },
  );

  test(
    'stop DTOs round-trip place IDs and coordinate bounds with RowVersion',
    () async {
      final h = _Harness();
      addTearDown(h.session.dispose);
      await h.session.authenticate(h.credential);
      final api = h.api;
      final initial = TripPlan.fromJson(_plan());
      const stop = TripStopDraft(
        'Provider stop',
        placeId: 'fixture-place-id',
        latitude: 90,
        longitude: 180,
      );
      h.mock((request) {
        expect(request.uri.path, '$_base/$_id/stops');
        expect(request.method, ApiMethod.post);
        expect(body(request), {
          ...stop.toJson(),
          'expectedRowVersion': _version,
        });
        return _json(
          200,
          _plan(
            version: _nextVersion,
            stops: [
              {..._stop(_stopA, stop.name, 0), ...stop.toJson()},
            ],
          ),
        );
      });
      final saved = await api.addStop(initial, stop);
      expect(saved.rowVersion, _nextVersion);
      expect(saved.stops.single.placeId, stop.placeId);
      expect(saved.stops.single.latitude, stop.latitude);
      expect(saved.stops.single.longitude, stop.longitude);

      for (final (latitude, longitude) in <(num?, num?)>[
        (null, 80),
        (7, null),
        (91, 80),
        (7, -181),
        (double.nan, 80),
        (7, double.infinity),
      ]) {
        final invalidStop = TripStopDraft(
          'Invalid',
          latitude: latitude,
          longitude: longitude,
        );
        final rejected = isA<ApiException>().having(
          (e) => e.kind,
          'kind',
          ApiError.rejected,
        );
        await expectLater(
          api.create(initial.information, [invalidStop]),
          throwsA(rejected),
        );
        await expectLater(api.addStop(initial, invalidStop), throwsA(rejected));
        expect(
          () => TripStop.fromJson({
            ..._stop(_stopB, 'Invalid', 1),
            'latitude': latitude,
            'longitude': longitude,
          }),
          throwsA(
            isA<ApiException>().having(
              (e) => e.kind,
              'kind',
              ApiError.invalidResponse,
            ),
          ),
        );
      }
      expect(h.transport.requests, hasLength(1));
    },
  );

  testWidgets(
    'Cancel and system Back discard picker changes and preserve the draft',
    (tester) async {
      _mockPickerMap(tester);
      final h = _Harness()
        ..mock(
          (request) => fail('Unexpected trip request: ${request.uri.path}'),
        );
      await _openNewTripStops(tester, h, _PickerServices());
      await enter(tester, 0, 'Manual stop');
      await tap(tester, find.text('Add stop'));
      await enter(tester, 0, 'Unadded stop');
      await tap(tester, openPicker);
      tester.widget<GoogleMap>(mapFinder).onTap!(const LatLng(7, 80));
      await tester.pumpAndSettle();
      await tap(tester, confirm);

      for (final systemBack in [false, true]) {
        await tap(tester, openPicker);
        expect(
          tester.widget<GoogleMap>(mapFinder).markers.single.position,
          const LatLng(7, 80),
        );
        tester.widget<GoogleMap>(mapFinder).onTap!(const LatLng(8, 81));
        await tester.pumpAndSettle();
        if (systemBack) {
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
        } else {
          await tap(tester, find.text('Cancel'));
        }
        expect(find.text('Trip stops'), findsOneWidget);
        expect(find.text('Manual stop'), findsOneWidget);
        expect(find.text('Unadded stop'), findsOneWidget);
        expect(find.text('Draft pin 7.00000, 80.00000'), findsOneWidget);
        expect(find.textContaining('8.00000, 81.00000'), findsNothing);
      }
    },
  );

  testWidgets('GPS failures preserve a map pin and a granted fix replaces it', (
    tester,
  ) async {
    final map = _mockPickerMap(tester);
    final picker = _PickerServices();
    final h = _Harness()
      ..mock((request) => fail('Unexpected trip request: ${request.uri.path}'));
    await _openNewTripStops(tester, h, picker);
    await tap(tester, openPicker);
    const mapPin = LatLng(8, 81);
    tester.widget<GoogleMap>(mapFinder).onTap!(mapPin);
    await tester.pumpAndSettle();
    await tap(tester, useGps);
    expect(find.textContaining('Location permission denied'), findsOneWidget);
    expect(picker.permissionRequests, 1);
    expect(picker.reads, 0);
    picker.permission = DevicePermissionStatus.permanentlyDenied;
    await tap(tester, useGps);
    expect(find.textContaining('Allow Location for Wayhunter'), findsOneWidget);
    expect(picker.permissionRequests, 1);
    expect(picker.reads, 0);

    picker.permission = DevicePermissionStatus.denied;
    picker.requestResult = DevicePermissionStatus.granted;
    for (final (failure, message) in [
      (LocationFailure.serviceDisabled, 'Turn on Location'),
      (LocationFailure.timedOut, 'Location timed out'),
      (LocationFailure.unavailable, 'Could not get your location'),
    ]) {
      picker.failure = failure;
      await tap(tester, useGps);
      expect(find.textContaining(message), findsOneWidget);
      expect(
        tester.widget<GoogleMap>(mapFinder).markers.single.position,
        mapPin,
      );
    }
    picker.failure = null;
    await tap(tester, useGps);
    expect(map.cameraUpdates, hasLength(1));
    expect(
      tester.widget<GoogleMap>(mapFinder).markers.single.position,
      _PickerServices.fix,
    );
    await tap(tester, confirm);
    expect(find.text('Draft pin 6.90000, 79.80000'), findsOneWidget);
  });

  testWidgets('unconfigured or stalled Maps leaves manual stops usable', (
    tester,
  ) async {
    final map = _mockPickerMap(tester)..createsView = false;
    final picker = _PickerServices()..mapStatus = MapProviderStatus.unavailable;
    final h = _Harness()
      ..mock((request) => fail('Unexpected trip request: ${request.uri.path}'));
    await _openNewTripStops(tester, h, picker);
    await enter(tester, 0, 'Manual fallback');
    await tap(tester, openPicker);
    expect(find.textContaining('Google Maps is unavailable'), findsOneWidget);
    expect(mapFinder, findsNothing);
    await tap(tester, find.text('Cancel'));

    picker.mapStatus = MapProviderStatus.available;
    await tester.ensureVisible(openPicker);
    await tester.tap(openPicker);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(mapFinder, findsOneWidget);
    await tester.pump(const Duration(seconds: 15));
    await tester.pumpAndSettle();
    expect(find.textContaining('Google Maps is unavailable'), findsOneWidget);
    expect(mapFinder, findsNothing);
    expect(map.cameraUpdates, isEmpty);
    await tap(tester, find.text('Cancel'));
    await tap(tester, find.text('Add stop'));
    expect(find.text('Manual fallback'), findsOneWidget);
  });

  testWidgets('Traveller creates, reviews, saves and reopens an ordered plan', (
    tester,
  ) async {
    final h = _Harness();
    Map<String, Object?>? saved;
    h.mock((request) {
      if (request.method == ApiMethod.post) {
        expect(request.uri.path, _base);
        expect(body(request), {
          'tripName': 'Synthetic trip',
          'startDate': '2026-11-27',
          'endDate': '2026-11-28',
          'budgetLkr': 8500.50,
          'vehicleType': 'Not specified',
          'headcount': 3,
          'initialStops': [
            {'name': 'Second'},
            {'name': 'First'},
          ],
        });
        saved = _plan(
          stops: [_stop(_stopA, 'Second', 0), _stop(_stopB, 'First', 1)],
        );
        return _json(201, saved!);
      }
      if (request.uri.path == _base) return _json(200, [saved!]);
      expect(request.uri.path, '$_base/$_id');
      return _json(200, saved!);
    });
    await h.open(tester);
    await tap(tester, find.text('Create New Trip'));
    await tap(tester, find.text('Next \u00B7 Build Route'));
    expect(find.text('Choose a start date.'), findsOneWidget);
    expect(h.transport.requests.where((r) => r.uri.path == _base), isEmpty);
    await _setTripDates(tester);
    await enter(tester, 0, 'Synthetic trip');
    await enter(tester, 3, '8500.50');
    await enter(tester, 4, '3');
    await tap(tester, find.text('Next \u00B7 Build Route'));
    for (final name in ['First', 'Discard', 'Second']) {
      await enter(tester, 0, name);
      await tap(tester, find.text('Add stop'));
    }
    await tap(tester, find.byTooltip('Remove Discard'));
    await tap(tester, find.byTooltip('Move Second up'));
    await tap(tester, find.text('Back to trip information'));
    expect(find.text('Synthetic trip'), findsOneWidget);
    await tap(tester, find.text('Next \u00B7 Build Route'));
    expect(find.text('Second'), findsOneWidget);
    await tap(tester, find.widgetWithText(FilledButton, 'Review trip'));
    await tap(tester, find.text('Save trip'));
    expect(find.text('Saved trip'), findsOneWidget);
    expect(find.text('Synthetic trip'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(tester, find.text('My Plans'));
    await tap(tester, find.text('Synthetic trip'));
    expect(find.text('Saved trip'), findsOneWidget);
    expect(find.text('Second'), findsOneWidget);
  });

  testWidgets('My Plans shows loading, error, retry and empty state', (
    tester,
  ) async {
    final h = _Harness();
    final pending = Completer<TransportResponse>();
    h.mock((_) => pending.future);
    await h.open(tester);
    await tester.tap(find.text('My Plans'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(WayhunterLoadingView), findsOneWidget);
    pending.complete(const TransportResponse(503, []));
    await tester.pumpAndSettle();
    expect(find.text('Could not load trip plans'), findsOneWidget);
    h.mock((_) => const TransportResponse(503, []));
    await tap(tester, find.text('Retry'));
    expect(find.text('Could not load trip plans'), findsOneWidget);
    h.mock((_) => _json(200, []));
    await tap(tester, find.text('Retry'));
    expect(find.text('No saved trips'), findsOneWidget);
  });

  testWidgets(
    'pending create accepts one tap and unexpected 2xx needs review',
    (tester) async {
      final h = _Harness();
      final pending = Completer<TransportResponse>();
      var writes = 0;
      h.mock((request) {
        expect(request.method, ApiMethod.post);
        expect(request.uri.path, _base);
        writes++;
        return pending.future;
      });
      await _openNewTripStops(tester, h);
      await tap(tester, find.widgetWithText(FilledButton, 'Review trip'));
      final save = find.text('Save trip');
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.tap(save);
      await tester.pump();
      expect(writes, 1);

      pending.complete(_json(202, _plan()));
      await tester.pumpAndSettle();
      expect(find.text('Saved trip'), findsNothing);
      expect(find.text('Review retry'), findsOneWidget);
      expect(find.text('Save trip'), findsNothing);
      expect(writes, 1);
    },
  );

  for (final status in [202, 204, 409]) {
    testWidgets('cancel handles HTTP $status and submits one request', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(800, 1200);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final h = _Harness();
      final pending = Completer<TransportResponse>();
      var cancellations = 0;
      h.mock((request) {
        if (request.method == ApiMethod.get) {
          return _json(200, request.uri.path == _base ? [_plan()] : _plan());
        }
        expect(request.method, ApiMethod.delete);
        expect(request.uri.path, '$_base/$_id');
        cancellations++;
        return pending.future;
      });
      await h.open(tester);
      await tap(tester, find.text('My Plans'));
      await tap(tester, find.text('Synthetic trip'));
      await tap(tester, find.text('Cancel trip plan'));
      final confirm = find.widgetWithText(FilledButton, 'Cancel trip');
      await tester.tap(confirm);
      await tester.pump(const Duration(milliseconds: 400));
      expect(cancellations, 1);
      expect(find.text('Saved trip'), findsOneWidget);
      final cancel = find.widgetWithText(OutlinedButton, 'Cancel trip plan');
      expect(tester.widget<OutlinedButton>(cancel).onPressed, isNull);

      pending.complete(TransportResponse(status, const []));
      await tester.pumpAndSettle();
      if (status == 204) {
        expect(find.text('My Plans'), findsOneWidget);
        expect(find.text('Saved trip'), findsNothing);
      } else {
        expect(find.text('Saved trip'), findsOneWidget);
        expect(
          find.textContaining(
            status == 409
                ? 'already cancelled'
                : 'Cancellation could not be confirmed',
          ),
          findsOneWidget,
        );
        expect(find.text('Reload saved plan'), findsNothing);
        expect(tester.widget<OutlinedButton>(cancel).onPressed, isNull);
      }
      expect(cancellations, 1);
    });
  }

  for (final view in ['list', 'details', 'editor']) {
    testWidgets('mounted $view hides private data after account replacement', (
      tester,
    ) async {
      final h = _Harness();
      addTearDown(h.session.dispose);
      await h.session.authenticate(h.credential);
      final plan = _plan(stops: [_stop(_stopA, 'Private stop', 0)]);
      h.mock(
        (request) => _json(200, request.uri.path == _base ? [plan] : plan),
      );
      final api = h.api;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: switch (view) {
              'list' => MyTripPlans(api: api),
              'details' => SavedTripDetails(
                api: api,
                reference: const TripPlanRef(_id),
                sessions: TripSessionsApi(h.client, h.session),
              ),
              _ => TripEditor(api: api, plan: TripPlan.fromJson(plan)),
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Synthetic trip'), findsOneWidget);

      await h.session.authenticate(
        const SessionCredential(
          user: UserRef(_stopB),
          accessToken: 'synthetic-replacement',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Trip access unavailable'), findsOneWidget);
      expect(find.text('Synthetic trip'), findsNothing);
      expect(find.text('Private stop'), findsNothing);
    });
  }

  testWidgets(
    'saved metadata edit and stop mutations carry latest server version',
    (tester) async {
      final h = _Harness();
      var saved = _plan(stops: [_stop(_stopA, 'First', 0)]);
      h.mock((request) {
        switch (request.method) {
          case ApiMethod.get:
            return _json(200, request.uri.path == _base ? [saved] : saved);
          case ApiMethod.post:
            expect(body(request), {
              'name': 'Second',
              'expectedRowVersion': _version,
            });
            saved = _plan(
              name: 'Edited trip',
              version: _nextVersion,
              stops: [_stop(_stopA, 'First', 0), _stop(_stopB, 'Second', 1)],
            );
          case ApiMethod.put:
            if (request.uri.path.endsWith('/order')) {
              expect(body(request), {
                'stopIds': [_stopB, _stopA],
                'expectedRowVersion': _nextVersion,
              });
              saved = _plan(
                name: 'Edited trip',
                version: _nextVersion,
                stops: [_stop(_stopA, 'First', 1), _stop(_stopB, 'Second', 0)],
              );
            } else {
              expect(body(request)['tripName'], 'Edited trip');
              expect(body(request)['expectedRowVersion'], _version);
              saved = _plan(
                name: 'Edited trip',
                stops: [_stop(_stopA, 'First', 0)],
              );
            }
          case ApiMethod.delete:
            expect(request.uri.path, '$_base/$_id/stops/$_stopB');
            expect(request.headers['If-Match'], '"$_nextVersion"');
            expect(request.body, isNull);
            saved = _plan(
              name: 'Edited trip',
              version: _nextVersion,
              stops: [_stop(_stopA, 'First', 0)],
            );
        }
        return _json(200, saved);
      });
      await h.open(tester);
      await tap(tester, find.text('My Plans'));
      await tap(tester, find.text('Synthetic trip'));
      await tap(tester, find.text('Edit trip information'));
      await enter(tester, 0, 'Edited trip');
      await tap(tester, find.text('Save changes'));
      await tap(tester, find.text('Save trip'));
      expect(find.text('Edited trip'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Stop name'), 120);
      await enter(tester, 0, 'Second');
      await tap(tester, find.text('Add stop'));
      await tap(tester, find.byTooltip('Move Second up'));
      await tap(tester, find.byTooltip('Remove Second'));
      expect(find.text('Second'), findsNothing);
    },
  );

  testWidgets(
    'stop conflict preserves input and reloads without repeating mutation',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(800, 1000);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final h = _Harness();
      h.mock(
        (request) => switch (request.method) {
          ApiMethod.get => _json(
            200,
            request.uri.path == _base ? [_plan()] : _plan(),
          ),
          ApiMethod.post => _json(409, {
            'code': 'TRIP_PLAN_CONCURRENCY_CONFLICT',
          }),
          _ => fail('Unexpected request'),
        },
      );
      await h.open(tester);
      await tap(tester, find.text('My Plans'));
      await tap(tester, find.text('Synthetic trip'));
      await enter(tester, 0, 'Keep this stop');
      await tap(tester, find.text('Add stop'));
      expect(find.textContaining('Reload the plan'), findsOneWidget);
      await tap(tester, find.text('Reload saved plan'));
      expect(find.text('Keep this stop'), findsOneWidget);
      expect(
        h.transport.requests.where(
          (request) =>
              request.method == ApiMethod.get &&
              request.uri.path == '$_base/$_id',
        ),
        hasLength(2),
      );
      expect(
        h.transport.requests.where(
          (request) => request.method == ApiMethod.post,
        ),
        hasLength(1),
      );
    },
  );

  testWidgets('logout discards a pending private plan list', (tester) async {
    final h = _Harness();
    final pending = Completer<TransportResponse>();
    h.mock((_) => pending.future);
    await h.open(tester);
    await tester.tap(find.text('My Plans'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(tester, find.text('Profile'));
    await tap(tester, find.text('Sign out'));
    pending.complete(_json(200, [_plan()]));
    await tester.pumpAndSettle();
    expect(find.text('Synthetic trip'), findsNothing);
    expect(find.byType(WayhunterAnimatedNavigationBar), findsNothing);
  });

  test(
    'adapter rejects invalid ids, malformed data and unauthorized requests',
    () async {
      final h = _Harness();
      await h.session.authenticate(h.credential);
      final api = h.api;
      final expected = isA<ApiException>();
      await expectLater(
        api.get('../other-user'),
        throwsA(expected.having((e) => e.kind, 'kind', ApiError.notFound)),
      );
      expect(h.transport.requests, isEmpty);
      h.mock((_) => _json(200, {..._plan(), 'rowVersion': 'bad-version'}));
      await expectLater(
        api.get(_id),
        throwsA(
          expected.having((e) => e.kind, 'kind', ApiError.invalidResponse),
        ),
      );
      h.mock((_) => const TransportResponse(401, []));
      await expectLater(
        api.list(),
        throwsA(expected.having((e) => e.kind, 'kind', ApiError.unauthorized)),
      );
      await h.session.clear();
      await h.session.authenticate(
        const SessionCredential(
          user: UserRef('other-synthetic-user'),
          accessToken: 'other-synthetic-token',
        ),
      );
      await expectLater(
        api.list(),
        throwsA(expected.having((e) => e.kind, 'kind', ApiError.unauthorized)),
      );
      expect(h.transport.requests, hasLength(2));
      h.session.dispose();
    },
  );

  test(
    'unversioned remove and cancellation use the declared DELETE paths',
    () async {
      final h = _Harness();
      await h.session.authenticate(h.credential);
      h.mock((request) {
        expect(request.method, ApiMethod.delete);
        expect(request.body, isNull);
        expect(request.headers['If-Match'], isNull);
        return request.uri.path.endsWith('/$_stopA')
            ? _json(200, _plan(version: ''))
            : const TransportResponse(204, []);
      });
      final api = h.api;
      final plan = TripPlan.fromJson(
        _plan(version: '', stops: [_stop(_stopA, 'First', 0)]),
      );
      expect((await api.removeStop(plan, _stopA)).stops, isEmpty);
      await api.cancel(_id);
      expect(h.transport.requests.map((r) => r.uri.path), [
        '$_base/$_id/stops/$_stopA',
        '$_base/$_id',
      ]);
      h.session.dispose();
    },
  );
}
