import 'package:wayhunter_mobile/core/auth/session_controller.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/network/api_dto.dart';
import 'package:wayhunter_mobile/core/network/session_api.dart';
import 'package:wayhunter_mobile/features/traveller/planning/domain/traveller_place.dart';
import 'package:wayhunter_mobile/shared/domain/models/coordinates.dart';

typedef TravellerCoordinates = ({double latitude, double longitude});

enum NearbyCategory {
  food('Food'),
  hospital('Hospitals'),
  fuel('Fuel stations'),
  police('Police stations'),
  atm('ATMs'),
  attraction('Attractions');

  const NearbyCategory(this.label);
  final String label;
}

typedef NearbyPlaces = ({int radiusMeters, List<TravellerPlace> places});

typedef WeatherReading = ({
  num temperatureCelsius,
  String condition,
  DateTime atUtc,
});

typedef CurrentWeather = ({
  bool isStale,
  bool fromCache,
  String provider,
  DateTime cachedAtUtc,
  WeatherReading observation,
});

typedef WeatherForecast = ({
  bool isStale,
  String provider,
  DateTime retrievedAtUtc,
  List<WeatherReading> forecasts,
});

class WeatherDetails {
  const WeatherDetails({
    this.weatherCode,
    this.humidityPercent,
    this.feelsLikeCelsius,
    this.isDay,
    this.precipitationMillimeters,
    this.rainMillimeters,
    this.cloudCoverPercent,
    this.windSpeedKmh,
    this.windDirectionDegrees,
  });

  final int? weatherCode;
  final double? humidityPercent;
  final double? feelsLikeCelsius;
  final bool? isDay;
  final double? precipitationMillimeters;
  final double? rainMillimeters;
  final double? cloudCoverPercent;
  final double? windSpeedKmh;
  final double? windDirectionDegrees;

  factory WeatherDetails.fromJson(Map<String, Object?> json) {
    double? number(String key) {
      final value = json[key];
      return value is num && value.isFinite ? value.toDouble() : null;
    }

    double? range(String key, double min, double max) {
      final value = number(key);
      return value != null && value >= min && value <= max ? value : null;
    }

    double? nonNegative(String key) {
      final value = number(key);
      return value != null && value >= 0 ? value : null;
    }

    final code = json['weatherCode'];
    final daylight = json['isDay'];

    return WeatherDetails(
      weatherCode: code is int ? code : null,
      humidityPercent: range('humidityPercent', 0, 100),
      feelsLikeCelsius: number('feelsLikeCelsius'),
      isDay: daylight is bool ? daylight : null,
      precipitationMillimeters: nonNegative('precipitationMillimeters'),
      rainMillimeters: nonNegative('rainMillimeters'),
      cloudCoverPercent: range('cloudCoverPercent', 0, 100),
      windSpeedKmh: nonNegative('windSpeedKmh'),
      windDirectionDegrees: range('windDirectionDegrees', 0, 360),
    );
  }

  bool get isThunderstorm => const [95, 96, 99].contains(weatherCode);

  bool get isFog => const [45, 48].contains(weatherCode);

  bool get isRainy => const [
    51,
    53,
    55,
    56,
    57,
    61,
    63,
    65,
    66,
    67,
    80,
    81,
    82,
    95,
    96,
    99,
  ].contains(weatherCode);

  bool get isSnowy => const [71, 73, 75, 77, 85, 86].contains(weatherCode);

  bool get isCloudy => const [1, 2, 3].contains(weatherCode);

  bool get isClear => weatherCode == 0;
}

typedef DetailedCurrentWeather = ({
  CurrentWeather weather,
  WeatherDetails details,
});

class TravellerDiscoveryApi {
  TravellerDiscoveryApi(ApiClient client, this._session)
    : _api = SessionApi(client, _session);

  final SessionApi _api;
  final SessionController _session;
  static const _base = ['api', 'mobile', 'trip-plans'];
  static const _invalid = ApiException(ApiError.invalidResponse);

  bool get isCurrent => _api.isCurrent && !_session.currentSessionRejected;

