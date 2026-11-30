import 'package:flutter/material.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/services/device_interfaces.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_controls.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_page.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_states.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_surface.dart';
import 'package:wayhunter_mobile/features/traveller/planning/data/traveller_discovery_api.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/traveller_location_picker.dart'
    show stopCoordinates;
import 'package:wayhunter_mobile/features/traveller/planning/presentation/traveller_place_picker.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/trip_plan_widgets.dart';
import 'package:wayhunter_mobile/shared/domain/models/coordinates.dart';
import 'package:wayhunter_mobile/shared/domain/models/navigation_refs.dart';

const nearbyPlacesRoute = 'traveller.nearby';
const travellerWeatherRoute = 'traveller.weather';

class NearbyPlacesScreen extends StatefulWidget {
  const NearbyPlacesScreen({
    super.key,
    required this.api,
    required this.permissions,
    required this.location,
  });

  final TravellerDiscoveryApi api;
  final DevicePermissions permissions;
  final CurrentLocation location;

  @override
  State<NearbyPlacesScreen> createState() => _NearbyPlacesScreenState();
}

class _NearbyPlacesScreenState extends State<NearbyPlacesScreen> {
  NearbyCategory _category = NearbyCategory.food;
  Future<NearbyPlaces>? _results;
  bool _busy = false;

  bool _canUse() => mounted && widget.api.isCurrent;

  void _search() {
    if (_busy || !_canUse()) return;
    final category = _category;
    setState(() {
      _busy = true;
      _results = _searchFor(category).whenComplete(() => _busy = false)
        ..ignore();
    });
  }

  Future<NearbyPlaces> _searchFor(NearbyCategory category) async {
    final point = await _readLocation(
      widget.permissions,
      widget.location,
      _canUse,
    );
    if (!_canUse()) throw const ApiException(ApiError.unauthorized);
    return widget.api.nearby(point, category);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<NearbyPlaces>(
    future: _results,
    builder: (context, snapshot) => TripContent(
      title: 'Nearby Places',
      children: [
        const Text('Use your current location to find places within 1 km.'),
        DropdownButtonFormField<NearbyCategory>(
          initialValue: _category,
          decoration: const InputDecoration(labelText: 'Category'),
          items: [
            for (final category in NearbyCategory.values)
              DropdownMenuItem(value: category, child: Text(category.label)),
          ],
          onChanged: _busy
              ? null
              : (category) {
                  if (_busy || category == null || category == _category) {
                    return;
                  }
                  setState(() {
                    _category = category;
                    _results = null;
                  });
                },
        ),
        WayhunterButton.primary(
          label: 'Find nearby places',
          onPressed: _busy ? null : _search,
        ),
        if (snapshot.connectionState == ConnectionState.waiting)
          const WayhunterLoadingView(label: 'Finding nearby places')
        else if (snapshot.error case final error?
            when snapshot.connectionState == ConnectionState.done)
          _DiscoveryError(label: 'nearby places', error: error, retry: _search)
        else if (snapshot.data case final results?
            when snapshot.connectionState == ConnectionState.done)
          if (results.places.isEmpty)
            const WayhunterEmptyView(title: 'No nearby places found')
          else ...[
            Text('${_category.label} within ${results.radiusMeters} m'),
            const Text('Unverified external suggestions.'),
            for (final place in results.places)
              ListTile(
                title: Text(place.name),
                subtitle: Text(
                  '${place.provider} · ${stopCoordinates(place.latitude, place.longitude)}',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  if (!_canUse() || ModalRoute.of(context)?.isCurrent != true) {
                    return;
                  }
                  Navigator.of(context).pushNamed<void>(
                    travellerPlaceDetailsRoute,
                    arguments: PlaceRef(
                      place.id,
                      source: PlaceSource.externalProvider,
                    ),
                  );
                },
              ),
          ],
      ],
    ),
  );
}

class TravellerWeatherScreen extends StatefulWidget {
  const TravellerWeatherScreen({
    super.key,
    required this.api,
    required this.permissions,
    required this.location,
  });

