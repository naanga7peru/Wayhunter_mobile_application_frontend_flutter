import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:wayhunter_mobile/core/services/device_interfaces.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/mapbox_route_renderer.dart';
import 'package:wayhunter_mobile/shared/domain/models/coordinates.dart';

enum WaypointSource { manual, deviceGps }

MapboxRouteGeometry pilotWaypointGeometry(List<PilotWaypoint> waypoints) {
  final stops = [
    for (final waypoint in waypoints)
      (latitude: waypoint.latitude, longitude: waypoint.longitude),
  ];
  final connectingLine = stops.length >= 2
      ? stops
      : <({double latitude, double longitude})>[];
  final caption = switch (stops.length) {
    0 => 'Add a manual or device GPS waypoint to begin.',
    1 => 'One waypoint · no route connection is drawn.',
    _ => 'Straight-line waypoint connection only · not a driving route.',
  };
  return MapboxRouteGeometry.synthetic(
    route: connectingLine,
    stops: stops,
    caption: caption,
    markersOnly: stops.length == 1,
  );
}

@immutable
class PilotWaypoint {
  const PilotWaypoint({
    required this.latitude,
    required this.longitude,
    required this.source,
  });

  final double latitude;
  final double longitude;
  final WaypointSource source;

  bool get isValid => validCoordinates(latitude, longitude);
}

class MapboxPrototypeScreen extends StatefulWidget {
  const MapboxPrototypeScreen({
    super.key,
    required this.android,
    required this.configured,
    this.permissions = const UnavailableDeviceServices(),
    this.location = const UnavailableDeviceServices(),
    this.mapBuilder,
  });

  final bool android;
  final bool configured;
  final DevicePermissions permissions;
  final CurrentLocation location;
  @visibleForTesting
  final PrototypeMapBuilder? mapBuilder;

  @override
  State<MapboxPrototypeScreen> createState() => _MapboxPrototypeScreenState();
}

class _MapboxPrototypeScreenState extends State<MapboxPrototypeScreen> {
  final _latitude = TextEditingController();
  final _longitude = TextEditingController();
  final List<PilotWaypoint> _waypoints = [];
  bool _pilotMode = false;
  bool _readingLocation = false;
  int _locationAttempt = 0;
  String? _status;

  MapboxRouteGeometry get _geometry {
    if (!_pilotMode) return MapboxRouteGeometry.colomboDemo;
    return pilotWaypointGeometry(_waypoints);
  }

  void _setPilotMode(bool pilot) {
    if (_pilotMode == pilot) return;
    _locationAttempt++;
    setState(() {
      _pilotMode = pilot;
      _readingLocation = false;
      _status = null;
    });
  }

  void _addManualWaypoint() {
    final latitude = double.tryParse(_latitude.text.trim());
    final longitude = double.tryParse(_longitude.text.trim());
    if (!validCoordinates(latitude, longitude) ||
        latitude == null ||
        longitude == null) {
      setState(() => _status = 'Enter valid latitude and longitude values.');
      return;
    }
    setState(() {
      _waypoints.add(
        PilotWaypoint(
          latitude: latitude,
          longitude: longitude,
          source: WaypointSource.manual,
        ),
      );
      _status = 'Manual waypoint added.';
      _latitude.clear();
      _longitude.clear();
    });
  }

