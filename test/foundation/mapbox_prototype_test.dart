import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';
import 'package:wayhunter_mobile/core/services/device_interfaces.dart';
import 'package:wayhunter_mobile/dev/mapbox_prototype_main.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/mapbox_route_renderer.dart';

void main() {
  test(
    'pilot validates coordinates and keeps waypoint order without a route',
    () {
      const valid = PilotWaypoint(
        latitude: 6.9,
        longitude: 79.9,
        source: WaypointSource.manual,
      );
      const invalid = PilotWaypoint(
        latitude: 91,
        longitude: 79.9,
        source: WaypointSource.deviceGps,
      );
      expect(valid.isValid, isTrue);
      expect(invalid.isValid, isFalse);

      final one = pilotWaypointGeometry([valid]);
      expect(one.isValid, isTrue);
      expect(one.route, isEmpty);
      expect(one.stops, [(latitude: 6.9, longitude: 79.9)]);

      const second = PilotWaypoint(
        latitude: 7.1,
        longitude: 80.1,
        source: WaypointSource.deviceGps,
      );
      final two = pilotWaypointGeometry([valid, second]);
      expect(two.route, [
        (latitude: 6.9, longitude: 79.9),
        (latitude: 7.1, longitude: 80.1),
      ]);
      expect(two.numberedStops.map((stop) => stop.textField), ['1', '2']);
      expect(two.caption, contains('not a driving route'));
    },
  );

  test('synthetic canvas draws ordered stops and fits both line and stops', () {
    final geometry = MapboxRouteGeometry.synthetic(
      route: const [
        (latitude: 6.9, longitude: 79.9),
        (latitude: 7.1, longitude: 80.1),
      ],
      stops: const [
        (latitude: 6.9, longitude: 79.9),
        (latitude: 7.2, longitude: 80.2),
      ],
    );
    expect(geometry.isValid, isTrue);
    expect(geometry.line.coordinates.map((point) => (point.lng, point.lat)), [
      (79.9, 6.9),
      (80.1, 7.1),
    ]);
    expect(geometry.numberedStops.map((stop) => stop.textField), ['1', '2']);
    expect(
      geometry.cameraPoints.map(
        (point) => (point.coordinates.lng, point.coordinates.lat),
      ),
      [(79.9, 6.9), (80.1, 7.1), (79.9, 6.9), (80.2, 7.2)],
    );
  });

  Future<void> open(
    WidgetTester tester, {
    bool android = true,
    bool configured = true,
    _PilotDevice? device,
    required PrototypeMapBuilder builder,
  }) => tester.pumpWidget(
    MaterialApp(
      home: MapboxPrototypeScreen(
        android: android,
        configured: configured,
        permissions: device ?? const UnavailableDeviceServices(),
        location: device ?? const UnavailableDeviceServices(),
        mapBuilder: builder,
      ),
    ),
  );

  testWidgets('missing token skips map initialization', (tester) async {
    await open(
      tester,
      configured: false,
      builder: (_, _, _) => throw StateError('Map initialized without token'),
    );
    expect(find.textContaining('Mapbox configuration missing'), findsOneWidget);
    expect(
      find.textContaining('WAYHUNTER_MAPBOX_PUBLIC_TOKEN'),
      findsOneWidget,
    );
  });

  testWidgets('non-Android device skips map initialization', (tester) async {
    await open(
      tester,
      android: false,
      builder: (_, _, _) => throw StateError('Map initialized off Android'),
    );
    expect(find.text('Map available on Android debug only.'), findsOneWidget);
  });

  testWidgets('ready map can fit the route and report the tapped pin', (
    tester,
  ) async {
    late void Function(Future<void> Function()) ready;
    late ValueChanged<Point> select;
    var fitCalls = 0;
    await open(
      tester,
      builder: (onReady, _, onPinSelected) {
        ready = onReady;
        select = onPinSelected;
        return const SizedBox.expand();
      },
    );
    expect(find.text('Loading Mapbox map…'), findsOneWidget);
    final fit = find.widgetWithText(TextButton, 'Fit route');
    expect(tester.widget<TextButton>(fit).onPressed, isNull);

    ready(() async {
      fitCalls++;
    });
    await tester.pump();
    expect(find.text('Loading Mapbox map…'), findsNothing);
    await tester.tap(fit);
    expect(fitCalls, 1);
    select(Point(coordinates: Position(79.91, 6.95)));
    await tester.pump();
    expect(find.text('Selected pin: 6.95000, 79.91000'), findsOneWidget);
    expect(
      find.textContaining('1 Colombo → 2 Kelaniya → 3 Biyagama'),
      findsOne,
    );
  });

  testWidgets('map error offers retry and ignores a late old load', (
    tester,
  ) async {
    late void Function(Future<void> Function()) ready;
    late VoidCallback fail;
    await open(
      tester,
      builder: (onReady, onUnavailable, _) {
        ready = onReady;
        fail = onUnavailable;
        return const SizedBox.expand();
      },
    );
    final oldReady = ready;
    fail();
    await tester.pump();
    expect(find.text('Mapbox map unavailable.'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pump();

    oldReady(() async {});
    await tester.pump();
    expect(find.text('Loading Mapbox map…'), findsOneWidget);
    ready(() async {});
    await tester.pump();
    expect(find.text('Loading Mapbox map…'), findsNothing);
  });

  testWidgets('map load timeout falls back to an unavailable state', (
    tester,
  ) async {
    await open(tester, builder: (_, _, _) => const SizedBox.expand());
    expect(find.text('Loading Mapbox map…'), findsOneWidget);
    await tester.pump(const Duration(seconds: 20));
    expect(find.text('Mapbox map unavailable.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('empty and invalid geometry never initialize the canvas', (
    tester,
  ) async {
    const stops = [
      (latitude: 6.9, longitude: 79.9),
      (latitude: 7.1, longitude: 80.1),
    ];
    for (final route in [
      const <({double latitude, double longitude})>[],
      [stops.first, (latitude: 91.0, longitude: 80.0)],
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          home: MapboxRouteRenderer(
            android: true,
            configured: true,
            geometry: MapboxRouteGeometry.synthetic(route: route, stops: stops),
            mapBuilder: (_, _, _) =>
                throw StateError('Invalid map initialized'),
          ),
        ),
      );
      expect(
        find.text('Synthetic route geometry unavailable.'),
        findsOneWidget,
      );
      expect(find.byType(MapWidget), findsNothing);
    }
  });

  testWidgets('late renderer callbacks are ignored after disposal', (
    tester,
  ) async {
    late void Function(Future<void> Function()) ready;
    late VoidCallback fail;
    late ValueChanged<Point> pin;
    await open(
      tester,
      builder: (onReady, onUnavailable, onPinSelected) {
        ready = onReady;
        fail = onUnavailable;
        pin = onPinSelected;
        return const SizedBox.expand();
      },
    );
    await tester.pumpWidget(const SizedBox.shrink());
    ready(() async {});
    fail();
    pin(Point(coordinates: Position(79.91, 6.95)));
    await tester.pump(const Duration(seconds: 20));
    expect(tester.takeException(), isNull);
  });

  testWidgets('manual waypoints reject invalid coordinates and keep order', (
    tester,
  ) async {
    await open(tester, builder: (_, _, _) => const SizedBox.expand());
    await tester.tap(find.text('GPS / manual pilot'));
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextField, 'Latitude'), '91');
    await tester.enterText(find.widgetWithText(TextField, 'Longitude'), '79.9');
    await tester.tap(find.text('Add manual waypoint'));
    await tester.pump();
    expect(
      find.text('Enter valid latitude and longitude values.'),
      findsOneWidget,
    );
    expect(find.textContaining('Stop 1'), findsNothing);

    await tester.enterText(find.widgetWithText(TextField, 'Latitude'), '6.9');
    await tester.tap(find.text('Add manual waypoint'));
    await tester.pump();
    expect(find.textContaining('Stop 1 · Manual'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Latitude'), '7.1');
    await tester.enterText(find.widgetWithText(TextField, 'Longitude'), '80.1');
    await tester.tap(find.text('Add manual waypoint'));
    await tester.pump();
    expect(find.textContaining('Stop 1 · Manual'), findsOneWidget);
    expect(find.textContaining('Stop 2 · Manual'), findsOneWidget);
    expect(find.textContaining('not a driving route'), findsWidgets);
  });

  testWidgets('GPS is opt-in and denied permission has an honest fallback', (
    tester,
  ) async {
    final device = _PilotDevice()..permission = DevicePermissionStatus.denied;
    await open(
      tester,
      device: device,
      builder: (_, _, _) => const SizedBox.expand(),
    );
    expect(device.permissionChecks, 0);
    expect(device.locationReads, 0);
    await tester.tap(find.text('GPS / manual pilot'));
    await tester.pumpAndSettle();
    expect(device.permissionChecks, 0);
    await tester.tap(find.text('Use device GPS'));
    await tester.pumpAndSettle();
    expect(device.permissionChecks, 1);
    expect(device.permissionRequests, 1);
    expect(device.locationReads, 0);
    expect(find.textContaining('Location permission denied.'), findsOneWidget);
  });

  testWidgets('disabled location services do not add a GPS waypoint', (
    tester,
  ) async {
    final device = _PilotDevice()
      ..readFailure = const LocationReadException(
        LocationFailure.serviceDisabled,
      );
    await open(
      tester,
      device: device,
      builder: (_, _, _) => const SizedBox.expand(),
    );
    await tester.tap(find.text('GPS / manual pilot'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use device GPS'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Location services are off.'), findsOneWidget);
    expect(find.textContaining('Stop 1'), findsNothing);
    expect(device.locationReads, 1);
  });

  testWidgets('unavailable GPS reports the failure without adding a stop', (
    tester,
  ) async {
    final device = _PilotDevice()
      ..readFailure = const LocationReadException(LocationFailure.unavailable);
    await open(
      tester,
      device: device,
      builder: (_, _, _) => const SizedBox.expand(),
    );
    await tester.tap(find.text('GPS / manual pilot'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use device GPS'));
    await tester.pumpAndSettle();
    expect(find.text('Device location is unavailable.'), findsOneWidget);
    expect(find.textContaining('Stop 1'), findsNothing);
  });

  testWidgets('explicit GPS fix is labelled and ordered before a manual stop', (
    tester,
  ) async {
    final device = _PilotDevice();
    await open(
      tester,
      device: device,
      builder: (_, _, _) => const SizedBox.expand(),
    );
    await tester.tap(find.text('GPS / manual pilot'));
    await tester.pumpAndSettle();
    expect(device.locationReads, 0);
    await tester.tap(find.text('Use device GPS'));
    await tester.pumpAndSettle();
    expect(device.locationReads, 1);
    expect(find.textContaining('Stop 1 · Device GPS'), findsOneWidget);
    expect(find.textContaining('not saved or uploaded'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, 'Latitude'), '7.1');
    await tester.enterText(find.widgetWithText(TextField, 'Longitude'), '80.1');
    await tester.tap(find.text('Add manual waypoint'));
    await tester.pump();
    expect(find.textContaining('Stop 1 · Device GPS'), findsOneWidget);
    expect(find.textContaining('Stop 2 · Manual'), findsOneWidget);
  });

  testWidgets('switching modes discards a late GPS response safely', (
    tester,
  ) async {
    final device = _PilotDevice()
      ..pendingLocation = Completer<LocationSample>();
    await open(
      tester,
      device: device,
      builder: (_, _, _) => const SizedBox.expand(),
    );
    await tester.tap(find.text('GPS / manual pilot'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use device GPS'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Reading GPS…'), findsOneWidget);

    await tester.tap(find.text('Synthetic sample'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('GPS / manual pilot'));
    await tester.pumpAndSettle();
    expect(find.text('Use device GPS'), findsOneWidget);

    device.pendingLocation!.complete(
      LocationSample(
        latitude: 6.9271,
        longitude: 79.8612,
        accuracyMeters: 5,
        capturedAt: DateTime.utc(2026),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Stop 1'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

class _PilotDevice implements DevicePermissions, CurrentLocation {
  DevicePermissionStatus permission = DevicePermissionStatus.granted;
  int permissionChecks = 0;
  int permissionRequests = 0;
  int locationReads = 0;
  Exception? readFailure;
  Completer<LocationSample>? pendingLocation;

  @override
  Future<DevicePermissionStatus> check(DevicePermission permission) async {
    permissionChecks++;
    expect(permission, DevicePermission.location);
    return this.permission;
  }

  @override
  Future<DevicePermissionStatus> request(DevicePermission permission) async {
    permissionRequests++;
    expect(permission, DevicePermission.location);
    return this.permission;
  }

  @override
  Future<LocationSample> read() {
    locationReads++;
    if (readFailure case final error?) return Future.error(error);
    if (pendingLocation case final pending?) return pending.future;
    return Future.value(
      LocationSample(
        latitude: 6.9271,
        longitude: 79.8612,
        accuracyMeters: 5,
        capturedAt: DateTime.utc(2026),
      ),
    );
  }
}
