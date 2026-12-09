import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:wayhunter_mobile/app/bootstrap/foundation_services.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/services/device_interfaces.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_states.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_surface.dart';
import 'package:wayhunter_mobile/features/traveller/planning/data/trip_plans_api.dart';
import 'package:wayhunter_mobile/features/traveller/planning/domain/trip_plan.dart';
import 'package:wayhunter_mobile/features/traveller/planning/domain/trip_route_preview.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/mapbox_route_renderer.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/trip_plan_widgets.dart';

class TripRouteReview extends StatefulWidget {
  const TripRouteReview({super.key, required this.plan, required this.api});

  final TripPlan plan;
  final TripPlansApi api;

  @override
  State<TripRouteReview> createState() => _TripRouteReviewState();
}

class _TripRouteReviewState extends State<TripRouteReview> {
  static const _enableMapboxPreview = bool.fromEnvironment(
    'WAYHUNTER_ENABLE_MAPBOX_ROUTE_PREVIEW',
  );

  late Future<TripRoutePreview> _preview = _loadPreview();
  late final _orderedStops = [...widget.plan.stops]
    ..sort((first, second) => first.order.compareTo(second.order));

  // A fast failure can arrive before FutureBuilder subscribes after Retry.
  Future<TripRoutePreview> _loadPreview() =>
      widget.api.previewRoute(widget.plan)..ignore();

  void _openMapboxPreview() {
    final api = widget.api;
    if (!_enableMapboxPreview ||
        !isMapboxDebugAndroid ||
        !api.canShowPrivateData ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    final configured = configureMapboxRouteRenderer();
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ListenableBuilder(
          listenable: api.sessionChanges,
          builder: (_, _) => api.canShowPrivateData
              ? MapboxRouteRenderer(
                  android: isMapboxDebugAndroid,
                  configured: configured,
                  geometry: MapboxRouteGeometry.colomboDemo,
                  title: 'Mapbox synthetic route preview',
                  allowPinSelection: false,
                )
              : const Scaffold(
                  body: SafeArea(
                    child: WayhunterUnavailableView(
                      title: 'Route review access unavailable',
                    ),
                  ),
                ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.api.sessionChanges,
    builder: (context, _) => widget.api.canShowPrivateData
        ? _review(context)
        : const TripContent(
            title: 'Route review',
            children: [
              WayhunterUnavailableView(
                title: 'Route estimate unavailable',
                message: 'Your account cannot access route review.',
              ),
            ],
          ),
  );

  Widget _review(BuildContext context) => TripContent(
    title: 'Route review',
    children: [
      Text(widget.plan.information.name),
      if (TripRoutePreview.supportsStops(widget.plan.stops))
        FutureBuilder<TripRoutePreview>(
          future: _preview,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const WayhunterLoadingView(label: 'Calculating route');
            }
            if (snapshot.error case ApiException(statusCode: 429)) {
              return const WayhunterUnavailableView(
                title: 'Daily route preview limit reached',
                message: 'Try again another day.',
              );
            }
            if (snapshot.hasError) {
              return WayhunterErrorView(
                title: 'Route estimate unavailable',
                message: switch (snapshot.error) {
                  ApiException(kind: ApiError.timeout || ApiError.network) =>
                    'Check your connection and try again.',
                  ApiException(
                    kind: ApiError.unauthorized || ApiError.forbidden,
                  ) =>
                    'Your account cannot access route review.',
                  ApiException(kind: ApiError.invalidResponse) ||
                  ApiException(
                    statusCode: 502,
                  ) => 'The route service returned an invalid estimate.',
                  _ => 'The route service could not calculate an estimate.',
                },
                onRetry: () {
                  final preview = _loadPreview();
                  setState(() {
                    _preview = preview;
                  });
                },
              );
            }
            final result = snapshot.requireData;
            final maps = context
                .dependOnInheritedWidgetOfExactType<FoundationServices>()
                ?.maps;
            return WayhunterSurfaceCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Distance · ${result.distanceKm.toStringAsFixed(1)} km'),
                  Text(
                    'Estimated travel time · ${result.durationMinutes.toStringAsFixed(1)} min',
                  ),
                  Text(
                    result.provider == 'GoogleRoutes'
                        ? 'Google Routes'
                        : result.provider,
                  ),
                  const Text('Estimate excludes live traffic.'),
                  const SizedBox(height: 12),
                  _RouteMap(
                    maps: maps ?? const UnavailableDeviceServices(),
                    geometry: result.geometry,
                    stops: _orderedStops,
                  ),
                ],
              ),
            );
          },
        )
      else
        const WayhunterUnavailableView(
          title: 'Route estimate needs saved map locations',
          message: 'Add 2 to 25 ordered stops with a map location on each.',
        ),
      for (final (index, stop) in _orderedStops.indexed)
        Text('${index + 1}. ${stop.name}'),
      if (_enableMapboxPreview && isMapboxDebugAndroid)
        OutlinedButton(
          onPressed: _openMapboxPreview,
          child: const Text('Open synthetic Mapbox preview'),
        ),
    ],
  );
}

