import 'package:wayhunter_mobile/app/router/app_routes.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/traveller_inline_search.dart';
import 'package:wayhunter_mobile/features/traveller/planning/domain/traveller_place.dart';
import 'package:wayhunter_mobile/features/traveller/planning/data/traveller_discovery_api.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/traveller_weather_overlay.dart';
import 'package:wayhunter_mobile/core/services/device_interfaces.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_royal_gold.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' as mapbox;
import 'package:wayhunter_mobile/app/bootstrap/foundation_services.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_controls.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_page.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_states.dart';
import 'package:wayhunter_mobile/features/auth/presentation/auth_visuals.dart';
import 'package:wayhunter_mobile/features/traveller/active_trip/data/trip_sessions_api.dart';
import 'package:wayhunter_mobile/features/traveller/active_trip/domain/trip_session.dart';
import 'package:wayhunter_mobile/features/traveller/active_trip/presentation/active_trip_screen.dart';
import 'package:wayhunter_mobile/features/traveller/planning/data/trip_plans_api.dart';
import 'package:wayhunter_mobile/features/traveller/planning/domain/trip_plan.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/trip_editor.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/mapbox_route_renderer.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/trip_plan_widgets.dart';
import 'package:wayhunter_mobile/shared/domain/models/navigation_refs.dart';

class TravellerHome extends StatefulWidget {
  const TravellerHome({super.key});

  @override
  State<TravellerHome> createState() => _TravellerHomeState();
}

class _TravellerHomeState extends State<TravellerHome> {
  late final bool _configured = configureMapboxAccessToken();

  mapbox.MapboxMap? _map;

  bool _loading = true;
  bool _locating = false;
  bool _locationEnabled = false;
  bool _changingStyle = false;

  bool _inlineSearchOpen = false;
  bool _searchSelecting = false;

  TravellerPlace? _selectedPlace;

  mapbox.PointAnnotationManager? _searchMarkers;

  bool _weatherOpen = false;
  bool _weatherBusy = false;
  String? _weatherError;
  DetailedCurrentWeather? _weatherData;
  TravellerDiscoveryApi? _weatherApi;
  int _weatherRequest = 0;
  TravellerCoordinates? _weatherTarget;
  final _weatherCache =
      <
        TravellerCoordinates,
        ({DetailedCurrentWeather data, DateTime fetchedAt})
      >{};
  WeatherForecast? _weatherForecast;

  bool _nearbyOpen = false;
  bool _nearbyBusy = false;
  NearbyCategory? _nearbyCategory;
  String? _nearbyError;
  bool _nearbyEmpty = false;
  int _nearbyCount = 0;

  mapbox.PointAnnotationManager? _nearbyMarkers;
  mapbox.Cancelable? _nearbyTapEvents;

  TravellerDiscoveryApi? _nearbyApi;

  final Map<String, TravellerPlace> _nearbyPlaces = {};

  double _mapBearing = 0;

  String? _error;

  int _attempt = 0;

  String _style = mapbox.MapboxStyles.MAPBOX_STREETS;

  bool get _ready => _configured && _map != null && !_loading && _error == null;

