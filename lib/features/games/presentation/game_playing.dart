import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' as mapbox;
import 'package:wayhunter_mobile/features/traveller/planning/presentation/mapbox_route_renderer.dart'
    show configureMapboxAccessToken;
import 'package:flutter/material.dart';
import 'package:geocoding/geocoding.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/services/device_interfaces.dart';

import '../data/api_games_reader.dart';
import '../domain/games_reader.dart';
import 'game_navigation.dart';
import 'game_imperial_ui.dart';

const _districts = <String>[
  'Ampara',
  'Anuradhapura',
  'Badulla',
  'Batticaloa',
  'Colombo',
  'Galle',
  'Gampaha',
  'Hambantota',
  'Jaffna',
  'Kalutara',
  'Kandy',
  'Kegalle',
  'Kilinochchi',
  'Kurunegala',
  'Mannar',
  'Matale',
  'Matara',
  'Monaragala',
  'Mullaitivu',
  'Nuwara Eliya',
  'Polonnaruwa',
  'Puttalam',
  'Ratnapura',
  'Trincomalee',
  'Vavuniya',
];
const _allDistricts = 'All districts';
const _purpleInk = GameImperial.navy;
const _purple = GameImperial.blue;
const _purpleMuted = GameImperial.muted;
const _purpleCard = Colors.white;

class PlayGameScreen extends StatefulWidget {
  const PlayGameScreen({
    super.key,
    this.reader,
    this.location,
    this.permissions,
  });

  final GamesReader? reader;
  final CurrentLocation? location;
  final DevicePermissions? permissions;

  @override
  State<PlayGameScreen> createState() => _PlayGameScreenState();
}

class _PlayGameScreenState extends State<PlayGameScreen> {
  List<PublicGame> _games = const [];
  Set<String> _ownedGameIds = const {};
  String? _district;
  String? _error;
  bool _loading = true;
  bool _detecting = false;

  @override
  void initState() {
    super.initState();
    _loadGames();
  }

  Future<void> _loadGames() async {
    final reader = widget.reader;
    if (reader == null) {
      setState(() {
        _loading = false;
        _error =
            'Live discovery unavailable. Sign in to browse approved games.';
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final List<PublicGame> games;
      try {
        games = await reader.readGames(district: _district);
      } catch (error) {
        throw _PlayGameLoadFailure('published games', error);
      }
      final List<CreatedGameSummary> ownGames;
      try {
        ownGames = await reader.readMyGames();
      } catch (error) {
        throw _PlayGameLoadFailure('your created games', error);
      }
      if (!mounted) return;
      setState(() {
        _games = games;
        _ownedGameIds = {
          for (final game in ownGames)
            if (game.id != null) game.id!.toLowerCase(),
        };
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = _describeLoadFailure(error);
      });
    }
  }

  Future<void> _changeDistrict(String? value) async {
    if (!mounted) return;
    setState(() => _district = value == _allDistricts ? null : value);
    await _loadGames();
  }

  String _describeLoadFailure(Object error) {
    if (error is! _PlayGameLoadFailure) {
      return 'Could not load games. Retry after checking your connection.';
    }
    final details = switch (error.cause) {
      ApiException(kind: ApiError.unauthorized || ApiError.forbidden) =>
        'Sign in again to refresh your session.',
      ApiException(kind: ApiError.unavailable, statusCode: final status) =>
        'The Games database/API is unavailable (HTTP ${status ?? 503}).',
      ApiException(kind: ApiError.notFound, statusCode: final status) =>
        'The Games API route was not found (HTTP ${status ?? 404}).',
      ApiException(kind: ApiError.network) =>
        'The backend could not be reached from this device.',
      ApiException(kind: ApiError.timeout) => 'The backend request timed out.',
      ApiException(kind: ApiError.server, statusCode: final status) =>
        'The backend returned an error (HTTP ${status ?? 500}).',
      ApiException(kind: ApiError.invalidResponse) =>
        'The backend response did not match the Games API format.',
      GamesPayloadFormatException(:final message) => message,
      _ => 'The request was rejected. Check the backend response.',
    };
    return 'Could not load ${error.endpoint}: $details';
  }

  Future<void> _detectDistrict() async {
    if (_detecting) return;
    final permissions = widget.permissions;
    final location = widget.location;
    if (permissions == null || location == null) {
      setState(() => _error = 'Location access is unavailable on this device.');
      return;
    }
    setState(() {
      _detecting = true;
      _error = null;
    });
    try {
      var permission = await permissions
          .check(DevicePermission.location)
          .timeout(
            const Duration(seconds: 3),
            onTimeout: () => throw StateError(
              'Location permission check timed out. Please try again.',
            ),
          );
      if (permission != DevicePermissionStatus.granted) {
        permission = await permissions.request(DevicePermission.location);
      }
      if (permission != DevicePermissionStatus.granted) {
        throw StateError(
          'Allow location access or choose a district manually.',
        );
      }
      final sample = await location.read().timeout(
        const Duration(seconds: 5),
        onTimeout: () => throw StateError(
          'GPS response timed out. Try again or select a district manually.',
        ),
      );
      if (!mounted) return;

      final selected = await Navigator.of(context).push<String>(
        MaterialPageRoute<String>(
          builder: (_) => _GameDistrictMapScreen(
            latitude: sample.latitude.toDouble(),
            longitude: sample.longitude.toDouble(),
            initialDistrict: _district,
          ),
        ),
      );

      if (!mounted) return;

      setState(() {
        _detecting = false;
      });

      if (selected == null) return;

      setState(() {
        _district = selected;
        _error = null;
      });

      await _loadGames();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error is StateError
            ? error.message
            : 'Could not detect your district. Choose it from the list.';
        _detecting = false;
      });
    }
  }

