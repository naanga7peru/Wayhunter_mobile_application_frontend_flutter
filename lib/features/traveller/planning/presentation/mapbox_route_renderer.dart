import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';
import 'package:wayhunter_mobile/features/traveller/planning/domain/trip_route_preview.dart';
import 'package:wayhunter_mobile/shared/domain/models/coordinates.dart';

bool get isMapboxDebugAndroid =>
    kDebugMode && !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

bool configureMapboxAccessToken() {
  const token = String.fromEnvironment('WAYHUNTER_MAPBOX_PUBLIC_TOKEN');
  if (!token.startsWith('pk.') || token.length <= 3) return false;
  MapboxOptions.setAccessToken(token);
  return true;
}

bool configureMapboxRouteRenderer() =>
    isMapboxDebugAndroid && configureMapboxAccessToken();

typedef PrototypeMapBuilder =
    Widget Function(
      void Function(Future<void> Function()) onReady,
      VoidCallback onUnavailable,
      ValueChanged<Point> onPinSelected,
    );

class MapboxRouteRenderer extends StatefulWidget {
  const MapboxRouteRenderer({
    super.key,
    required this.android,
    required this.configured,
    this.geometry = MapboxRouteGeometry.colomboDemo,
    this.title = 'Mapbox Android prototype',
    this.allowPinSelection = true,
    this.mapBuilder,
    this.prototypeControls,
    this.emptyGeometryMessage = 'Synthetic route geometry unavailable.',
    this.fitButtonLabel = 'Fit route',
  });

  final bool android;
  final bool configured;
  final MapboxRouteGeometry geometry;
  final String title;
  final bool allowPinSelection;
  @visibleForTesting
  final PrototypeMapBuilder? mapBuilder;
  final Widget? prototypeControls;
  final String emptyGeometryMessage;
  final String fitButtonLabel;

  @override
  State<MapboxRouteRenderer> createState() => _MapboxRouteRendererState();
}

class _MapboxRouteRendererState extends State<MapboxRouteRenderer> {
  static const _timeout = Duration(seconds: 20);
  Timer? _loadTimer;
  Future<void> Function()? _fitRoute;
  Point? _pin;
  bool _unavailable = false;
  int _attempt = 0;

  bool get _canLoad =>
      kDebugMode &&
      widget.android &&
      widget.configured &&
      widget.geometry.isValid;

  @override
  void initState() {
    super.initState();
    if (_canLoad) _startTimeout();
  }

  void _startTimeout() {
    final attempt = _attempt;
    _loadTimer = Timer(_timeout, () => _fail(attempt));
  }