  Future<void> _addDeviceLocation() async {
    if (_readingLocation) return;
    final attempt = ++_locationAttempt;
    setState(() {
      _readingLocation = true;
      _status = 'Requesting a one-time device GPS fix…';
    });
    try {
      var permission = await widget.permissions.check(
        DevicePermission.location,
      );
      if (!_isCurrentLocationAttempt(attempt)) return;
      if (permission == DevicePermissionStatus.denied) {
        permission = await widget.permissions.request(
          DevicePermission.location,
        );
      }
      if (!_isCurrentLocationAttempt(attempt)) return;
      if (permission != DevicePermissionStatus.granted) {
        setState(() => _status = _permissionMessage(permission));
        return;
      }

      final sample = await widget.location.read();
      if (!_isCurrentLocationAttempt(attempt)) return;
      if (!validCoordinates(sample.latitude, sample.longitude)) {
        setState(() => _status = 'Device returned invalid coordinates.');
        return;
      }
      setState(() {
        _waypoints.add(
          PilotWaypoint(
            latitude: sample.latitude,
            longitude: sample.longitude,
            source: WaypointSource.deviceGps,
          ),
        );
        _status = 'Device GPS waypoint added. It was not saved or uploaded.';
      });
    } on LocationReadException catch (error) {
      if (!_isCurrentLocationAttempt(attempt)) return;
      final message = switch (error.reason) {
        LocationFailure.serviceDisabled =>
          'Location services are off. Enable Location in Android Settings.',
        LocationFailure.permissionDenied =>
          'Location permission was denied. Allow it and try again.',
        LocationFailure.timedOut =>
          'GPS did not return a fix in time. Retry when location is available.',
        LocationFailure.unavailable => 'Device location is unavailable.',
      };
      setState(() => _status = message);
    } on Exception {
      if (_isCurrentLocationAttempt(attempt)) {
        setState(() => _status = 'Device location is unavailable. Try again.');
      }
    } finally {
      if (mounted && attempt == _locationAttempt) {
        setState(() => _readingLocation = false);
      }
    }
  }

  bool _isCurrentLocationAttempt(int attempt) =>
      mounted && attempt == _locationAttempt && _pilotMode;

  String _permissionMessage(DevicePermissionStatus status) => switch (status) {
    DevicePermissionStatus.denied =>
      'Location permission denied. You can still enter coordinates manually.',
    DevicePermissionStatus.permanentlyDenied =>
      'Location permission is blocked. Allow it in Android Settings.',
    DevicePermissionStatus.unavailable =>
      'Location permission is unavailable on this device.',
    DevicePermissionStatus.granted => 'Location permission granted.',
  };

  @override
  void dispose() {
    _locationAttempt++;
    _latitude.dispose();
    _longitude.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!kDebugMode) {
      return const Scaffold(
        body: Center(child: Text('This prototype is debug-only.')),
      );
    }
    final stops = _geometry.stops;
    return MapboxRouteRenderer(
      android: widget.android,
      configured: widget.configured,
      geometry: _geometry,
      title: 'Mapbox Android prototype',
      allowPinSelection: !_pilotMode,
      mapBuilder: widget.mapBuilder,
      fitButtonLabel: _pilotMode ? 'Fit waypoints' : 'Fit route',
      emptyGeometryMessage: 'Add a waypoint to display the Mapbox pilot.',
      prototypeControls: _controls(stops),
    );
  }

  Widget _controls(
    List<({double latitude, double longitude})> stops,
  ) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('Synthetic sample')),
            ButtonSegment(value: true, label: Text('GPS / manual pilot')),
          ],
          selected: {_pilotMode},
          onSelectionChanged: (selection) => _setPilotMode(selection.first),
        ),
        if (_pilotMode) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _latitude,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  decoration: const InputDecoration(labelText: 'Latitude'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _longitude,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  decoration: const InputDecoration(labelText: 'Longitude'),
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton(
                onPressed: _addManualWaypoint,
                child: const Text('Add manual waypoint'),
              ),
              OutlinedButton.icon(
                onPressed: _readingLocation ? null : _addDeviceLocation,
                icon: const Icon(Icons.my_location),
                label: Text(
                  _readingLocation ? 'Reading GPS…' : 'Use device GPS',
                ),
              ),
            ],
          ),
          if (_status case final status?)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(status),
            ),
          for (final (index, waypoint) in _waypoints.indexed)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(
                'Stop ${index + 1} · ${waypoint.source == WaypointSource.manual ? 'Manual' : 'Device GPS'}',
              ),
              subtitle: Text(
                '${waypoint.latitude.toStringAsFixed(5)}, '
                '${waypoint.longitude.toStringAsFixed(5)}',
              ),
              trailing: IconButton(
                tooltip: 'Remove stop ${index + 1}',
                onPressed: () => setState(() {
                  _waypoints.removeAt(index);
                  _status = 'Stop removed. Remaining stop order is preserved.';
                }),
                icon: const Icon(Icons.close),
              ),
            ),
          if (stops.length >= 2)
            const Text(
              'The blue line only joins waypoint coordinates in order. '
              'It is not a driving route.',
            ),
          const Text(
            'This debug pilot does not search, route, save or upload coordinates.',
          ),
        ],
      ],
    ),
  );
}