  static String _normalize(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');

  static bool _isDistrictLabel(String label, String district) {
    final normalizedLabel = _normalize(label);
    final normalizedDistrict = _normalize(district);
    return normalizedLabel == normalizedDistrict ||
        normalizedLabel.startsWith(normalizedDistrict);
  }

  @override
  Widget build(BuildContext context) {
    final ownFiltered = _games
        .where(
          (game) =>
              !_ownedGameIds.contains(game.id.toLowerCase()) &&
              game.expiresAt.isAfter(DateTime.now()) &&
              (_district == null ||
                  game.district != null &&
                      _normalize(game.district!) == _normalize(_district!)),
        )
        .toList();

    return GameImperialPage(
      children: [
        const GameImperialHeader(
          title: 'Play Game',
          subtitle: 'Find your next real-world adventure.',
        ),

        const GameImperialHero(
          eyebrow: 'ADVENTURE DISCOVERY',
          title: 'The world is your playground.',
          subtitle: 'Explore approved challenges near you.',
          icon: Icons.my_location_rounded,
        ),

        GameImperialCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 13,
            children: [
              const Text(
                'EXPLORE BY DISTRICT',
                style: TextStyle(
                  color: GameImperial.muted,
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.2,
                ),
              ),

              DropdownButtonFormField<String>(
                key: ValueKey(_district),
                initialValue: _district ?? _allDistricts,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'District',
                  prefixIcon: Icon(Icons.location_on_outlined),
                ),
                items: [
                  const DropdownMenuItem(
                    value: _allDistricts,
                    child: Text(_allDistricts),
                  ),
                  for (final district in _districts)
                    DropdownMenuItem(value: district, child: Text(district)),
                ],
                onChanged: _changeDistrict,
              ),

              GameImperialButton(
                label: _detecting
                    ? 'Getting GPS location...'
                    : 'Use my current location',
                onPressed: _detecting ? null : _detectDistrict,
                icon: _detecting
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.my_location),
              ),
            ],
          ),
        ),

        if (_error case final error?)
          GameImperialCard(
            child: Text(error, style: const TextStyle(color: _purpleMuted)),
          ),

        const Text(
          'AVAILABLE ADVENTURES',
          style: TextStyle(
            color: GameImperial.muted,
            fontSize: 11,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.3,
          ),
        ),