enum _RouteMapStatus { checking, starting, ready, unavailable }

class _RouteMap extends StatefulWidget {
  const _RouteMap({
    required this.maps,
    required this.geometry,
    required this.stops,
  });

  final MapProvider maps;
  final List<TripRoutePoint> geometry;
  final List<TripStop> stops;

  @override
  State<_RouteMap> createState() => _RouteMapState();
}

class _RouteMapState extends State<_RouteMap> {
  static const _timeout = Duration(seconds: 15);
  _RouteMapStatus _status = _RouteMapStatus.checking;
  Timer? _startTimer;
  late final _points = [
    for (final point in widget.geometry)
      LatLng(point.latitude, point.longitude),
  ];
  late final _markers = {
    for (final (index, stop) in widget.stops.indexed)
      Marker(
        markerId: MarkerId(stop.id),
        position: LatLng(stop.latitude!.toDouble(), stop.longitude!.toDouble()),
        infoWindow: InfoWindow(title: '${index + 1}. ${stop.name}'),
      ),
  };

  @override
  void initState() {
    super.initState();
    unawaited(_checkAvailability());
  }

  Future<void> _checkAvailability() async {
    try {
      final status = await widget.maps.availability().timeout(_timeout);
      if (!mounted) return;
      if (status == MapProviderStatus.available) {
        setState(() => _status = _RouteMapStatus.starting);
        _startTimer = Timer(_timeout, _showUnavailable);
        return;
      }
    } on Exception {
      // A missing or stalled Maps service leaves the route estimate visible.
    }
    _showUnavailable();
  }

  void _showUnavailable() {
    if (mounted) setState(() => _status = _RouteMapStatus.unavailable);
  }

  Future<void> _mapCreated(GoogleMapController controller) async {
    if (!mounted || _status != _RouteMapStatus.starting) return;
    _startTimer?.cancel();
    setState(() => _status = _RouteMapStatus.ready);

    var south = _points.first.latitude;
    var north = south;
    var west = _points.first.longitude;
    var east = west;
    for (final point in [
      ..._points,
      ..._markers.map((stop) => stop.position),
    ]) {
      south = math.min(south, point.latitude);
      north = math.max(north, point.latitude);
      west = math.min(west, point.longitude);
      east = math.max(east, point.longitude);
    }
    if (south == north && west == east) return;
    try {
      await controller.moveCamera(
        CameraUpdate.newLatLngBounds(
          LatLngBounds(
            southwest: LatLng(south, west),
            northeast: LatLng(north, east),
          ),
          32,
        ),
      );
    } on Exception {
      // The map still opens at the first route point if camera fitting fails.
    }
  }

  @override
  void dispose() {
    _startTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => switch (_status) {
    _RouteMapStatus.checking => const Text('Checking route map…'),
    _RouteMapStatus.unavailable => const Text('Route map unavailable.'),
    _RouteMapStatus.starting || _RouteMapStatus.ready => SizedBox(
      height: 260,
      child: Stack(
        fit: StackFit.expand,
        children: [
          GoogleMap(
            initialCameraPosition: CameraPosition(
              target: _points.first,
              zoom: 12,
            ),
            onMapCreated: _mapCreated,
            mapToolbarEnabled: false,
            myLocationButtonEnabled: false,
            zoomControlsEnabled: false,
            markers: _markers,
            polylines: {
              Polyline(
                polylineId: const PolylineId('trip-route'),
                points: _points,
                color: Theme.of(context).colorScheme.primary,
                width: 5,
              ),
            },
          ),
          if (_status == _RouteMapStatus.starting)
            const Center(child: Text('Loading route map…')),
        ],
      ),
    ),
  };
}