  Future<NearbyPlaces> nearby(
    TravellerCoordinates point,
    NearbyCategory category,
  ) async {
    final response = await _read(point, ['nearby'], category: category);
    if (response case {
      'radiusMeters': 1000,
      'hunterVerified': false,
      'places': final List<Object?> places,
    }) {
      return (
        radiusMeters: 1000,
        places: List<TravellerPlace>.unmodifiable(places.map(_place)),
      );
    }
    throw _invalid;
  }

  Future<CurrentWeather> currentWeather(TravellerCoordinates point) async {
    final response = await _read(point, ['weather']);
    if (response case {
      'status': final String status,
      'cachedAtUtc': final String cachedAt,
      'fromCache': final bool fromCache,
      'observation': final Map<String, Object?> observation,
    } when _coordinates(observation) == point) {
      return (
        isStale: _stale(status),
        fromCache: fromCache,
        provider: _provider(observation),
        cachedAtUtc: decodeApiUtc(cachedAt),
        observation: _weather(observation, 'observedAtUtc'),
      );
    }
    throw _invalid;
  }

  Future<DetailedCurrentWeather> detailedWeather(
    TravellerCoordinates point,
  ) async {
    final response = await _read(point, ['weather']);

    if (response case {
      'status': final String status,
      'cachedAtUtc': final String cachedAt,
      'fromCache': final bool fromCache,
      'observation': final Map<String, Object?> observation,
    } when _coordinates(observation) == point) {
      return (
        weather: (
          isStale: _stale(status),
          fromCache: fromCache,
          provider: _provider(observation),
          cachedAtUtc: decodeApiUtc(cachedAt),
          observation: _weather(observation, 'observedAtUtc'),
        ),
        details: WeatherDetails.fromJson(observation),
      );
    }

    throw _invalid;
  }

  Future<WeatherForecast> forecast(TravellerCoordinates point) async {
    final response = await _read(point, ['weather', 'forecast']);
    if (response case {
      'status': final String status,
      'retrievedAtUtc': final String retrievedAt,
      'forecasts': final List<Object?> forecasts,
    } when _coordinates(response) == point) {
      return (
        isStale: _stale(status),
        provider: _provider(response),
        retrievedAtUtc: decodeApiUtc(retrievedAt),
        forecasts: List<WeatherReading>.unmodifiable(
          forecasts.map((item) => _weather(item, 'forecastAtUtc')),
        ),
      );
    }
    throw _invalid;
  }

  Future<Object?> _read(
    TravellerCoordinates point,
    List<String> path, {
    NearbyCategory? category,
  }) async {
    if (!isCurrent) throw const ApiException(ApiError.unauthorized);
    if (!validCoordinates(point.latitude, point.longitude)) {
      throw const ApiException(ApiError.rejected);
    }
    final response = await _api.request(
      ApiMethod.get,
      [..._base, ...path],
      query: {
        'latitude': point.latitude.toString(),
        'longitude': point.longitude.toString(),
        if (category != null) 'category': category.name,
      },
      expectedSuccessStatus: 200,
    );
    if (!isCurrent) throw const ApiException(ApiError.unauthorized);
    return response;
  }

  static TravellerPlace _place(Object? value) {
    if (value is! Map<String, Object?>) throw _invalid;
    return TravellerPlace.fromJson({...value, 'isVerified': false});
  }

  static bool _stale(String status) => switch (status) {
    'fresh' => false,
    'stale' => true,
    _ => throw _invalid,
  };

  static TravellerCoordinates _coordinates(Object? value) {
    if (value case {
      'latitude': final num latitude,
      'longitude': final num longitude,
    } when validCoordinates(latitude, longitude)) {
      return (latitude: latitude.toDouble(), longitude: longitude.toDouble());
    }
    throw _invalid;
  }

  static String _provider(Object? value) {
    if (value case {
      'providerName': final String provider,
    } when provider.trim().isNotEmpty) {
      return provider;
    }
    throw _invalid;
  }

  static WeatherReading _weather(Object? value, String timeField) {
    if (value case {
      'temperatureCelsius': final num temperature,
      'condition': final String condition,
    } when temperature.isFinite && condition.trim().isNotEmpty) {
      final at = (value as Map)[timeField];
      if (at is String) {
        return (
          temperatureCelsius: temperature,
          condition: condition,
          atUtc: decodeApiUtc(at),
        );
      }
    }
    throw _invalid;
  }
}