  @override
  void didUpdateWidget(MapboxRouteRenderer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.geometry != widget.geometry ||
        oldWidget.allowPinSelection != widget.allowPinSelection ||
        oldWidget.android != widget.android ||
        oldWidget.configured != widget.configured) {
      _loadTimer?.cancel();
      _attempt++;
      _unavailable = false;
      _fitRoute = null;
      _pin = null;
      if (_canLoad) _startTimeout();
    }
  }

  bool _isCurrent(int attempt) =>
      mounted && attempt == _attempt && !_unavailable;

  void _fail(int attempt) {
    if (!_isCurrent(attempt)) return;
    _loadTimer?.cancel();
    setState(() {
      _unavailable = true;
      _fitRoute = null;
      _pin = null;
    });
  }

  void _retry() {
    setState(() {
      _attempt++;
      _unavailable = false;
    });
    _startTimeout();
  }

  Future<void> _fit() async {
    final attempt = _attempt;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _fitRoute?.call();
    } on Exception {
      if (!_isCurrent(attempt)) return;
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not fit the route.')),
      );
    }
  }

  @override
  void dispose() {
    _loadTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title)),
    body: SafeArea(child: _body()),
  );

  Widget _body() {
    if (!kDebugMode || !widget.android) {
      return const Center(child: Text('Map available on Android debug only.'));
    }
    if (!widget.configured) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Mapbox configuration missing. Set WAYHUNTER_MAPBOX_PUBLIC_TOKEN '
            'to a Mapbox public token.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    if (!widget.geometry.isValid) {
      return Column(
        children: [
          const Expanded(child: SizedBox.expand()),
          Text(widget.emptyGeometryMessage),
          ?widget.prototypeControls,
        ],
      );
    }
    if (_unavailable) {
      return Column(
        children: [
          Expanded(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Mapbox map unavailable.'),
                  FilledButton(onPressed: _retry, child: const Text('Retry')),
                ],
              ),
            ),
          ),
          ?widget.prototypeControls,
        ],
      );
    }
    final attempt = _attempt;
    final mapBuilder = widget.mapBuilder;
    void ready(Future<void> Function() fitRoute) {
      if (!_isCurrent(attempt)) return;
      _loadTimer?.cancel();
      setState(() => _fitRoute = fitRoute);
    }

    void unavailable() => _fail(attempt);
    void selectPin(Point point) {
      if (!_isCurrent(attempt) || !widget.allowPinSelection) return;
      setState(() => _pin = point);
    }

    final pin = _pin?.coordinates;
    return Column(
      children: [
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              KeyedSubtree(
                key: ValueKey(attempt),
                child: mapBuilder != null
                    ? mapBuilder(ready, unavailable, selectPin)
                    : _MapboxCanvas(
                        geometry: widget.geometry,
                        onReady: ready,
                        onUnavailable: unavailable,
                        onPinSelected: widget.allowPinSelection
                            ? selectPin
                            : null,
                      ),
              ),
              if (_fitRoute == null)
                const Center(
                  child: Card(
                    child: Padding(
                      padding: EdgeInsets.all(12),
                      child: Text('Loading Mapbox map…'),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.geometry.caption),
              if (widget.allowPinSelection)
                Text(
                  pin == null
                      ? 'Tap the map to place a pin.'
                      : 'Selected pin: ${pin.lat.toStringAsFixed(5)}, '
                            '${pin.lng.toStringAsFixed(5)}',
                ),
              TextButton(
                onPressed: _fitRoute == null ? null : _fit,
                child: Text(widget.fitButtonLabel),
              ),
            ],
          ),
        ),
        ?widget.prototypeControls,
      ],
    );
  }
}

/// This renderer accepts synthetic fixtures. Live trip/Places/Routes data has
/// no authorized Mapbox source in the current application.
class MapboxRouteGeometry {
  const MapboxRouteGeometry._(
    this.route,
    this.stops,
    this.caption,
    this.markersOnly,
  );

  factory MapboxRouteGeometry.synthetic({
    required List<TripRoutePoint> route,
    required List<TripRoutePoint> stops,
    String caption = 'Synthetic route',
    bool markersOnly = false,
  }) => MapboxRouteGeometry._(
    List.unmodifiable(route),
    List.unmodifiable(stops),
    caption,
    markersOnly,
  );

  // Hand-authored sample points in Sri Lanka, shared by both debug entry points.
  static const _colombo = (latitude: 6.9271, longitude: 79.8612);
  static const _kelaniya = (latitude: 6.9501, longitude: 79.9215);
  static const _biyagama = (latitude: 6.9493, longitude: 79.9918);
  static const colomboDemo = MapboxRouteGeometry._(
    [
      _colombo,
      (latitude: 6.9354, longitude: 79.8880),
      _kelaniya,
      (latitude: 6.9533, longitude: 79.9535),
      _biyagama,
    ],
    [_colombo, _kelaniya, _biyagama],
    'Synthetic route · 1 Colombo → 2 Kelaniya → 3 Biyagama',
    false,
  );

  final List<TripRoutePoint> route;
  final List<TripRoutePoint> stops;
  final String caption;
  final bool markersOnly;

  bool get isValid =>
      (markersOnly ? route.isEmpty : route.length >= 2) &&
      stops.isNotEmpty &&
      [
        ...route,
        ...stops,
      ].every((point) => validCoordinates(point.latitude, point.longitude));

  static Position _position(TripRoutePoint point) =>
      Position(point.longitude, point.latitude);

