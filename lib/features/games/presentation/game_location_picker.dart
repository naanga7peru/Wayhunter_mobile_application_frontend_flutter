import 'package:flutter/material.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' as mapbox;
import 'package:wayhunter_mobile/features/traveller/planning/presentation/mapbox_route_renderer.dart';

typedef GameLocation = ({double latitude, double longitude});

class GameLocationPicker extends StatefulWidget {
  const GameLocationPicker({super.key, this.initial});
  final GameLocation? initial;

  @override
  State<GameLocationPicker> createState() => _GameLocationPickerState();
}

class _GameLocationPickerState extends State<GameLocationPicker> {
  late final bool _configured = configureMapboxAccessToken();
  late GameLocation? _selection = widget.initial;
  mapbox.PointAnnotationManager? _markers;
  bool _loading = true;
  String? _error;
  int _revision = 0;
  int _mapGeneration = 0;
  bool _drawing = false;
  bool _redrawPending = false;

  Future<void> _draw() async {
    final markers = _markers;
    final selected = _selection;
    if (markers == null || selected == null) return;
    if (_drawing) {
      _redrawPending = true;
      return;
    }
    _drawing = true;
    final revision = ++_revision;
    try {
      await markers.deleteAll();
      if (!mounted || revision != _revision) return;
      await markers.create(
        mapbox.PointAnnotationOptions(
          geometry: mapbox.Point(
            coordinates: mapbox.Position(selected.longitude, selected.latitude),
          ),
          textField: '●',
          textSize: 30,
          textColor: const Color(0xFF06469C).toARGB32(),
          textHaloColor: Colors.white.toARGB32(),
          textHaloWidth: 3,
        ),
      );
    } on Exception {
      if (mounted) {
        setState(() => _error = 'Could not display the selected location.');
      }
    } finally {
      _drawing = false;
      if (mounted && _redrawPending) {
        _redrawPending = false;
        await _draw();
      }
    }
  }

  Future<void> _initialize(mapbox.MapboxMap map) async {
    try {
      _markers = await map.annotations.createPointAnnotationManager();
      map.addInteraction(
        mapbox.TapInteraction.onMap((event) {
          final point = event.point.coordinates;
          final lat = point.lat.toDouble(), lon = point.lng.toDouble();
          if (!lat.isFinite ||
              !lon.isFinite ||
              lat.abs() > 90 ||
              lon.abs() > 180) {
            return;
          }
          setState(() {
            _selection = (latitude: lat, longitude: lon);
            _error = null;
          });
          _draw();
        }),
      );
      if (!mounted) return;
      setState(() => _loading = false);
      await _draw();
    } on Exception {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Could not initialize the map.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Select hunt location')),
    body: SafeArea(
      child: Column(
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (_configured)
                  mapbox.MapWidget(
                    key: ValueKey(_mapGeneration),
                    styleUri: mapbox.MapboxStyles.MAPBOX_STREETS,
                    viewport: mapbox.CameraViewportState(
                      center: mapbox.Point(
                        coordinates: mapbox.Position(
                          widget.initial?.longitude ?? 80.7718,
                          widget.initial?.latitude ?? 7.8731,
                        ),
                      ),
                      zoom: widget.initial == null ? 6.3 : 14,
                    ),
                    onMapCreated: _initialize,
                    onMapLoadErrorListener: (_) {
                      if (mounted) {
                        setState(() {
                          _loading = false;
                          _error = 'Mapbox could not load the map.';
                        });
                      }
                    },
                  ),
                if (!_configured || _error != null)
                  Center(
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _error ??
                                  'Mapbox token is not configured for this build.',
                            ),
                            if (_configured && _error != null)
                              TextButton(
                                onPressed: () => setState(() {
                                  _markers = null;
                                  _revision++;
                                  _error = null;
                                  _loading = true;
                                  _mapGeneration++;
                                }),
                                child: const Text('Retry map'),
                              ),
                          ],
                        ),
                      ),
                    ),
                  )
                else if (_loading)
                  const Center(child: CircularProgressIndicator()),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _selection == null
                      ? 'Tap the map to select a location.'
                      : 'Selected: ${_selection!.latitude.toStringAsFixed(6)}, ${_selection!.longitude.toStringAsFixed(6)}',
                ),
                const SizedBox(height: 8),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Cancel'),
                    ),
                    FilledButton(
                      onPressed:
                          _selection == null || _error != null || _loading
                          ? null
                          : () => Navigator.of(context).pop(_selection),
                      child: const Text('Confirm Location'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
