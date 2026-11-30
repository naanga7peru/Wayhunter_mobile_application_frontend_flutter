import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:wayhunter_mobile/core/theme/wayhunter_theme.dart';
import 'package:wayhunter_mobile/core/services/android_location_services.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/mapbox_route_renderer.dart';
import 'package:wayhunter_mobile/dev/mapbox_waypoint_pilot.dart';

export 'package:wayhunter_mobile/dev/mapbox_waypoint_pilot.dart'
    show
        MapboxPrototypeScreen,
        PilotWaypoint,
        WaypointSource,
        pilotWaypointGeometry;
export 'package:wayhunter_mobile/features/traveller/planning/presentation/mapbox_route_renderer.dart'
    show PrototypeMapBuilder;

void main() {
  if (!kDebugMode) return;

  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    MaterialApp(
      theme: WayhunterTheme.light,
      home: MapboxPrototypeScreen(
        android: isMapboxDebugAndroid,
        configured: configureMapboxRouteRenderer(),
        permissions: const AndroidLocationServices(),
        location: const AndroidLocationServices(),
      ),
    ),
  );
}