  LineString get line => LineString(coordinates: route.map(_position).toList());

  List<Point> get cameraPoints => [
    for (final point in [...route, ...stops])
      Point(coordinates: _position(point)),
  ];

  List<PointAnnotationOptions> get numberedStops => [
    for (final (index, point) in stops.indexed)
      PointAnnotationOptions(
        geometry: Point(coordinates: _position(point)),
        textField: '${index + 1}',
        textSize: 18,
        textColor: const Color(0xFF14243A).toARGB32(),
        textHaloColor: Colors.white.toARGB32(),
        textHaloWidth: 2,
      ),
  ];
}

class _MapboxCanvas extends StatefulWidget {
  const _MapboxCanvas({
    required this.geometry,
    required this.onReady,
    required this.onUnavailable,
    required this.onPinSelected,
  });

  final MapboxRouteGeometry geometry;
  final void Function(Future<void> Function()) onReady;
  final VoidCallback onUnavailable;
  final ValueChanged<Point>? onPinSelected;

  @override
  State<_MapboxCanvas> createState() => _MapboxCanvasState();
}

class _MapboxCanvasState extends State<_MapboxCanvas> {
  late final _initialViewport = CameraViewportState(
    center: widget.geometry.cameraPoints.first,
    zoom: 11,
  );
  MapboxMap? _map;
  bool _loaded = false;
  bool _initializing = false;
  bool _placingPin = false;
  bool _ready = false;

  Future<void> _fitRoute(MapboxMap map) async {
    final camera = await map.cameraForCoordinates(
      widget.geometry.cameraPoints,
      MbxEdgeInsets(top: 50, left: 42, bottom: 50, right: 42),
      null,
      null,
    );
    if (mounted) await map.setCamera(camera);
  }

  Future<void> _initialize() async {
    final map = _map;
    if (map == null || !_loaded || _initializing) return;
    _initializing = true;
    try {
      if (widget.geometry.route.length >= 2) {
        final polyline = await map.annotations
            .createPolylineAnnotationManager();
        if (!mounted) return;
        await polyline.create(
          PolylineAnnotationOptions(
            geometry: widget.geometry.line,
            lineColor: const Color(0xFF0E68C7).toARGB32(),
            lineWidth: 5,
          ),
        );
      }
      if (!mounted) return;
      final markers = await map.annotations.createPointAnnotationManager();
      if (!mounted) return;
      await markers.createMulti(widget.geometry.numberedStops);
      if (!mounted) return;
      if (widget.onPinSelected != null) {
        final pin = await map.annotations.createCircleAnnotationManager();
        if (!mounted) return;
        map.addInteraction(
          TapInteraction.onMap((event) => _selectPin(pin, event.point)),
        );
      }
      await _fitRoute(map);
      if (!mounted) return;
      _ready = true;
      widget.onReady(() => _fitRoute(map));
    } on Exception {
      if (mounted) widget.onUnavailable();
    }
  }

  Future<void> _selectPin(CircleAnnotationManager manager, Point point) async {
    if (!_ready || _placingPin) return;
    _placingPin = true;
    try {
      await manager.deleteAll();
      if (!mounted) return;
      await manager.create(
        CircleAnnotationOptions(
          geometry: point,
          circleColor: const Color(0xFFB83C2E).toARGB32(),
          circleRadius: 8,
          circleStrokeColor: Colors.white.toARGB32(),
          circleStrokeWidth: 2,
        ),
      );
      if (mounted) widget.onPinSelected?.call(point);
    } on Exception {
      if (mounted) widget.onUnavailable();
    } finally {
      _placingPin = false;
    }
  }

  @override
  Widget build(BuildContext context) => MapWidget(
    viewport: _initialViewport,
    onMapCreated: (map) {
      _map = map;
      unawaited(_initialize());
    },
    onMapLoadedListener: (_) {
      _loaded = true;
      unawaited(_initialize());
    },
    onMapLoadErrorListener: (_) {
      if (!_ready) widget.onUnavailable();
    },
  );
}