  final TravellerDiscoveryApi api;
  final DevicePermissions permissions;
  final CurrentLocation location;

  @override
  State<TravellerWeatherScreen> createState() => _TravellerWeatherScreenState();
}

class _TravellerWeatherScreenState extends State<TravellerWeatherScreen> {
  Future<TravellerCoordinates>? _point;
  bool _locating = false;

  bool _canUse() => mounted && widget.api.isCurrent;

  void _locate() {
    if (_locating || !_canUse()) return;
    setState(() {
      _locating = true;
      _point = _readLocation(
        widget.permissions,
        widget.location,
        _canUse,
      ).whenComplete(() => _locating = false)..ignore();
    });
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<TravellerCoordinates>(
    future: _point,
    builder: (context, snapshot) => TripContent(
      title: 'Weather',
      children: [
        const Text('Get current weather and a forecast for your location.'),
        WayhunterButton.primary(
          label: 'Use current location',
          onPressed: _locating ? null : _locate,
        ),
        if (snapshot.connectionState == ConnectionState.waiting)
          const WayhunterLoadingView(label: 'Finding your location')
        else if (snapshot.error case final error?
            when snapshot.connectionState == ConnectionState.done)
          _DiscoveryError(label: 'location', error: error, retry: _locate)
        else if (snapshot.data case final point?
            when snapshot.connectionState == ConnectionState.done) ...[
          Text(
            'Weather for ${stopCoordinates(point.latitude, point.longitude)}',
          ),
          _WeatherSection<CurrentWeather>(
            key: ValueKey((_point, 'current')),
            title: 'Current weather',
            canUse: _canUse,
            read: () => widget.api.currentWeather(point),
            content: (context, current) => [
              if (current.isStale)
                const Text('Stale weather · Showing an earlier observation'),
              Text(_reading(current.observation)),
              Text(
                'Observed ${_localTime(context, current.observation.atUtc)}',
              ),
              if (current.fromCache)
                Text('Cached ${_localTime(context, current.cachedAtUtc)}'),
              Text(current.provider),
            ],
          ),
          _WeatherSection<WeatherForecast>(
            key: ValueKey((_point, 'forecast')),
            title: 'Forecast',
            loadAction: 'Load forecast',
            canUse: _canUse,
            read: () => widget.api.forecast(point),
            content: (context, forecast) => [
              if (forecast.isStale)
                const Text('Stale forecast · Showing an earlier forecast'),
              Text('Retrieved ${_localTime(context, forecast.retrievedAtUtc)}'),
              Text(forecast.provider),
              if (forecast.forecasts.isEmpty)
                const WayhunterEmptyView(title: 'No forecast available'),
              for (final reading in forecast.forecasts)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(_localTime(context, reading.atUtc)),
                  subtitle: Text(_reading(reading)),
                ),
            ],
          ),
        ],
      ],
    ),
  );
}

class _WeatherSection<T> extends StatefulWidget {
  const _WeatherSection({
    super.key,
    required this.title,
    this.loadAction,
    required this.canUse,
    required this.read,
    required this.content,
  });

  final String title;
  final String? loadAction;
  final bool Function() canUse;
  final Future<T> Function() read;
  final List<Widget> Function(BuildContext, T) content;

  @override
  State<_WeatherSection<T>> createState() => _WeatherSectionState<T>();
}

class _WeatherSectionState<T> extends State<_WeatherSection<T>> {
  Future<T>? _response;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.loadAction == null) _response = _read();
  }

  Future<T> _read() {
    _busy = true;
    return widget.read().whenComplete(() => _busy = false)..ignore();
  }

  void _load() {
    if (_busy || !widget.canUse()) return;
    setState(() {
      _response = _read();
    });
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
    future: _response,
    builder: (context, snapshot) => WayhunterSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          WayhunterHeader(title: widget.title),
          if (_response == null)
            WayhunterButton.secondary(
              label: widget.loadAction!,
              onPressed: _load,
            )
          else if (snapshot.connectionState != ConnectionState.done)
            WayhunterLoadingView(label: 'Loading ${widget.title.toLowerCase()}')
          else if (snapshot.error case final error?)
            _DiscoveryError(
              label: widget.title.toLowerCase(),
              error: error,
              retry: _load,
            )
          else
            ...widget.content(context, snapshot.requireData),
        ],
      ),
    ),
  );
}