        if (_loading)
          const GameImperialCard(
            child: Center(child: CircularProgressIndicator(color: _purple)),
          )
        else if (_error != null && _games.isEmpty)
          GameImperialButton(
            label: 'Retry',
            onPressed: _loadGames,
            icon: const Icon(Icons.refresh),
          )
        else if (ownFiltered.isEmpty)
          GameImperialCard(
            child: Text(
              _district == null
                  ? 'No approved games by other creators are available yet.'
                  : 'No approved games from other creators in $_district yet.',
              style: const TextStyle(color: _purpleMuted),
            ),
          )
        else
          for (final game in ownFiltered)
            GameImperialCard(
              color: _purpleCard,
              padding: EdgeInsets.zero,
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 8,
                ),
                leading: Container(
                  width: 43,
                  height: 43,
                  decoration: BoxDecoration(
                    color: const Color(0xFFEAF3FF),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.explore_outlined, color: _purple),
                ),
                title: Text(
                  game.title,
                  style: const TextStyle(
                    color: _purpleInk,
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 5),
                    Text(
                      game.district ?? 'District not provided',
                      style: const TextStyle(color: _purpleMuted),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Available until ${game.expiresAt.toLocal().toString().split(' ').first}',
                      style: const TextStyle(
                        color: Color(0xFF18764B),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
                trailing: const Icon(Icons.chevron_right, color: _purple),
                onTap: () => Navigator.of(
                  context,
                ).pushNamed<void>(gameDetailsRoute, arguments: game.id),
              ),
            ),
      ],
    );
  }
}

class _PlayGameLoadFailure implements Exception {
  const _PlayGameLoadFailure(this.endpoint, this.cause);

  final String endpoint;
  final Object cause;
}

class _GameDistrictMapScreen extends StatefulWidget {
  const _GameDistrictMapScreen({
    required this.latitude,
    required this.longitude,
    this.initialDistrict,
  });

  final double latitude;
  final double longitude;
  final String? initialDistrict;

  @override
  State<_GameDistrictMapScreen> createState() => _GameDistrictMapScreenState();
}

class _GameDistrictMapScreenState extends State<_GameDistrictMapScreen> {
  String? _selectedDistrict;
  String? _detectedDistrict;
  String? _districtError;

  bool _detectingDistrict = true;
  bool _manualSelection = false;

  bool _configured = false;
  bool _loaded = false;
  bool _drawing = false;
  bool _markerReady = false;

  String? _mapError;

  mapbox.MapboxMap? _map;

  mapbox.Point get _gpsPoint => mapbox.Point(
    coordinates: mapbox.Position(widget.longitude, widget.latitude),
  );