  void _message(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          backgroundColor: AuthBlue.navy,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      );
  }

  void _retry() {
    _searchMarkers = null;
    _selectedPlace = null;
    _inlineSearchOpen = false;
    _closeWeather();
    _nearbyTapEvents?.cancel();
    _nearbyTapEvents = null;
    _nearbyMarkers = null;
    _nearbyPlaces.clear();
    _nearbyApi = null;
    _nearbyOpen = false;
    _nearbyCategory = null;
    _nearbyError = null;
    _nearbyEmpty = false;
    _nearbyCount = 0;
    setState(() {
      _attempt++;
      _map = null;
      _loading = true;
      _error = null;
      _locationEnabled = false;
    });
  }

  Future<void> _enableLocation(mapbox.MapboxMap map) async {
    await map.location.updateSettings(
      mapbox.LocationComponentSettings(
        enabled: true,
        pulsingEnabled: !MediaQuery.of(context).disableAnimations,
        pulsingColor: 0xFF168CF3,
        showAccuracyRing: true,
        accuracyRingColor: 0x33168CF3,
        accuracyRingBorderColor: 0x88168CF3,
      ),
    );
  }

  Future<void> _currentLocation() async {
    final map = _map;

    if (!_ready || map == null || _locating || _nearbyBusy) return;

    final services = context
        .dependOnInheritedWidgetOfExactType<FoundationServices>();

    if (services == null) {
      _message('Device location service is unavailable.');
      return;
    }

    final reduceMotion = MediaQuery.of(context).disableAnimations;

    setState(() => _locating = true);

    try {
      var permission = await services.permissions.check(
        DevicePermission.location,
      );

      if (!mounted) return;

      if (permission == DevicePermissionStatus.denied) {
        permission = await services.permissions.request(
          DevicePermission.location,
        );
      }

      if (!mounted) return;

      if (permission != DevicePermissionStatus.granted) {
        await map.location.updateSettings(
          mapbox.LocationComponentSettings(enabled: false),
        );

        if (!mounted) return;

        setState(() => _locationEnabled = false);

        _message(
          permission == DevicePermissionStatus.permanentlyDenied
              ? 'Allow Location for Wayhunter in Android Settings.'
              : 'Location permission is not available.',
        );

        return;
      }

      final sample = await services.location.read();

      if (!mounted || !identical(map, _map)) return;

      if (!sample.latitude.isFinite ||
          !sample.longitude.isFinite ||
          sample.latitude.abs() > 90 ||
          sample.longitude.abs() > 180) {
        _message('Could not get a valid GPS location.');
        return;
      }

      await _enableLocation(map);

      if (!mounted || !identical(map, _map)) return;

      setState(() => _locationEnabled = true);

      final camera = mapbox.CameraOptions(
        center: mapbox.Point(
          coordinates: mapbox.Position(sample.longitude, sample.latitude),
        ),
        zoom: 16,
        bearing: 0,
        pitch: 0,
      );

      if (reduceMotion) {
        await map.setCamera(camera);
      } else {
        await map.flyTo(camera, mapbox.MapAnimationOptions(duration: 1100));
      }

      if (mounted) {
        _message(
          'Current location found. Accuracy: '
          '${sample.accuracyMeters.round()} m',
        );
      }
    } on LocationReadException catch (error) {
      _message(switch (error.reason) {
        LocationFailure.serviceDisabled => 'Turn on GPS in Android Settings.',
        LocationFailure.permissionDenied => 'Location permission denied.',
        LocationFailure.timedOut => 'Location timed out. Try again.',
        LocationFailure.unavailable => 'Current location is unavailable.',
      });
    } catch (_) {
      _message('Could not get your location. Try again.');
    } finally {
      if (mounted) {
        setState(() => _locating = false);
      }
    }
  }

  Future<void> _resetCompass() async {
    final map = _map;

    if (!_ready || map == null) return;

    final reduceMotion = MediaQuery.of(context).disableAnimations;

    try {
      final camera = mapbox.CameraOptions(bearing: 0, pitch: 0);

      if (reduceMotion) {
        await map.setCamera(camera);
      } else {
        await map.flyTo(camera, mapbox.MapAnimationOptions(duration: 650));
      }
    } catch (_) {
      _message('Could not reset map direction.');
    }
  }

  void _searchPlaces() {
    if (!_ready || _searchSelecting || _changingStyle) {
      return;
    }

    setState(() {
      _inlineSearchOpen = true;
    });
  }

  void _closeInlineSearch() {
    if (!mounted || _searchSelecting) return;

    FocusScope.of(context).unfocus();

    setState(() {
      _inlineSearchOpen = false;
    });
  }

  Future<void> _clearSelectedPlace() async {
    if (_searchSelecting) return;

    try {
      await _searchMarkers?.deleteAll();

      if (mounted) {
        setState(() => _selectedPlace = null);
      }
    } catch (_) {
      if (mounted) {
        _message('Could not clear the location marker.');
      }
    }
  }

  Future<void> _selectSearchPlace(TravellerPlace place) async {
    final map = _map;

    if (!_ready || map == null || _searchSelecting) {
      throw StateError('Map unavailable.');
    }

    final services = FoundationServices.of(context);
    final owner = services.session.state;

    final latitude = place.latitude.toDouble();
    final longitude = place.longitude.toDouble();

    if (!latitude.isFinite ||
        !longitude.isFinite ||
        latitude.abs() > 90 ||
        longitude.abs() > 180) {
      throw const ApiException(ApiError.invalidResponse);
    }

    final reduceMotion = MediaQuery.of(context).disableAnimations;

    bool active() =>
        mounted &&
        identical(map, _map) &&
        identical(owner, services.session.state) &&
        !services.session.currentSessionRejected;

    if (!active()) {
      throw const ApiException(ApiError.unauthorized);
    }

    setState(() {
      _searchSelecting = true;
    });

    FocusScope.of(context).unfocus();

    try {
      final manager = _searchMarkers ??= await map.annotations
          .createPointAnnotationManager();

      if (!active()) {
        throw StateError('Map or session changed.');
      }

      await manager.deleteAll();

      if (!active()) {
        throw StateError('Map or session changed.');
      }

      await manager.create(
        mapbox.PointAnnotationOptions(
          geometry: mapbox.Point(
            coordinates: mapbox.Position(longitude, latitude),
          ),
          textField: '\u25CF\n${place.name}',
          textSize: 17,
          textColor: 0xFF06469C,
          textHaloColor: 0xFFFFE5A0,
          textHaloWidth: 2,
        ),
      );

      if (!active()) {
        await manager.deleteAll();
        throw StateError('Map or session changed.');
      }

      final camera = mapbox.CameraOptions(
        center: mapbox.Point(coordinates: mapbox.Position(longitude, latitude)),
        zoom: 16,
        bearing: 0,
        pitch: 0,
      );

      if (reduceMotion) {
        await map.setCamera(camera);
      } else {
        await map.flyTo(camera, mapbox.MapAnimationOptions(duration: 1100));
      }

      if (!active()) {
        await manager.deleteAll();
        throw StateError('Map or session changed.');
      }

      setState(() {
        _selectedPlace = place;
        _inlineSearchOpen = false;
      });
    } catch (_) {
      try {
        await _searchMarkers?.deleteAll();
      } catch (_) {
        // Annotation layer may have changed.
      }

      if (mounted) {
        setState(() => _selectedPlace = null);
      }

      rethrow;
    } finally {
      if (mounted) {
        setState(() => _searchSelecting = false);
      }
    }
  }

  Widget _selectedPlaceCard() {
    final place = _selectedPlace;

    if (place == null) {
      return const SizedBox.shrink();
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 7, 4, 7),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AuthBlue.gold),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33102B53),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: const Color(0xFFEAF5FF),
              borderRadius: BorderRadius.circular(11),
            ),
            child: const Icon(
              Icons.location_on_rounded,
              color: AuthBlue.blue,
              size: 24,
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  place.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AuthBlue.navy,
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${place.latitude.toStringAsFixed(5)}, '
                  '${place.longitude.toStringAsFixed(5)}',
                  style: const TextStyle(
                    color: Color(0xFF64748B),
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Clear selected location',
            onPressed: _clearSelectedPlace,
            icon: const Icon(
              Icons.close_rounded,
              size: 18,
              color: AuthBlue.navy,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _chooseMapStyle() async {
    final map = _map;

    if (!_ready || map == null || _changingStyle) return;

    final selected = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Explore your way',
                style: TextStyle(
                  color: AuthBlue.navy,
                  fontSize: 23,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 5),
              const Text(
                'Choose your preferred map style.',
                style: TextStyle(color: Color(0xFF64748B)),
              ),
              const SizedBox(height: 16),

              for (final (title, subtitle, icon, uri) in [
                (
                  'Street Map',
                  'Roads and city navigation',
                  Icons.map_outlined,
                  mapbox.MapboxStyles.MAPBOX_STREETS,
                ),
                (
                  'Satellite',
                  'Real-world aerial imagery',
                  Icons.satellite_alt_outlined,
                  mapbox.MapboxStyles.SATELLITE_STREETS,
                ),
                (
                  'Outdoors',
                  'Nature and outdoor adventures',
                  Icons.terrain_rounded,
                  mapbox.MapboxStyles.OUTDOORS,
                ),
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: 9),
                  child: ListTile(
                    tileColor: const Color(0xFFF1F8FF),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(
                        color: _style == uri
                            ? AuthBlue.gold
                            : const Color(0xFFD1E3F2),
                      ),
                    ),
                    leading: Icon(icon, color: AuthBlue.blue),
                    title: Text(
                      title,
                      style: const TextStyle(
                        color: AuthBlue.navy,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    subtitle: Text(subtitle),
                    trailing: _style == uri
                        ? const Icon(
                            Icons.check_circle_rounded,
                            color: AuthBlue.darkGold,
                          )
                        : const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(sheetContext).pop(uri),
                  ),
                ),
            ],
          ),
        ),
      ),
    );

    if (!mounted ||
        selected == null ||
        selected == _style ||
        !identical(map, _map)) {
      return;
    }

    setState(() => _changingStyle = true);

    try {
      await map.loadStyleURI(selected);

      if (mounted) {
        setState(() => _style = selected);
      }
    } catch (_) {
      _message('Could not change map style.');
    } finally {
      if (mounted) {
        setState(() => _changingStyle = false);
      }
    }
  }

  Future<void> _restoreLocationPuck() async {
    final map = _map;

    if (!mounted || map == null || !_locationEnabled) {
      return;
    }

    final services = context
        .dependOnInheritedWidgetOfExactType<FoundationServices>();

    try {
      final permission = await services?.permissions.check(
        DevicePermission.location,
      );

      if (!mounted || !identical(map, _map)) return;

      if (permission == DevicePermissionStatus.granted) {
        await _enableLocation(map);
      } else {
        await map.location.updateSettings(
          mapbox.LocationComponentSettings(enabled: false),
        );

        if (mounted) {
          setState(() => _locationEnabled = false);
        }
      }
    } catch (_) {
      // Preserve normal map access if the location layer fails.
    }
  }

  IconData _nearbyIcon(NearbyCategory category) {
    return switch (category) {
      NearbyCategory.food => Icons.restaurant_rounded,
      NearbyCategory.hospital => Icons.local_hospital_rounded,
      NearbyCategory.fuel => Icons.local_gas_station_rounded,
      NearbyCategory.police => Icons.local_police_rounded,
      NearbyCategory.atm => Icons.local_atm_rounded,
      NearbyCategory.attraction => Icons.landscape_rounded,
    };
  }

  Color _nearbyColor(NearbyCategory category) {
    return switch (category) {
      NearbyCategory.food => const Color(0xFFD97706),
      NearbyCategory.hospital => const Color(0xFFDC2626),
      NearbyCategory.fuel => const Color(0xFF2563EB),
      NearbyCategory.police => const Color(0xFF174777),
      NearbyCategory.atm => const Color(0xFF15803D),
      NearbyCategory.attraction => const Color(0xFF946B13),
    };
  }

  Future<void> _clearNearbyMarkers() async {
    _nearbyPlaces.clear();

    try {
      await _nearbyMarkers?.deleteAll();
    } catch (_) {
      // The old map may already have been replaced.
    }
  }

  Future<void> _closeNearby() async {
    if (_nearbyBusy) return;

    setState(() {
      _nearbyOpen = false;
      _nearbyCategory = null;
      _nearbyError = null;
      _nearbyEmpty = false;
      _nearbyCount = 0;
      _nearbyApi = null;
    });

    await _clearNearbyMarkers();
  }

  Future<void> _toggleNearby() async {
    if (_nearbyBusy) return;
    if (_weatherOpen) _closeWeather();

    if (_nearbyOpen) {
      await _closeNearby();
      return;
    }

    setState(() {
      _nearbyOpen = true;
      _nearbyError = null;
      _nearbyEmpty = false;
    });
  }

  Future<void> _findNearby(NearbyCategory category) async {
    final map = _map;

    if (!_ready || map == null || _nearbyBusy || _locating || _changingStyle) {
      return;
    }

    final services = context
        .dependOnInheritedWidgetOfExactType<FoundationServices>();

    if (services == null) {
      _message('Nearby Places service is unavailable.');
      return;
    }

    final api = TravellerDiscoveryApi(services.api, services.session);

    if (!api.isCurrent) {
      _message('Please sign in again.');
      return;
    }

    _nearbyApi = api;

    bool active() =>
        mounted &&
        identical(map, _map) &&
        _nearbyOpen &&
        identical(api, _nearbyApi) &&
        api.isCurrent;

    setState(() {
      _nearbyCategory = category;
      _nearbyBusy = true;
      _nearbyError = null;
      _nearbyEmpty = false;
      _nearbyCount = 0;
    });

    try {
      await _clearNearbyMarkers();

      if (!active()) return;

      var permission = await services.permissions.check(
        DevicePermission.location,
      );

      if (!active()) return;

      if (permission == DevicePermissionStatus.denied) {
        permission = await services.permissions.request(
          DevicePermission.location,
        );
      }

      if (!active()) return;

      if (permission != DevicePermissionStatus.granted) {
        setState(() {
          _nearbyError = 'Allow location permission to find nearby places.';
        });
        return;
      }

      final sample = await services.location.read();

      if (!active()) return;

      if (!sample.latitude.isFinite ||
          !sample.longitude.isFinite ||
          sample.latitude.abs() > 90 ||
          sample.longitude.abs() > 180) {
        setState(() {
          _nearbyError = 'Could not get a valid location.';
        });
        return;
      }

      await _enableLocation(map);

      if (!active()) return;

      setState(() => _locationEnabled = true);

      await map.setCamera(
        mapbox.CameraOptions(
          center: mapbox.Point(
            coordinates: mapbox.Position(sample.longitude, sample.latitude),
          ),
          zoom: 14,
        ),
      );

      if (!active()) return;

      final results = await api.nearby((
        latitude: sample.latitude,
        longitude: sample.longitude,
      ), category);

      if (!active()) return;

      final places = results.places
          .where((place) {
            return place.latitude.isFinite &&
                place.longitude.isFinite &&
                place.latitude.abs() <= 90 &&
                place.longitude.abs() <= 180;
          })
          .toList(growable: false);

      if (places.isEmpty) {
        setState(() {
          _nearbyCount = 0;
          _nearbyEmpty = true;
        });
        return;
      }

      final manager = _nearbyMarkers ??= await map.annotations
          .createPointAnnotationManager();

      if (!active()) return;

      _nearbyTapEvents ??= manager.tapEvents(
        onTap: (annotation) {
          final place = _nearbyPlaces[annotation.id];

          if (mounted &&
              _nearbyOpen &&
              !_nearbyBusy &&
              _nearbyApi?.isCurrent == true &&
              place != null) {
            _showNearbyPlace(place);
          }
        },
      );

      final created = await manager.createMulti([
        for (final (index, place) in places.indexed)
          mapbox.PointAnnotationOptions(
            geometry: mapbox.Point(
              coordinates: mapbox.Position(
                place.longitude.toDouble(),
                place.latitude.toDouble(),
              ),
            ),
            textField: '${index + 1}. ${place.name}',
            textSize: 13,
            textColor: _nearbyColor(category).toARGB32(),
            textHaloColor: Colors.white.toARGB32(),
            textHaloWidth: 2,
          ),
      ]);

      if (!active()) {
        await manager.deleteAll();
        return;
      }

      for (var i = 0; i < created.length; i++) {
        final annotation = created[i];

        if (annotation != null && i < places.length) {
          _nearbyPlaces[annotation.id] = places[i];
        }
      }

      setState(() {
        _nearbyCount = _nearbyPlaces.length;
        if (_nearbyCount == 0) {
          _nearbyError = 'Could not display nearby markers.';
        }
      });
    } on LocationReadException catch (error) {
      if (!mounted) return;

      setState(() {
        _nearbyError = switch (error.reason) {
          LocationFailure.serviceDisabled => 'Turn on GPS and try again.',
          LocationFailure.permissionDenied => 'Location permission denied.',
          LocationFailure.timedOut => 'Location timed out. Try again.',
          LocationFailure.unavailable => 'Current location is unavailable.',
        };
      });
    } on ApiException catch (error) {
      debugPrint("[NEARBY API] kind=${error.kind}, status=${error.statusCode}");
      if (!mounted) return;

      setState(() {
        _nearbyError = error.statusCode == 429
            ? 'Nearby service is busy. Please try later.'
            : error.statusCode == 504
            ? 'Nearby search timed out. Please try later.'
            : switch (error.kind) {
                ApiError.unauthorized => 'Session expired. Sign in again.',
                ApiError.forbidden => 'Nearby Places access denied.',
                ApiError.network ||
                ApiError.timeout => 'Check your internet connection.',
                ApiError.unavailable =>
                  'Nearby Places provider is unavailable.',
                ApiError.notFound =>
                  'Nearby Places service is unavailable on the backend.',
                _ => 'Could not load nearby places. Try again.',
              };
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _nearbyError = 'Could not display nearby places.';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _nearbyBusy = false);
      }
    }
  }

  Future<void> _showNearbyPlace(TravellerPlace place) async {
    final category = _nearbyCategory;

    if (category == null || _nearbyApi?.isCurrent != true) {
      return;
    }

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: _nearbyColor(category).withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(
                      _nearbyIcon(category),
                      color: _nearbyColor(category),
                      size: 29,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          place.name,
                          style: const TextStyle(
                            color: AuthBlue.navy,
                            fontSize: 21,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Text(
                          category.label,
                          style: const TextStyle(color: Color(0xFF64748B)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Divider(),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(
                  Icons.location_on_outlined,
                  color: AuthBlue.blue,
                ),
                title: const Text('Location'),
                subtitle: Text(
                  '${place.latitude.toStringAsFixed(5)}, '
                  '${place.longitude.toStringAsFixed(5)}',
                ),
              ),
              if (place.distanceMeters case final distance?)
                Text(
                  'About ${distance.round()} m away',
                  style: const TextStyle(color: AuthBlue.blue),
                ),
              if (place.address case final address?)
                if (address.trim().isNotEmpty)
                  Text(
                    address,
                    style: const TextStyle(color: Color(0xFF64748B)),
                  ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.public, color: AuthBlue.blue),
                title: const Text('Information provider'),
                subtitle: Text(
                  '${place.provider} · © OpenStreetMap contributors',
                ),
              ),
              const Text(
                'External place suggestion. Not Hunter verified.',
                style: TextStyle(color: Color(0xFF64748B), fontSize: 12),
              ),
              const SizedBox(height: 16),
              _TravellerImperialButton(
                child: FilledButton.icon(
                  style: authPrimaryStyle(),
                  icon: const Icon(Icons.my_location),
                  label: const Text('View on map'),
                  onPressed: () async {
                    Navigator.of(sheetContext).pop();

                    final map = _map;

                    if (!mounted ||
                        map == null ||
                        _nearbyApi?.isCurrent != true) {
                      return;
                    }

                    try {
                      await map.setCamera(
                        mapbox.CameraOptions(
                          center: mapbox.Point(
                            coordinates: mapbox.Position(
                              place.longitude.toDouble(),
                              place.latitude.toDouble(),
                            ),
                          ),
                          zoom: 17,
                        ),
                      );
                    } catch (_) {
                      _message('Could not move to this place.');
                    }
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _closeWeather() {
    _weatherRequest++;
    _weatherTarget = null;
    _weatherCache.clear();
    setState(() {
      _weatherOpen = false;
      _weatherBusy = false;
      _weatherError = null;
      _weatherData = null;
      _weatherForecast = null;
      _weatherApi = null;
    });
  }

  Future<void> _toggleWeather() async {
    if (_weatherOpen) {
      _closeWeather();
      return;
    }
    if (!_ready || _nearbyBusy || _locating || _changingStyle) return;
    if (_nearbyOpen) await _closeNearby();
    if (!mounted || !_ready) return;
    setState(() {
      _weatherOpen = true;
      _weatherBusy = true;
      _weatherError = null;
      _weatherData = null;
      _weatherForecast = null;
    });
    await _loadWeather();
  }

  Future<void> _loadWeather() async {
    final map = _map;
    if (!_weatherOpen || !_ready || map == null) return;
    final request = ++_weatherRequest;
    setState(() {
      _weatherBusy = true;
      _weatherData = null;
      _weatherForecast = null;
      _weatherError = null;
    });
    try {
      final services = context
          .getInheritedWidgetOfExactType<FoundationServices>();
      if (services == null) throw StateError('Location service unavailable');
      final sample = await services.location.read();
      if (!mounted ||
          !_weatherOpen ||
          request != _weatherRequest ||
          !identical(map, _map)) {
        return;
      }
      if (!sample.latitude.isFinite ||
          !sample.longitude.isFinite ||
          sample.latitude.abs() > 90 ||
          sample.longitude.abs() > 180) {
        setState(() {
          _weatherBusy = false;
          _weatherError = 'Invalid GPS location.';
        });
        return;
      }
      final point = (latitude: sample.latitude, longitude: sample.longitude);
      _weatherTarget = point;
      await _fetchMapWeather(point, request, force: true);
    } on LocationReadException catch (error) {
      if (!mounted || !_weatherOpen || request != _weatherRequest) return;
      setState(() {
        _weatherBusy = false;
        _weatherError = switch (error.reason) {
          LocationFailure.serviceDisabled => 'Turn on GPS and try again.',
          LocationFailure.permissionDenied =>
            'Allow location access for weather.',
          LocationFailure.timedOut => 'GPS timed out. Tap refresh.',
          LocationFailure.unavailable => 'Current location is unavailable.',
        };
      });
    } catch (_) {
      if (!mounted || !_weatherOpen || request != _weatherRequest) return;
      setState(() {
        _weatherBusy = false;
        _weatherError = 'Could not read current location.';
      });
    }
  }

  Future<void> _fetchMapWeather(
    TravellerCoordinates point,
    int request, {
    required bool force,
  }) async {
    final map = _map;
    bool active() =>
        mounted &&
        _weatherOpen &&
        request == _weatherRequest &&
        identical(map, _map);
    if (!active()) return;
    final services = context
        .getInheritedWidgetOfExactType<FoundationServices>();
    if (services == null) {
      setState(() {
        _weatherBusy = false;
        _weatherError = 'Weather service unavailable.';
      });
      return;
    }
    if (_weatherApi?.isCurrent == false) _weatherCache.clear();
    final api = TravellerDiscoveryApi(services.api, services.session);
    _weatherApi = api;
    if (!api.isCurrent) {
      setState(() {
        _weatherBusy = false;
        _weatherError = 'Please sign in again.';
      });
      return;
    }
    final cached = _weatherCache[point];
    if (!force &&
        cached != null &&
        DateTime.now().difference(cached.fetchedAt) <
            const Duration(minutes: 5)) {
      setState(() {
        _weatherData = cached.data;
        _weatherBusy = false;
        _weatherError = null;
      });
      return;
    }
    try {
      final result = await api.detailedWeather(point);
      if (!active()) return;
      if (!api.isCurrent) {
        _weatherCache.clear();
        setState(() => _weatherError = 'Session expired. Sign in again.');
        return;
      }
      if (!result.weather.isStale) {
        if (_weatherCache.length >= 32) {
          _weatherCache.remove(_weatherCache.keys.first);
        }
        _weatherCache[point] = (data: result, fetchedAt: DateTime.now());
      }
      debugPrint(
        '[MAP WEATHER] code=${result.details.weatherCode}, '
        'condition=${result.weather.observation.condition}, stale=${result.weather.isStale}',
      );
      setState(() {
        _weatherData = result;
        _weatherError = null;
      });
      try {
        final forecast = await api.forecast(point);
        if (active()) setState(() => _weatherForecast = forecast);
      } on ApiException {
        // Current weather remains usable when forecast is unavailable.
      }
    } on ApiException catch (error) {
      if (!active()) return;
      debugPrint(
        '[MAP WEATHER] kind=${error.kind}, status=${error.statusCode}',
      );
      setState(() {
        _weatherData = null;
        _weatherError = error.statusCode == 503
            ? 'Weather provider unavailable.'
            : error.statusCode == 429
            ? 'Weather request limit reached. Try later.'
            : switch (error.kind) {
                ApiError.unauthorized => 'Session expired. Sign in again.',
                ApiError.forbidden => 'Weather access denied.',
                ApiError.network ||
                ApiError.timeout => 'Check your internet connection.',
                _ => 'Could not load weather. Tap refresh.',
              };
      });
    } catch (_) {
      if (!active()) return;
      setState(() {
        _weatherData = null;
        _weatherError = 'Could not load weather.';
      });
    } finally {
      if (active()) setState(() => _weatherBusy = false);
    }
  }

  String _weatherModeLabel(DetailedCurrentWeather data) {
    final details = data.details;
    if (details.isThunderstorm) return 'Thunderstorm';
    if (details.isRainy) {
      return data.weather.isStale ? 'Last reported rain' : 'Live Rain';
    }
    if (details.isFog) return 'Foggy Weather';
    if (details.isSnowy) return 'Snowfall';
    if (details.isCloudy) {
      return details.isDay == false ? 'Cloudy Night' : 'Cloudy Sky';
    }
    if (details.isClear) {
      if (details.isDay == false) return 'Clear Night';
      if (details.isDay == true) return 'Sunny Weather';
      return 'Clear Sky';
    }
    return data.weather.observation.condition;
  }

  IconData _weatherModeIcon(WeatherDetails details) {
    if (details.isThunderstorm) return Icons.thunderstorm_rounded;
    if (details.isRainy) return Icons.water_drop_rounded;
    if (details.isFog) return Icons.blur_on_rounded;
    if (details.isSnowy) return Icons.ac_unit_rounded;
    if (details.isCloudy) return Icons.cloud_rounded;
    if (details.isClear && details.isDay == false) {
      return Icons.nightlight_round;
    }
    if (details.isClear && details.isDay == true) return Icons.wb_sunny_rounded;
    return Icons.cloud_outlined;
  }

  Widget _buildWeatherPanel() {
    final data = _weatherApi?.isCurrent == true ? _weatherData : null;
    final isStale = data?.weather.isStale == true;
    final isAvailable = data != null && !isStale;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.65,
      ),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AuthBlue.gold, width: 1.2),
        boxShadow: const [
          BoxShadow(
            color: Color(0x22102B53),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isAvailable
                        ? const Color(0xFF16A34A)
                        : AuthBlue.darkGold,
                  ),
                ),
                const SizedBox(width: 7),
                const Expanded(
                  child: Text(
                    'WEATHER MODE',
                    style: TextStyle(
                      color: AuthBlue.navy,
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1,
                    ),
                  ),
                ),
                if (!_weatherBusy)
                  InkWell(
                    onTap: _loadWeather,
                    borderRadius: BorderRadius.circular(16),
                    child: const Padding(
                      padding: EdgeInsets.all(4),
                      child: Icon(
                        Icons.refresh_rounded,
                        color: AuthBlue.blue,
                        size: 17,
                      ),
                    ),
                  ),
              ],
            ),
            if (_weatherBusy) ...[
              const SizedBox(height: 7),
              const LinearProgressIndicator(color: AuthBlue.gold, minHeight: 2),
              const SizedBox(height: 6),
              const Text(
                'Updating weather...',
                style: TextStyle(color: AuthBlue.blue, fontSize: 11),
              ),
            ] else if (_weatherError != null)
              Text(
                _weatherError!,
                style: const TextStyle(color: Color(0xFF9A3142), fontSize: 11),
              )
            else if (data != null) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(
                    _weatherModeIcon(data.details),
                    size: 27,
                    color: data.details.isClear && data.details.isDay == true
                        ? AuthBlue.darkGold
                        : AuthBlue.blue,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      _weatherModeLabel(data),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AuthBlue.blue,
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  Text(
                    '${data.weather.observation.temperatureCelsius.toStringAsFixed(1)}\u00B0C',
                    style: const TextStyle(
                      color: AuthBlue.navy,
                      fontSize: 19,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 7),
              Text(
                isStale
                    ? 'Cached GPS weather - animation paused'
                    : 'Current GPS location weather',
                style: const TextStyle(color: Color(0xFF64748B), fontSize: 13),
              ),
              const SizedBox(height: 3),
              if (_weatherTarget case final point?)
                Text(
                  '${point.latitude.toStringAsFixed(2)}, ${point.longitude.toStringAsFixed(2)}',
                  style: const TextStyle(
                    color: Color(0xFF64748B),
                    fontSize: 12,
                  ),
                ),
              const SizedBox(height: 3),
              Text(
                data.weather.provider == 'OpenMeteo'
                    ? 'Weather data: Open-Meteo.com'
                    : 'Weather data: ${data.weather.provider}',
                style: const TextStyle(color: Color(0xFF64748B), fontSize: 12),
              ),
              const SizedBox(height: 6),
              Text(
                'Rain: ${data.details.rainMillimeters?.toStringAsFixed(1) ?? 'unavailable'} mm · '
                'Wind: ${data.details.windSpeedKmh?.toStringAsFixed(1) ?? 'unavailable'} km/h',
                style: const TextStyle(color: AuthBlue.blue, fontSize: 14),
              ),
              if (_weatherForecast case final forecast?) ...[
                const SizedBox(height: 8),
                const Text(
                  'Upcoming forecast',
                  style: TextStyle(
                    color: AuthBlue.navy,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                for (final reading in forecast.forecasts.take(2))
                  Text(
                    '${reading.atUtc.toLocal().hour.toString().padLeft(2, '0')}:00 · '
                    '${reading.temperatureCelsius.toStringAsFixed(1)}°C · ${reading.condition}',
                    style: const TextStyle(
                      color: Color(0xFF64748B),
                      fontSize: 13,
                    ),
                  ),
              ],
            ] else
              const Text(
                'Weather data unavailable.',
                style: TextStyle(fontSize: 11),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildNearbyPanel() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.98),
        borderRadius: BorderRadius.circular(19),
        border: Border.all(color: AuthBlue.gold, width: 0.9),
        boxShadow: const [
          BoxShadow(
            color: Color(0x22102B53),
            blurRadius: 15,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Explore nearby',
                  style: TextStyle(
                    color: AuthBlue.navy,
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              InkWell(
                onTap: _nearbyBusy ? null : _closeNearby,
                borderRadius: BorderRadius.circular(20),
                child: const Padding(
                  padding: EdgeInsets.all(5),
                  child: Icon(
                    Icons.close_rounded,
                    size: 20,
                    color: AuthBlue.navy,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          for (var row = 0; row < 2; row++) ...[
            Row(
              children: [
                for (var col = 0; col < 3; col++) ...[
                  if (col != 0) const SizedBox(width: 6),
                  Expanded(
                    child: _nearbyCategoryButton(
                      NearbyCategory.values[row * 3 + col],
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 6),
          ],
          if (_nearbyBusy) ...[
            const LinearProgressIndicator(minHeight: 3, color: AuthBlue.gold),
            const SizedBox(height: 7),
            const Text(
              'Finding nearby places...',
              style: TextStyle(
                color: AuthBlue.blue,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ] else if (_nearbyError != null) ...[
            Text(
              _nearbyError!,
              style: const TextStyle(color: Color(0xFF9A3142), fontSize: 11),
            ),
            if (_nearbyCategory != null)
              TextButton(
                onPressed: () => _findNearby(_nearbyCategory!),
                child: const Text('Retry'),
              ),
          ] else if (_nearbyEmpty) ...[
            Text(
              'No ${_nearbyCategory!.label.toLowerCase()} mapped within 1 km.',
              style: const TextStyle(color: Color(0xFF64748B), fontSize: 11),
            ),
          ] else if (_nearbyCategory != null)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '$_nearbyCount places found within 1 km',
                  style: const TextStyle(
                    color: AuthBlue.blue,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(
                  height: 120,
                  child: ListView.builder(
                    itemCount: _nearbyPlaces.length,
                    itemBuilder: (context, index) {
                      final place = _nearbyPlaces.values.elementAt(index);
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          place.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          place.distanceMeters == null
                              ? place.provider
                              : 'About ${place.distanceMeters!.round()} m · ${place.provider}',
                        ),
                        onTap: () => _showNearbyPlace(place),
                      );
                    },
                  ),
                ),
                const Text(
                  '© OpenStreetMap contributors',
                  style: TextStyle(color: Color(0xFF64748B), fontSize: 10),
                ),
              ],
            )
          else
            const Text(
              'Select a category to explore within 1 km.',
              style: TextStyle(color: Color(0xFF64748B), fontSize: 11),
            ),
        ],
      ),
    );
  }

  Widget _nearbyCategoryButton(NearbyCategory category) {
    final selected = _nearbyCategory == category;
    final color = _nearbyColor(category);

    return Material(
      color: selected ? AuthBlue.blue : const Color(0xFFF0F7FF),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: _nearbyBusy || !_ready ? null : () => _findNearby(category),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: 59,
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? AuthBlue.gold : const Color(0xFFD1E3F2),
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                _nearbyIcon(category),
                color: selected ? AuthBlue.lightGold : color,
                size: 24,
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  category.label,
                  style: TextStyle(
                    color: selected ? Colors.white : AuthBlue.navy,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _weatherRequest++;
    _weatherCache.clear();
    _nearbyTapEvents?.cancel();
    _nearbyPlaces.clear();
    _nearbyApi = null;
    super.dispose();
  }

  Widget _buildMap() {
    return Stack(
      fit: StackFit.expand,
      children: [
        if (_configured)
          mapbox.MapWidget(
            key: ValueKey(_attempt),
            styleUri: _style,
            viewport: mapbox.CameraViewportState(
              center: mapbox.Point(
                coordinates: mapbox.Position(80.7718, 7.8731),
              ),
              zoom: 6.5,
            ),
            onCameraChangeListener: (event) {
              final bearing = event.cameraState.bearing;

              if (mounted &&
                  bearing.isFinite &&
                  (bearing - _mapBearing).abs() > 0.05) {
                setState(() => _mapBearing = bearing);
              }
            },
            onMapCreated: (map) {
              if (!mounted) return;

              setState(() => _map = map);
            },
            onMapLoadedListener: (_) {
              if (!mounted) return;

              setState(() {
                _loading = false;
                _error = null;
              });

              unawaited(_restoreLocationPuck());
              _searchMarkers = null;
            },
            onMapLoadErrorListener: (_) {
              if (!mounted) return;

              setState(() {
                _loading = false;
                _error = 'Mapbox could not load the map.';
              });
            },
          )
        else
          const ColoredBox(color: AuthBlue.mist),

        if (!_configured || _error != null)
          Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: AuthGlassCard(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.map_outlined,
                      color: AuthBlue.blue,
                      size: 38,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _configured ? _error! : 'Mapbox token is not configured.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AuthBlue.navy,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (_configured)
                      TextButton(onPressed: _retry, child: const Text('Retry')),
                  ],
                ),
              ),
            ),
          )
        else if (_loading)
          const Center(
            child: Card(
              color: Colors.white,
              child: Padding(
                padding: EdgeInsets.all(15),
                child: CircularProgressIndicator(color: AuthBlue.blue),
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return AuthBlueBackground(
      child: SafeArea(
        bottom: false,
        child: Stack(
          fit: StackFit.expand,
          children: [
            _buildMap(),
            if (_weatherOpen &&
                _weatherApi?.isCurrent == true &&
                _weatherData != null &&
                !_weatherData!.weather.isStale &&
                _ready)
              Positioned.fill(
                child: TravellerWeatherOverlay(details: _weatherData!.details),
              ),

            Positioned(
              top: 10,
              left: 12,
              right: 12,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _TravellerMapSearch(onTap: _searchPlaces),

                  const SizedBox(height: 10),

                  Row(
                    children: [
                      Expanded(
                        child: _TravellerShortcut(
                          label: 'Nearby Places',
                          icon: Icons.travel_explore,
                          onTap: _toggleNearby,
                        ),
                      ),

                      const SizedBox(width: 9),

                      Expanded(
                        child: _TravellerShortcut(
                          label: _weatherOpen ? 'Weather ON' : 'Weather',
                          selected: _weatherOpen,
                          icon: Icons.wb_sunny_outlined,
                          onTap: _toggleWeather,
                        ),
                      ),

                      const SizedBox(width: 54),
                    ],
                  ),
                ],
              ),
            ),

            if (_weatherOpen)
              Positioned(
                top: 122,
                left: 12,
                right: 66,
                child: _buildWeatherPanel(),
              ),
            if (_nearbyOpen)
              Positioned(
                top: 122,
                left: 12,
                right: 66,
                child: _buildNearbyPanel(),
              ),

            Positioned(
              top: 72,
              right: 12,
              child: Column(
                children: [
                  _DynamicTravellerCompass(
                    bearing: _mapBearing,
                    onPressed: _ready ? _resetCompass : null,
                  ),

                  const SizedBox(height: 10),

                  _TravellerMapButton(
                    icon: Icons.layers_outlined,
                    tooltip: 'Map layers',
                    onPressed: _ready && !_changingStyle && !_nearbyOpen
                        ? _chooseMapStyle
                        : null,
                  ),
                ],
              ),
            ),

            Positioned(
              right: 12,
              bottom: 198,
              child: _TravellerMapButton(
                icon: _locationEnabled
                    ? Icons.my_location
                    : Icons.location_searching,
                tooltip: 'Use current location',
                loading: _locating,
                highlighted: true,
                onPressed: _ready && !_locating ? _currentLocation : null,
              ),
            ),

            Positioned(
              left: 12,
              right: 12,
              bottom: 10,
              child: _AdventureTripPanel(
                onCreate: () =>
                    Navigator.of(context).pushNamed<void>(createTripRoute),
                onPlans: () =>
                    Navigator.of(context).pushNamed<void>(myTripPlansRoute),
              ),
            ),

            if (_selectedPlace != null &&
                !_inlineSearchOpen &&
                !_weatherOpen &&
                !_nearbyOpen)
              Positioned(
                top: 122,
                left: 12,
                right: 66,
                child: _selectedPlaceCard(),
              ),

            if (_inlineSearchOpen)
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _closeInlineSearch,
                  child: const ColoredBox(color: Color(0x33102343)),
                ),
              ),

            if (_inlineSearchOpen)
              Positioned(
                top: 10,
                left: 12,
                right: 12,
                bottom: 12,
                child: Align(
                  alignment: Alignment.topCenter,
                  child: TravellerInlineSearch(
                    onSelected: _selectSearchPlace,
                    onClose: _closeInlineSearch,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// =====================================================
// PREMIUM SEARCH BAR
// =====================================================

class _TravellerMapSearch extends StatelessWidget {
  const _TravellerMapSearch({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 4,
      shadowColor: const Color(0x40102343),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: ImperialDesign.sapphire, width: 1.2),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Row(
            children: [
              const Icon(
                Icons.search_rounded,
                color: ImperialDesign.blue,
                size: 26,
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Discover Sri Lanka',
                      style: TextStyle(
                        color: ImperialDesign.navy,
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Where do you want to explore?',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: Color(0xFF526B88), fontSize: 11),
                    ),
                  ],
                ),
              ),
              Container(
                width: 35,
                height: 35,
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF3FF),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.arrow_forward_rounded,
                  color: ImperialDesign.blue,
                  size: 19,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// =====================================================
// NEARBY PLACES AND WEATHER SHORTCUTS
// =====================================================

class _TravellerShortcut extends StatelessWidget {
  const _TravellerShortcut({
    required this.label,
    required this.icon,
    required this.onTap,
    this.selected = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final animate = ImperialDesign.motionEnabled(context);

    final button = Material(
      color: selected ? ImperialDesign.blue : Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 3,
      shadowColor: const Color(0x35102343),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(13),
        side: const BorderSide(color: ImperialDesign.sapphire, width: 1.1),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 11),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 20,
                color: selected
                    ? ImperialDesign.lightGold
                    : ImperialDesign.blue,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected ? Colors.white : ImperialDesign.navy,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return AnimatedScale(
      scale: 1,
      duration: animate ? const Duration(milliseconds: 180) : Duration.zero,
      child: Semantics(
        selected: selected,
        child: selected
            ? RoyalGoldEffect(
                mode: RoyalGoldMode.button,
                radius: 13,
                child: button,
              )
            : button,
      ),
    );
  }
}

// =====================================================
// FLOATING MAP CONTROL BUTTON
// =====================================================

class _TravellerMapButton extends StatelessWidget {
  const _TravellerMapButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.highlighted = false,
    this.loading = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool highlighted;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;

    return Material(
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: highlighted ? 5 : 3,
      shadowColor: const Color(0x40102343),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: enabled ? ImperialDesign.sapphire : const Color(0xFFC6D9ED),
          width: highlighted ? 1.4 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: highlighted ? 50 : 44,
        height: highlighted ? 50 : 44,
        child: IconButton(
          tooltip: tooltip,
          onPressed: enabled ? onPressed : null,
          icon: loading
              ? const ImperialLoadingIndicator(size: 23)
              : Icon(
                  icon,
                  color: enabled ? ImperialDesign.blue : Colors.grey,
                  size: highlighted ? 26 : 23,
                ),
        ),
      ),
    );
  }
}

// =====================================================
// ADVENTURE TRIP PLANNING PANEL
// =====================================================

class _AdventureTripPanel extends StatelessWidget {
  const _AdventureTripPanel({required this.onCreate, required this.onPlans});

  final VoidCallback onCreate;
  final VoidCallback onPlans;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        borderRadius: ImperialDesign.cardRadius,
        boxShadow: [
          BoxShadow(
            color: Color(0x40102343),
            blurRadius: 18,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: RoyalGoldEffect(
        mode: RoyalGoldMode.frame,
        child: Material(
          color: Colors.white,
          surfaceTintColor: Colors.transparent,
          borderRadius: ImperialDesign.cardRadius,
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: const Color(0xFFEAF3FF),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.explore_rounded,
                        size: 25,
                        color: ImperialDesign.blue,
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Your next adventure',
                            style: TextStyle(
                              color: ImperialDesign.navy,
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'Explore. Discover. Travel beyond.',
                            style: TextStyle(
                              color: Color(0xFF526B88),
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 11),
                Row(
                  children: [
                    Expanded(
                      flex: 7,
                      child: _AdventureCreateButton(onPressed: onCreate),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 4,
                      child: SizedBox(
                        height: 49,
                        child: OutlinedButton(
                          onPressed: onPlans,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: ImperialDesign.blue,
                            backgroundColor: const Color(0xFFEAF3FF),
                            minimumSize: const Size(0, 49),
                            padding: const EdgeInsets.symmetric(horizontal: 7),
                            side: const BorderSide(
                              color: ImperialDesign.sapphire,
                              width: 1.2,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.luggage_outlined, size: 19),
                                SizedBox(width: 5),
                                Text(
                                  'My Plans',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// =====================================================
// BLUE AND GOLD ANIMATED CREATE TRIP BUTTON
// =====================================================

class _AdventureCreateButton extends StatefulWidget {
  const _AdventureCreateButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  State<_AdventureCreateButton> createState() => _AdventureCreateButtonState();
}

class _AdventureCreateButtonState extends State<_AdventureCreateButton> {
  @override
  Widget build(BuildContext context) {
    return RoyalGoldEffect(
      mode: RoyalGoldMode.button,
      radius: 14,
      child: SizedBox(
        height: 49,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF081B40), Color(0xFF06469C), Color(0xFF082B70)],
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x3006469C),
                blurRadius: 10,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: FilledButton(
            onPressed: widget.onPressed,
            style: FilledButton.styleFrom(
              backgroundColor: Colors.transparent,
              foregroundColor: Colors.white,
              shadowColor: Colors.transparent,
              elevation: 0,
              minimumSize: const Size(0, 49),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              side: BorderSide.none,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.navigation_rounded,
                    color: ImperialDesign.lightGold,
                    size: 19,
                  ),
                  SizedBox(width: 7),
                  Text(
                    'Create New Trip',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class MyTripPlans extends StatefulWidget {
  const MyTripPlans({super.key, required this.api});
  final TripPlansApi api;

  @override
  State<MyTripPlans> createState() => _MyTripPlansState();
}

class _MyTripPlansState extends State<MyTripPlans> {
  late Future<List<TripPlan>> _plans = widget.api.list();

  void _load() {
    final plans = widget.api.list()..ignore();
    setState(() {
      _plans = plans;
    });
  }

  Future<void> _open(AppDestination destination) async {
    if (!widget.api.canShowPrivateData ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    await destination.open(context);
    if (mounted && widget.api.canShowPrivateData) _load();
  }

  @override
  Widget build(BuildContext context) =>
      TripAccountView(api: widget.api, builder: _read);

  Widget _read(BuildContext context) => AuthBlueBackground(
    child: Theme(
      data: Theme.of(context).copyWith(
        colorScheme: Theme.of(context).colorScheme.copyWith(
          primary: AuthBlue.blue,
          secondary: AuthBlue.blue,
        ),
      ),
      child: TripRead(
        future: _plans,
        onRetry: _load,
        content: (plans) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _PlanningTopBar(),
                const SizedBox(height: 12),
                const Text(
                  'My Plans',
                  style: TextStyle(
                    color: AuthBlue.navy,
                    fontSize: 29,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const Text(
                  'Your saved trips',
                  style: TextStyle(color: AuthBlue.navy, fontSize: 14),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: plans.isEmpty
                      ? const _NoTripPlans()
                      : ListView.separated(
                          itemCount: plans.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final plan = plans[index];
                            return _PremiumSavedTripCard(
                              plan: plan,
                              index: index,
                              onTap: () => _open(
                                AppDestination.tripPlan(TripPlanRef(plan.id)),
                              ),
                            );
                          },
                        ),
                ),
                _TravellerImperialButton(
                  child: FilledButton.icon(
                    onPressed: () =>
                        _open(const AppDestination(createTripRoute)),
                    icon: const Icon(Icons.add),
                    label: const Text('Create new trip'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AuthBlue.blue,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(52),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      textStyle: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _PlanningTopBar extends StatelessWidget {
  const _PlanningTopBar();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconButton(
          tooltip: 'Back',
          onPressed: Navigator.of(context).maybePop,
          icon: const Icon(Icons.arrow_back_rounded, color: AuthBlue.blue),
        ),
        Expanded(
          child: Image.asset(
            'assets/images/branding/wayhunter_logo.png',
            height: 80,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.high,
            semanticLabel: 'WAYHUNTER',
          ),
        ),
        const SizedBox(width: 48),
      ],
    );
  }
}

class _NoTripPlans extends StatelessWidget {
  const _NoTripPlans();

  @override
  Widget build(BuildContext context) => Center(
    child: AuthGlassCard(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: const [
          Icon(Icons.luggage_outlined, color: AuthBlue.blue, size: 34),
          SizedBox(height: 8),
          Text(
            'No saved trips',
            style: TextStyle(
              color: AuthBlue.navy,
              fontWeight: FontWeight.w800,
              fontSize: 18,
            ),
          ),
          Text(
            'Create a trip to start planning your stops.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AuthBlue.navy),
          ),
        ],
      ),
    ),
  );
}

class _RecoverTripSessionDialog extends StatefulWidget {
  const _RecoverTripSessionDialog({required this.onRecover});

  final Future<ActiveTripArgs> Function(String sessionId) onRecover;

  @override
  State<_RecoverTripSessionDialog> createState() =>
      _RecoverTripSessionDialogState();
}

class _RecoverTripSessionDialogState extends State<_RecoverTripSessionDialog> {
  final _controller = TextEditingController();
  String _errorMessage = '';
  bool _recovering = false;

  Future<void> _recover() async {
    final id = _controller.text.trim();
    if (id.isEmpty) {
      setState(() => _errorMessage = 'Enter the session ID.');
      return;
    }
    if (!isTripPlanId(id)) {
      setState(() => _errorMessage = 'Enter a valid session ID (UUID).');
      return;
    }
    setState(() {
      _recovering = true;
      _errorMessage = '';
    });
    try {
      final reference = await widget.onRecover(id);
      if (mounted) Navigator.of(context).pop(reference);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _recovering = false;
        _errorMessage = tripSessionError(error);
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Recover trip session'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Enter the session ID to verify this trip.'),
        const SizedBox(height: 12),
        TextFormField(
          controller: _controller,
          decoration: const InputDecoration(labelText: 'Session ID'),
          textInputAction: TextInputAction.done,
          onFieldSubmitted: (_) {
            if (!_recovering) setState(() => _errorMessage = '');
          },
        ),
        if (_errorMessage.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            _errorMessage,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
        if (_recovering) const LinearProgressIndicator(),
      ],
    ),
    actions: [
      TextButton(
        onPressed: _recovering ? null : () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      _TravellerImperialButton(
        child: FilledButton(
          onPressed: _recovering ? null : _recover,
          child: const Text('Check session'),
        ),
      ),
    ],
  );
}

class SavedTripDetails extends StatefulWidget {
  const SavedTripDetails({
    super.key,
    required this.api,
    required this.reference,
    required this.sessions,
  });

  final TripPlansApi api;
  final TripPlanRef reference;
  final TripSessionsApi sessions;

  @override
  State<SavedTripDetails> createState() => _SavedTripDetailsState();
}

class _SavedTripDetailsState extends State<SavedTripDetails> {
  late Future<TripPlan> _plan = _loadPlan();
  String? _error;
  bool _busy = false;
  bool _reloadRequired = false;
  bool _accessLost = false;
  bool _cancelBlocked = false;
  String? _startError;
  bool _recoveryUnavailable = false;
  int _discoveryRequest = 0;
  AsyncSnapshot<TripSession?> _discovery = const AsyncSnapshot.nothing();

  bool get _canInteract =>
      widget.api.canShowPrivateData &&
      ModalRoute.of(context)?.isCurrent == true;

  Future<void> _recoverManually() async {
    if (!_canInteract || _busy) return;
    final reference = await showDialog<ActiveTripArgs>(
      context: context,
      builder: (context) => _RecoverTripSessionDialog(
        onRecover: (id) async {
          final args = ActiveTripArgs(
            plan: widget.reference,
            session: TripSessionRef(id),
            useConfirmedRecovery: true,
          );
          await widget.sessions.recover(args);
          return args;
        },
      ),
    );
    if (reference != null && mounted && _canInteract) {
      await _showActiveTrip(reference);
    }
  }

  Future<TripPlan> _loadPlan() async {
    final sessions = widget.sessions;
    final reference = widget.reference;
    final request = ++_discoveryRequest;
    final plan = await widget.api.get(reference.id);
    var recoveryUnavailable = false;
    try {
      await sessions.loadRecovery(reference);
    } on ApiException {
      recoveryUnavailable = true;
    }
    if (mounted &&
        widget.api.canShowPrivateData &&
        request == _discoveryRequest) {
      _recoveryUnavailable = recoveryUnavailable;
      if (sessions.discoveryEnabled) unawaited(_checkCurrentSession());
    }
    return plan;
  }

  Future<void> _checkCurrentSession() async {
    final sessions = widget.sessions;
    final reference = widget.reference;
    final request = ++_discoveryRequest;
    final previous = sessions.known(reference);
    final pendingStart = sessions.hasPendingStart(reference);
    bool isCurrent() =>
        mounted &&
        widget.api.canShowPrivateData &&
        identical(sessions, widget.sessions) &&
        reference.id == widget.reference.id &&
        request == _discoveryRequest;
    setState(() {
      _discovery = const AsyncSnapshot.waiting();
      if (pendingStart) _startError = null;
    });
    try {
      final session = await sessions.discoverCurrent(reference);
      if (!isCurrent()) return;
      if (pendingStart && !_canInteract) {
        setState(() => _discovery = const AsyncSnapshot.nothing());
        return;
      }
      if (session != null &&
          pendingStart &&
          !_recoveryUnavailable &&
          sessions.hasPendingStart(reference)) {
        final recovered = await sessions.recover(session.reference);
        if (!isCurrent()) return;
        setState(() {
          _discovery = AsyncSnapshot.withData(ConnectionState.done, recovered);
        });
        await _showActiveTrip(
          ActiveTripArgs(
            plan: recovered.reference.plan,
            session: recovered.reference.session,
            useConfirmedRecovery: true,
          ),
        );
        return;
      }
      if (session == null && !pendingStart) {
        await sessions.clearKnownAfterDiscovery(reference, previous);
        if (!isCurrent()) return;
      }
      setState(
        () =>
            _discovery = AsyncSnapshot.withData(ConnectionState.done, session),
      );
    } on ApiException catch (error) {
      if (!isCurrent()) return;
      setState(
        () => _discovery = AsyncSnapshot.withError(ConnectionState.done, error),
      );
    }
  }

  void _load() => setState(() {
    _error = null;
    _reloadRequired = false;
    _accessLost = false;
    _plan = _loadPlan()..ignore();
  });

  Future<void> _mutate(
    Future<TripPlan?> Function() operation, {
    bool cancelling = false,
  }) async {
    if (_busy || _reloadRequired || _cancelBlocked || !_canInteract) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final plan = await operation();
      if (!mounted || !widget.api.canShowPrivateData) return;
      if (plan == null) {
        Navigator.of(context).pop();
      } else {
        setState(() {
          _plan = SynchronousFuture(plan);
        });
      }
    } on ApiException catch (error) {
      if (!mounted || !widget.api.canShowPrivateData) return;
      setState(() {
        final uncertain = tripMutationUncertain(error);
        final conflict = error.kind == ApiError.conflict;
        _cancelBlocked = cancelling && (uncertain || conflict);
        _error = switch ((cancelling, conflict, uncertain)) {
          (true, true, _) =>
            'Wayhunter reports that this trip is already cancelled.',
          (true, _, true) =>
            'Cancellation could not be confirmed. The saved plan does not report cancellation status.',
          _ => tripError(error),
        };
        _accessLost = switch (error.kind) {
          ApiError.unauthorized ||
          ApiError.forbidden ||
          ApiError.notFound => true,
          _ => false,
        };
        _reloadRequired = !_cancelBlocked && (conflict || uncertain);
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit(TripPlan plan) async {
    if (!_canInteract) return;
    await Navigator.of(context).push<TripPlan>(
      MaterialPageRoute(
        builder: (_) => WayhunterPageScaffold(
          body: TripEditor(api: widget.api, plan: plan),
        ),
      ),
    );
    if (mounted && widget.api.canShowPrivateData) _load();
  }

  Future<void> _cancel(TripPlan plan) async {
    if (_busy || !_canInteract) return;
    final confirmed = await showWayhunterConfirmation(
      context,
      title: 'Cancel trip?',
      message: 'Cancel this saved trip plan?',
      confirmLabel: 'Cancel trip',
      destructive: true,
    );
    if (confirmed && mounted) {
      await _mutate(() async {
        await widget.api.cancel(plan.id);
        return null;
      }, cancelling: true);
    }
  }

  Future<void> _openSession({
    ActiveTripArgs? discovered,
    bool allowStart = true,
  }) async {
    if (_busy || _reloadRequired || !_canInteract) return;
    final discoveryReady =
        _discovery.connectionState == ConnectionState.done &&
        !_discovery.hasError;
    if (widget.sessions.discoveryEnabled &&
        allowStart &&
        (!discoveryReady || _discovery.data != null)) {
      return;
    }
    setState(() {
      _busy = true;
      _startError = null;
    });
    ActiveTripArgs? reference;
    try {
      reference =
          discovered ??
          await widget.sessions.open(widget.reference, allowStart: allowStart);
    } on ApiException catch (error) {
      if (mounted && widget.api.canShowPrivateData) {
        setState(() {
          _startError = widget.sessions.startNeedsVerification(widget.reference)
              ? 'Recovery requires a session ID. Verify the current trip session before starting again.'
              : tripSessionError(error);
          _accessLost =
              error.kind == ApiError.unauthorized ||
              error.kind == ApiError.forbidden;
          if (_accessLost) _error = _startError;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!mounted || !_canInteract) return;
    if (reference == null) {
      if (widget.sessions.discoveryEnabled &&
          widget.sessions.hasPendingStart(widget.reference)) {
        await _checkCurrentSession();
      }
      return;
    }
    await _showActiveTrip(reference);
  }

  Future<void> _showActiveTrip(ActiveTripArgs reference) async {
    if (!_canInteract) return;
    await AppDestination.activeTrip(reference).open(context);
    if (!mounted || !_canInteract) return;
    if (widget.sessions.discoveryEnabled) {
      await _checkCurrentSession();
    } else {
      setState(() {});
    }
  }

  Widget _trip(TripPlan plan) {
    final knownSession = widget.sessions.known(widget.reference);
    final discoveryEnabled = widget.sessions.discoveryEnabled;
    final startBlocked = discoveryEnabled
        ? widget.sessions.hasPendingStart(widget.reference)
        : widget.sessions.startNeedsVerification(widget.reference);
    final finishPending = widget.sessions.finishNeedsVerification(
      widget.reference,
    );
    final editable = !_busy && !_reloadRequired && !_cancelBlocked;
    final useDiscovery = discoveryEnabled && !startBlocked && !finishPending;
    final discovered = useDiscovery ? _discovery.data : null;
    final discoveryReady =
        _discovery.connectionState == ConnectionState.done &&
        !_discovery.hasError;
    final discoveryErrorMessage = switch (_discovery.error) {
      final ApiException error => tripSessionError(error),
      null => null,
      _ => 'Could not verify trip status. Try again.',
    };
    final shownSession = useDiscovery ? discovered : knownSession;
    return AuthBlueBackground(
      child: Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(context).colorScheme.copyWith(
            primary: AuthBlue.blue,
            secondary: AuthBlue.blue,
          ),
        ),
        child: PopScope(
          canPop: !_busy,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: ListView(
                children: [
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'Back',
                        onPressed: _busy
                            ? null
                            : () => Navigator.of(context).maybePop(),
                        icon: const Icon(
                          Icons.arrow_back_rounded,
                          color: AuthBlue.blue,
                        ),
                      ),
                      Expanded(
                        child: Image.asset(
                          'assets/images/branding/wayhunter_logo.png',
                          height: 110,
                          fit: BoxFit.contain,
                          filterQuality: FilterQuality.high,
                          semanticLabel: 'WAYHUNTER',
                        ),
                      ),
                      const SizedBox(width: 48),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'TRAVELLER / SAVED TRIP',
                    style: TextStyle(
                      color: AuthBlue.blue,
                      fontSize: 11,
                      letterSpacing: 1.6,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    plan.information.name,
                    style: const TextStyle(
                      color: AuthBlue.navy,
                      fontSize: 30,
                      height: 1.15,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 14),
                  _SavedTripOverviewCard(plan: plan),
                  const SizedBox(height: 16),
                  _SavedTripJourneyTimeline(plan: plan),
                  const SizedBox(height: 17),
                  if (!useDiscovery || discoveryReady)
                    _TravellerImperialButton(
                      child: FilledButton.icon(
                        label: Text(
                          finishPending
                              ? 'Recover trip'
                              : switch (shownSession?.status) {
                                  null => 'Start trip',
                                  TripSessionStatus.finished =>
                                    'View completed trip',
                                  _ => 'Open trip',
                                },
                        ),
                        onPressed:
                            editable && !startBlocked && !_recoveryUnavailable
                            ? () => _openSession(
                                discovered: discovered?.reference,
                                allowStart:
                                    !discoveryEnabled ||
                                    (useDiscovery &&
                                        discoveryReady &&
                                        discovered == null),
                              )
                            : null,
                        icon: const Icon(
                          Icons.navigation_rounded,
                          color: Color(0xFFFFE5A0),
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: AuthBlue.blue,
                          foregroundColor: Colors.white,
                          minimumSize: const Size.fromHeight(55),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                    )
                  else if (_discovery.error != null)
                    const SizedBox.shrink()
                  else
                    const LinearProgressIndicator(minHeight: 3),
                  if (knownSession == null && !finishPending)
                    TextButton.icon(
                      onPressed: editable ? _recoverManually : null,
                      icon: const Icon(Icons.manage_search),
                      label: const Text('Recover with session ID'),
                    ),
                  if (_startError case final message?)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        message,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Color(0xFF9A3142)),
                      ),
                    )
                  else if (discoveryEnabled &&
                      _discovery.connectionState == ConnectionState.waiting)
                    const Text('Checking trip status…', maxLines: 1)
                  else if (discoveryEnabled && discoveryErrorMessage != null)
                    Text(
                      discoveryErrorMessage,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    )
                  else if (discoveryEnabled &&
                      startBlocked &&
                      _discovery.connectionState == ConnectionState.done)
                    const Text('No open session was verified', maxLines: 2),
                  if (discoveryEnabled &&
                      _discovery.connectionState == ConnectionState.done &&
                      (_discovery.hasError || startBlocked))
                    WayhunterButton.secondary(
                      label: 'Retry trip status',
                      onPressed: editable ? _checkCurrentSession : null,
                    ),
                  if (_recoveryUnavailable)
                    TextButton(
                      onPressed: editable ? _load : null,
                      child: const Text('Retry trip status'),
                    ),
                  if (_error case final message?)
                    Text(message, maxLines: 2, overflow: TextOverflow.ellipsis),
                  if (_busy) const LinearProgressIndicator(minHeight: 3),
                  const SizedBox(height: 2),
                  OutlinedButton.icon(
                    onPressed: editable && plan.hasRowVersion
                        ? () => _edit(plan)
                        : null,
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Edit trip'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AuthBlue.blue,
                      minimumSize: const Size.fromHeight(55),
                      side: const BorderSide(color: AuthBlue.blue, width: 1.5),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      textStyle: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  const SizedBox(height: 2),
                  if (_reloadRequired)
                    TextButton(
                      onPressed: _load,
                      child: const Text('Reload trip'),
                    ),
                  if (_cancelBlocked)
                    const Text('Trip cancellation needs a status check.'),
                  TextButton.icon(
                    onPressed: editable ? () => _cancel(plan) : null,
                    icon: const Icon(Icons.delete_outline, size: 18),
                    label: const Text('Cancel trip plan'),
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFFB93646),
                      minimumSize: const Size.fromHeight(48),
                      textStyle: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) =>
      TripAccountView(api: widget.api, builder: _read);

  Widget _read(BuildContext context) => _accessLost
      ? WayhunterErrorView(
          title: 'Trip access unavailable',
          message: _error,
          onRetry: _load,
        )
      : TripRead(future: _plan, onRetry: _load, content: _trip);
}

class _DynamicTravellerCompass extends StatelessWidget {
  const _DynamicTravellerCompass({
    required this.bearing,
    required this.onPressed,
  });

  final double bearing;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: 'Reset map to North',
      child: Tooltip(
        message: 'Reset North',
        child: Material(
          color: Colors.white,
          elevation: 4,
          shadowColor: const Color(0x33102B53),
          shape: CircleBorder(
            side: BorderSide(
              color: onPressed == null ? Colors.grey : ImperialDesign.sapphire,
              width: 1.5,
            ),
          ),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onPressed,
            child: SizedBox(
              width: 48,
              height: 48,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Transform.rotate(
                  angle: -bearing * 0.017453292519943295,
                  child: CustomPaint(painter: _TravellerCompassPainter()),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TravellerCompassPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);

    final radius = size.shortestSide / 2;

    canvas.drawCircle(
      center,
      radius * 0.94,
      Paint()..color = const Color(0xFFEAF5FF),
    );

    canvas.drawCircle(
      center,
      radius * 0.72,
      Paint()
        ..color = const Color(0xFFD1E3F2)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8,
    );

    final north = Path()
      ..moveTo(center.dx, center.dy - radius * 0.58)
      ..lineTo(center.dx + radius * 0.23, center.dy + radius * 0.04)
      ..lineTo(center.dx, center.dy - radius * 0.08)
      ..lineTo(center.dx - radius * 0.23, center.dy + radius * 0.04)
      ..close();

    final south = Path()
      ..moveTo(center.dx, center.dy + radius * 0.58)
      ..lineTo(center.dx - radius * 0.23, center.dy - radius * 0.04)
      ..lineTo(center.dx, center.dy + radius * 0.08)
      ..lineTo(center.dx + radius * 0.23, center.dy - radius * 0.04)
      ..close();

    canvas.drawPath(north, Paint()..color = AuthBlue.gold);

    canvas.drawPath(south, Paint()..color = AuthBlue.blue);

    canvas.drawCircle(center, 2.1, Paint()..color = Colors.white);

    final label = TextPainter(
      text: const TextSpan(
        text: 'N',
        style: TextStyle(
          color: AuthBlue.darkGold,
          fontSize: 7,
          fontWeight: FontWeight.w900,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    label.paint(canvas, Offset(center.dx - label.width / 2, 0));
  }

  @override
  bool shouldRepaint(covariant _TravellerCompassPainter oldDelegate) => false;
}

class _PremiumSavedTripCard extends StatelessWidget {
  const _PremiumSavedTripCard({
    required this.plan,
    required this.index,
    required this.onTap,
  });

  final TripPlan plan;
  final int index;
  final VoidCallback onTap;

  String _date(DateTime value) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];

    return '${value.day} '
        '${months[value.month - 1]} '
        '${value.year}';
  }

  String _budget(num value) {
    final parts = value.toStringAsFixed(2).split('.');

    final whole = parts.first.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );

    return parts.last == '00' ? whole : '$whole.${parts.last}';
  }

  DateTime _day(DateTime value) => DateTime(value.year, value.month, value.day);

  Widget _detail(
    IconData icon,
    String value, {
    Color color = AuthBlue.blue,
    bool bold = false,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              color: AuthBlue.navy,
              fontSize: bold ? 17 : 13,
              height: 1.4,
              fontWeight: bold ? FontWeight.w900 : FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return RoyalGoldEffect(
      mode: RoyalGoldMode.frame,
      child: _buildPrecisionTripCard(context),
    );
  }

  Widget _buildPrecisionTripCard(BuildContext context) {
    final info = plan.information;

    final today = _day(DateTime.now());
    final start = _day(info.start);
    final end = _day(info.end);

    final upcoming = start.isAfter(today);
    final past = end.isBefore(today);

    final status = upcoming
        ? 'Upcoming'
        : past
        ? 'Past dates'
        : 'Current dates';

    final statusColor = upcoming
        ? const Color(0xFF946600)
        : past
        ? const Color(0xFF64748B)
        : const Color(0xFF16865C);

    final statusBackground = upcoming
        ? const Color(0xFFFFF0C7)
        : past
        ? const Color(0xFFEAF0F6)
        : const Color(0xFFE5F7EE);

    final days =
        DateTime.utc(
          end.year,
          end.month,
          end.day,
        ).difference(DateTime.utc(start.year, start.month, start.day)).inDays +
        1;

    final scenery = [
      Icons.landscape_outlined,
      Icons.terrain_rounded,
      Icons.explore_outlined,
      Icons.sunny,
    ][index % 4];

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: MediaQuery.of(context).disableAnimations
          ? Duration.zero
          : const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) {
        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, 7 * (1 - value)),
            child: child,
          ),
        );
      },
      child: Container(
        decoration: BoxDecoration(
          borderRadius: ImperialDesign.cardRadius,
          color: Colors.white,
          border: Border.all(
            color: upcoming ? AuthBlue.gold : const Color(0xFFC5DDF5),
            width: upcoming ? 1.3 : 1,
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1810469C),
              blurRadius: 12,
              offset: Offset(0, 5),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: ImperialDesign.cardRadius,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              child: Stack(
                children: [
                  Positioned(
                    right: -14,
                    bottom: -14,
                    child: IgnorePointer(
                      child: Icon(
                        scenery,
                        size: 125,
                        color: AuthBlue.blue.withValues(alpha: .08),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(15),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 39,
                              height: 39,
                              decoration: BoxDecoration(
                                color: const Color(0xFFE0EEFC),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: ImperialDesign.sapphire,
                                ),
                              ),
                              child: const Icon(
                                Icons.luggage_outlined,
                                color: AuthBlue.blue,
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                info.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AuthBlue.navy,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            const Icon(
                              Icons.chevron_right_rounded,
                              color: AuthBlue.blue,
                            ),
                          ],
                        ),

                        const SizedBox(height: 10),

                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: statusBackground,
                                borderRadius: ImperialDesign.cardRadius,
                              ),
                              child: Text(
                                status,
                                style: TextStyle(
                                  color: statusColor,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            if (days > 0)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: ImperialDesign.cardRadius,
                                  border: Border.all(
                                    color: ImperialDesign.sapphire,
                                  ),
                                ),
                                child: Text(
                                  '$days ${days == 1 ? 'day' : 'days'}',
                                  style: const TextStyle(
                                    color: AuthBlue.blue,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                          ],
                        ),

                        const SizedBox(height: 12),

                        _detail(
                          Icons.calendar_month_outlined,
                          '${_date(info.start)} - '
                          '${_date(info.end)}',
                        ),

                        const SizedBox(height: 7),

                        _detail(
                          Icons.groups_outlined,
                          '${info.headcount} '
                          '${info.headcount == 1 ? 'traveller' : 'travellers'}',
                        ),

                        if (info.vehicle.trim().isNotEmpty &&
                            info.vehicle.trim().toLowerCase() !=
                                'not specified') ...[
                          const SizedBox(height: 7),
                          _detail(Icons.directions_car_outlined, info.vehicle),
                        ],

                        const SizedBox(height: 10),

                        const Divider(height: 1, color: Color(0xFFD2E3F4)),

                        const SizedBox(height: 10),

                        _detail(
                          Icons.account_balance_wallet_outlined,
                          'LKR ${_budget(info.budget)}',
                          color: const Color(0xFFB8860B),
                          bold: true,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SavedTripOverviewCard extends StatelessWidget {
  const _SavedTripOverviewCard({required this.plan});

  final TripPlan plan;

  String _date(DateTime value) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];

    return '${value.day} '
        '${months[value.month - 1]} '
        '${value.year}';
  }

  String _money(num value) {
    final parts = value.toStringAsFixed(2).split('.');

    final whole = parts.first.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );

    return parts.last == '00' ? whole : '$whole.${parts.last}';
  }

  Widget _stat({
    required IconData icon,
    required String label,
    required String value,
    required String unit,
    required bool gold,
  }) {
    final color = gold ? const Color(0xFFB8860B) : AuthBlue.blue;

    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ImperialDesign.sapphire),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 26),
          const SizedBox(height: 10),
          Text(
            label,
            style: const TextStyle(
              color: Color(0xFF48617E),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: const TextStyle(
              color: AuthBlue.navy,
              fontSize: 22,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            unit,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final info = plan.information;

    final start = DateTime.utc(
      info.start.year,
      info.start.month,
      info.start.day,
    );

    final end = DateTime.utc(info.end.year, info.end.month, info.end.day);

    final days = end.difference(start).inDays + 1;

    return RoyalGoldEffect(
      mode: RoyalGoldMode.frame,
      child: Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: ImperialDesign.cardRadius,
          boxShadow: const [
            BoxShadow(
              color: Color(0x1810469C),
              blurRadius: 14,
              offset: Offset(0, 5),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 43,
                  height: 43,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE4F0FF),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: const Icon(
                    Icons.calendar_month_outlined,
                    color: AuthBlue.blue,
                    size: 25,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Travel dates',
                        style: TextStyle(
                          color: Color(0xFF48617E),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        '${_date(info.start)} - '
                        '${_date(info.end)}',
                        style: const TextStyle(
                          color: AuthBlue.navy,
                          fontSize: 16,
                          height: 1.4,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      if (days > 0) ...[
                        const SizedBox(height: 6),
                        Text(
                          '$days ${days == 1 ? 'day' : 'days'}',
                          style: const TextStyle(
                            color: AuthBlue.blue,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 15),
            const Divider(color: Color(0xFFD8E7F5), height: 1),
            const SizedBox(height: 15),
            LayoutBuilder(
              builder: (context, constraints) {
                final travellers = _stat(
                  icon: Icons.groups_outlined,
                  label: 'Travellers',
                  value: info.headcount.toString(),
                  unit: 'People',
                  gold: false,
                );

                final budget = _stat(
                  icon: Icons.account_balance_wallet_outlined,
                  label: 'Trip budget',
                  value: _money(info.budget),
                  unit: 'LKR',
                  gold: true,
                );

                if (constraints.maxWidth < 240 ||
                    MediaQuery.textScalerOf(context).scale(1) > 1.4) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [travellers, const SizedBox(height: 10), budget],
                  );
                }

                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: travellers),
                    const SizedBox(width: 10),
                    Expanded(child: budget),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _SavedTripJourneyTimeline extends StatelessWidget {
  const _SavedTripJourneyTimeline({required this.plan});

  final TripPlan plan;

  String _displayName(String raw, int index, int count) {
    final name = raw
        .replaceAll(RegExp(r'-?\d+(?:\.\d+)?\s*,\s*-?\d+(?:\.\d+)?'), '')
        .replaceFirst(
          RegExp(r'^(Start|End|Stop)\s*-\s*', caseSensitive: false),
          '',
        )
        .trim();

    if (name.isNotEmpty &&
        name != '-' &&
        name != '()' &&
        name.toLowerCase() != 'start' &&
        name.toLowerCase() != 'end' &&
        name.toLowerCase() != 'stop') {
      return name;
    }

    if (index == 0) {
      return 'Saved starting location';
    }

    if (index == count - 1) {
      return 'Saved destination';
    }

    return 'Saved journey location $index';
  }

  @override
  Widget build(BuildContext context) {
    final stops = plan.stops;

    return RoyalGoldEffect(
      mode: RoyalGoldMode.frame,
      child: Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: ImperialDesign.cardRadius,
          boxShadow: const [
            BoxShadow(
              color: Color(0x1410469C),
              blurRadius: 12,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.route_outlined,
                  color: AuthBlue.blue,
                  size: 26,
                ),
                const SizedBox(width: 9),
                const Expanded(
                  child: Text(
                    'Your journey',
                    style: TextStyle(
                      color: AuthBlue.navy,
                      fontSize: 21,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                Text(
                  '${stops.length} stops',
                  style: const TextStyle(
                    color: AuthBlue.blue,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 15),

            if (stops.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'No stops added yet.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xFF64748B)),
                ),
              ),

            for (final (index, stop) in stops.indexed) ...[
              Builder(
                builder: (context) {
                  final first = index == 0;
                  final last = index == stops.length - 1;

                  final color = first
                      ? const Color(0xFF16865C)
                      : last
                      ? const Color(0xFFC74646)
                      : const Color(0xFFB8860B);

                  final label = first
                      ? 'STARTING POINT'
                      : last
                      ? 'DESTINATION'
                      : 'STOP ${index.toString().padLeft(2, '0')}';

                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: color.withValues(alpha: .10),
                          border: Border.all(color: color, width: 1.2),
                        ),
                        child: Icon(
                          first
                              ? Icons.trip_origin_rounded
                              : last
                              ? Icons.flag_rounded
                              : Icons.location_on_outlined,
                          color: color,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF4F9FF),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: ImperialDesign.sapphire),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                label,
                                style: TextStyle(
                                  color: color,
                                  fontSize: 10,
                                  letterSpacing: .8,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                _displayName(stop.name, index, stops.length),
                                style: const TextStyle(
                                  color: AuthBlue.navy,
                                  fontSize: 16,
                                  height: 1.4,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),

              if (index < stops.length - 1)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 19),
                    child: Column(
                      children: [
                        for (var i = 0; i < 3; i++)
                          Container(
                            width: 2,
                            height: 4,
                            margin: const EdgeInsets.symmetric(vertical: 2),
                            color: ImperialDesign.sapphire,
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TravellerImperialButton extends StatelessWidget {
  const _TravellerImperialButton({required this.child});

  final FilledButton child;

  @override
  Widget build(BuildContext context) {
    if (child.onPressed == null) {
      return child;
    }

    return RoyalGoldEffect(
      mode: RoyalGoldMode.button,
      radius: 14,
      child: child,
    );
  }
}