String _reading(WeatherReading reading) =>
    '${reading.temperatureCelsius} °C · ${reading.condition}';

String _localTime(BuildContext context, DateTime utc) {
  final time = utc.toLocal();
  final locale = MaterialLocalizations.of(context);
  return '${locale.formatFullDate(time)} ${locale.formatTimeOfDay(TimeOfDay.fromDateTime(time))} (local time)';
}

enum _LocationIssue implements Exception {
  denied('Allow location permission to use your current location.'),
  blocked('Allow Location for Wayhunter in Android Settings, then retry.'),
  disabled('Turn on device Location in Android Settings, then retry.'),
  timeout('Getting your location timed out. Try again.'),
  unavailable('Could not get a valid location from this device.');

  const _LocationIssue(this.message);
  final String message;
}

Future<TravellerCoordinates> _readLocation(
  DevicePermissions permissions,
  CurrentLocation location,
  bool Function() canUse,
) async {
  void requireSession() {
    if (!canUse()) throw const ApiException(ApiError.unauthorized);
  }

  try {
    const permission = DevicePermission.location;
    var status = await permissions.check(permission);
    requireSession();
    if (status == DevicePermissionStatus.denied) {
      status = await permissions.request(permission);
      requireSession();
    }
    switch (status) {
      case DevicePermissionStatus.denied:
        throw _LocationIssue.denied;
      case DevicePermissionStatus.permanentlyDenied:
        throw _LocationIssue.blocked;
      case DevicePermissionStatus.unavailable:
        throw _LocationIssue.unavailable;
      case DevicePermissionStatus.granted:
        final sample = await location.read();
        requireSession();
        if (validCoordinates(sample.latitude, sample.longitude)) {
          return (latitude: sample.latitude, longitude: sample.longitude);
        }
        throw _LocationIssue.unavailable;
    }
  } on LocationReadException catch (error) {
    throw switch (error.reason) {
      LocationFailure.permissionDenied => _LocationIssue.denied,
      LocationFailure.serviceDisabled => _LocationIssue.disabled,
      LocationFailure.timedOut => _LocationIssue.timeout,
      LocationFailure.unavailable => _LocationIssue.unavailable,
    };
  } on DeviceUnavailableException {
    throw _LocationIssue.unavailable;
  }
}

class _DiscoveryError extends StatelessWidget {
  const _DiscoveryError({
    required this.label,
    required this.error,
    required this.retry,
  });

  final String label;
  final Object error;
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) => switch (error) {
    ApiException(kind: ApiError.unauthorized) => const WayhunterUnavailableView(
      title: 'Session expired',
      message: 'Sign in again to access this service.',
    ),
    ApiException(kind: ApiError.forbidden) => const WayhunterUnavailableView(
      title: 'Access denied',
      message: 'This service is unavailable for your account.',
    ),
    ApiException(statusCode: 429) => const WayhunterUnavailableView(
      title: 'Daily lookup limit reached',
      message: 'Try again later.',
    ),
    _ => WayhunterErrorView(
      title: 'Could not load $label',
      message: switch (error) {
        _LocationIssue(:final message) => message,
        ApiException(kind: ApiError.network || ApiError.timeout) =>
          'Check your internet connection and try again.',
        ApiException(kind: ApiError.notFound) =>
          'This service is unavailable on the connected backend.',
        ApiException(statusCode: 503) ||
        ApiException(
          kind: ApiError.unavailable,
        ) => 'The provider is unavailable right now.',
        ApiException(statusCode: 502) ||
        ApiException(
          kind: ApiError.invalidResponse,
        ) => 'The service returned unexpected data.',
        ApiException(kind: ApiError.server) =>
          'The server could not complete the lookup.',
        _ => 'The lookup could not be completed.',
      },
      onRetry: retry,
    ),
  };
}