  @override
  void initState() {
    super.initState();

    _selectedDistrict = widget.initialDistrict;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _resolveDistrict();
      }
    });

    _configured = configureMapboxAccessToken();

    if (!_configured) {
      _mapError = 'Mapbox configuration is unavailable.';
    } else {
      Future<void>.delayed(const Duration(seconds: 15), () {
        if (!mounted || _loaded || _mapError != null) {
          return;
        }

        setState(() {
          _mapError =
              'Map loading is taking longer than expected. '
              'You can still choose a district below.';
        });
      });
    }
  }

  Future<void> _resolveDistrict() async {
    if (!mounted) return;

    setState(() {
      _detectingDistrict = true;
      _districtError = null;
      _detectedDistrict = null;
    });

    try {
      final placemarks = await Geocoding()
          .placemarkFromCoordinates(widget.latitude, widget.longitude)
          .timeout(
            const Duration(seconds: 8),
            onTimeout: () => throw StateError(
              'District detection timed out. Select your district below.',
            ),
          );

      if (!mounted) return;

      final first = placemarks.isEmpty ? null : placemarks.first;

      if (first?.isoCountryCode != null &&
          first!.isoCountryCode!.toUpperCase() != 'LK') {
        throw StateError(
          'GPS location is outside Sri Lanka. You can browse a Sri Lankan district manually.',
        );
      }

      final labels = [
        first?.subAdministrativeArea,
        first?.administrativeArea,
        first?.locality,
        first?.subLocality,
        first?.name,
      ];

      final found = _districts
          .where(
            (district) => labels.any(
              (label) =>
                  label != null &&
                  _PlayGameScreenState._isDistrictLabel(label, district),
            ),
          )
          .firstOrNull;

      if (found == null) {
        throw StateError(
          'District could not be identified. Select a district manually.',
        );
      }

      if (!mounted) return;

      setState(() {
        _detectedDistrict = found;

        if (!_manualSelection) {
          _selectedDistrict = found;
        }

        _detectingDistrict = false;
        _districtError = null;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _detectingDistrict = false;

        _districtError = error is StateError
            ? error.message
            : 'Automatic district detection unavailable. Choose a district manually.';
      });
    }
  }

  Future<void> _drawGpsMarker() async {
    final map = _map;

    if (map == null || !_loaded || _drawing || _markerReady) {
      return;
    }

    _drawing = true;

    try {
      final circles = await map.annotations.createCircleAnnotationManager();

      if (!mounted) return;

      await circles.create(
        mapbox.CircleAnnotationOptions(
          geometry: _gpsPoint,
          circleRadius: 19,
          circleColor: const Color(0xFFB8DCFF).toARGB32(),
          circleOpacity: 0.45,
          circleStrokeColor: const Color(0xFF438CD5).toARGB32(),
          circleStrokeWidth: 1.3,
        ),
      );

      if (!mounted) return;

      await circles.create(
        mapbox.CircleAnnotationOptions(
          geometry: _gpsPoint,
          circleRadius: 8,
          circleColor: const Color(0xFF087BFF).toARGB32(),
          circleStrokeColor: Colors.white.toARGB32(),
          circleStrokeWidth: 2.8,
        ),
      );

      if (!mounted) return;

      setState(() {
        _markerReady = true;
        _mapError = null;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _mapError = 'Could not display the GPS marker.';
      });
    } finally {
      _drawing = false;
    }
  }

  Future<void> _focusCurrentLocation() async {
    final map = _map;

    if (map == null || !_loaded) return;

    try {
      await map.setCamera(mapbox.CameraOptions(center: _gpsPoint, zoom: 13));
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _mapError = 'Could not focus the current location.';
      });
    }
  }

  Future<void> _showSriLanka() async {
    final map = _map;

    if (map == null || !_loaded) return;

    try {
      await map.setCamera(
        mapbox.CameraOptions(
          center: mapbox.Point(coordinates: mapbox.Position(80.7718, 7.8731)),
          zoom: 6.1,
        ),
      );
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _mapError = 'Could not change the map view.';
      });
    }
  }

  Widget _mapAction({
    required IconData icon,
    required String tooltip,
    required VoidCallback? onPressed,
  }) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        color: GameImperial.blue,
        icon: Icon(icon),
        style: IconButton.styleFrom(
          fixedSize: const Size(46, 46),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: GameImperial.sapphire),
          ),
        ),
      ),
    );
  }

  Widget _mapPanel() {
    return Container(
      height: 335,
      decoration: BoxDecoration(
        color: const Color(0xFFEAF3FF),
        borderRadius: GameImperial.radius,
        border: Border.all(color: GameImperial.sapphire),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (_configured)
            mapbox.MapWidget(
              styleUri: mapbox.MapboxStyles.MAPBOX_STREETS,
              viewport: mapbox.CameraViewportState(
                center: mapbox.Point(
                  coordinates: mapbox.Position(80.7718, 7.8731),
                ),
                zoom: 6.1,
              ),
              onMapCreated: (map) {
                _map = map;
                _drawGpsMarker();
              },
              onMapLoadedListener: (_) {
                if (!mounted) return;

                setState(() {
                  _loaded = true;
                });

                _drawGpsMarker();
              },
              onMapLoadErrorListener: (_) {
                if (!mounted || _loaded) return;

                setState(() {
                  _mapError =
                      'Map could not load. You can '
                      'still choose a district below.';
                });
              },
            ),

          if (!_loaded && _mapError == null)
            const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(color: GameImperial.blue),
                  SizedBox(height: 13),
                  Text(
                    'Loading Sri Lanka map...',
                    style: TextStyle(
                      color: GameImperial.blue,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),

          if (_mapError case final error?)
            Center(
              child: Container(
                margin: const EdgeInsets.all(22),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  error,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: GameImperial.navy, height: 1.5),
                ),
              ),
            ),

          Positioned(
            right: 10,
            top: 12,
            child: Column(
              children: [
                _mapAction(
                  icon: Icons.public_rounded,
                  tooltip: 'Show Sri Lanka',
                  onPressed: _loaded ? _showSriLanka : null,
                ),
                const SizedBox(height: 9),
                _mapAction(
                  icon: Icons.my_location_rounded,
                  tooltip: 'Focus my GPS location',
                  onPressed: _loaded ? _focusCurrentLocation : null,
                ),
              ],
            ),
          ),

          Positioned(
            left: 10,
            top: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(11),
                boxShadow: const [
                  BoxShadow(color: Color(0x2006469C), blurRadius: 9),
                ],
              ),
              child: const Text(
                'SRI LANKA',
                style: TextStyle(
                  color: GameImperial.blue,
                  fontWeight: FontWeight.w900,
                  fontSize: 11,
                  letterSpacing: 1.1,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _locationStatus() {
    return GameImperialCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Row(
            children: [
              GameImperialMotion(
                builder: (animation) => AnimatedBuilder(
                  animation: animation,
                  builder: (context, child) => Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFFEAF3FF),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(
                            0xFF438CD5,
                          ).withValues(alpha: 0.08 + animation.value * 0.18),
                          blurRadius: 8,
                          spreadRadius: animation.value * 5,
                        ),
                      ],
                    ),
                    child: child,
                  ),
                  child: const Icon(
                    Icons.my_location_rounded,
                    color: GameImperial.blue,
                    size: 26,
                  ),
                ),
              ),

              const SizedBox(width: 14),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'GPS LOCATION RECEIVED',
                      style: TextStyle(
                        color: GameImperial.muted,
                        fontSize: 10,
                        letterSpacing: 1.0,
                        fontWeight: FontWeight.w900,
                      ),
                    ),

                    const SizedBox(height: 5),

                    Text(
                      _detectedDistrict ??
                          (_detectingDistrict
                              ? 'Finding district...'
                              : 'Select your district'),
                      style: const TextStyle(
                        color: GameImperial.navy,
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                      ),
                    ),

                    const SizedBox(height: 4),

                    Text(
                      '${widget.latitude.toStringAsFixed(5)}, '
                      '${widget.longitude.toStringAsFixed(5)}',
                      style: const TextStyle(
                        color: GameImperial.muted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),

              if (_detectingDistrict)
                const SizedBox.square(
                  dimension: 23,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: GameImperial.blue,
                  ),
                )
              else if (_detectedDistrict != null)
                const Icon(
                  Icons.check_circle_outline,
                  color: Color(0xFF18764B),
                  size: 25,
                ),
            ],
          ),

          if (_districtError case final error?) ...[
            Text(
              error,
              style: const TextStyle(
                color: GameImperial.muted,
                fontSize: 12,
                height: 1.5,
              ),
            ),

            OutlinedButton.icon(
              onPressed: _detectingDistrict ? null : _resolveDistrict,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Retry district detection'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _districtSelector() {
    return GameImperialCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          const Text(
            'SELECT ADVENTURE DISTRICT',
            style: TextStyle(
              color: GameImperial.blue,
              fontSize: 11,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.1,
            ),
          ),

          DropdownButtonFormField<String>(
            key: ValueKey(_selectedDistrict),
            initialValue: _selectedDistrict,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'District',
              prefixIcon: Icon(Icons.location_on_outlined),
            ),
            items: [
              for (final district in _districts)
                DropdownMenuItem<String>(
                  value: district,
                  child: Text(district),
                ),
            ],
            onChanged: (value) {
              if (value == null) return;

              setState(() {
                _manualSelection = true;
                _selectedDistrict = value;
              });
            },
          ),

          Text(
            _selectedDistrict == null
                ? 'Choose a district to explore approved games.'
                : _selectedDistrict == _detectedDistrict
                ? 'Explore approved games near your detected district.'
                : 'Explore approved games in $_selectedDistrict.',
            style: const TextStyle(
              color: GameImperial.muted,
              fontSize: 12,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: GameImperialPage(
        children: [
          const GameImperialHeader(
            title: 'Discover Nearby Games',
            subtitle: 'Choose your real-world adventure district.',
            compact: true,
          ),

          _mapPanel(),

          _locationStatus(),

          _districtSelector(),

          GameImperialButton(
            label: _selectedDistrict == null
                ? 'Select a district to continue'
                : 'Explore games in $_selectedDistrict',
            onPressed: _selectedDistrict == null
                ? null
                : () => Navigator.of(context).pop(_selectedDistrict),
            icon: const Icon(Icons.explore_outlined),
          ),

          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text(
              'Cancel',
              style: TextStyle(
                color: GameImperial.blue,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
