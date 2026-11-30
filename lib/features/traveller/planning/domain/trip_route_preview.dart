import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/features/traveller/planning/domain/trip_plan.dart';
import 'package:wayhunter_mobile/shared/domain/models/coordinates.dart';

typedef TripRoutePoint = ({double latitude, double longitude});

class TripRoutePreview {
  const TripRoutePreview._({
    required this.distanceKm,
    required this.durationMinutes,
    required this.provider,
    required this.geometry,
  });

  final num distanceKm;
  final num durationMinutes;
  final String provider;
  final List<TripRoutePoint> geometry;

  static bool supportsStops(List<TripStop> stops) =>
      stops.length >= 2 &&
      stops.length <= 27 &&
      stops.every(
        (stop) =>
            stop.latitude != null &&
            validCoordinates(stop.latitude, stop.longitude),
      );

  factory TripRoutePreview.fromJson(Object? response) {
    if (response
        case {
          'routeGeometry': final List<Object?> geometry,
          'distanceKm': final num distance,
          'estimatedDurationMinutes': final num duration,
          'providerName': final String provider,
          'trafficAware': false,
        }
        when geometry.length >= 2 &&
            geometry.length <= 20000 &&
            distance.isFinite &&
            distance >= 0 &&
            duration.isFinite &&
            duration >= 0 &&
            provider.trim().isNotEmpty) {
      return TripRoutePreview._(
        distanceKm: distance,
        durationMinutes: duration,
        provider: provider,
        geometry: List.unmodifiable(geometry.map(_decodePoint)),
      );
    }
    throw const ApiException(ApiError.invalidResponse);
  }

  static TripRoutePoint _decodePoint(Object? value) => switch (value) {
    {'latitude': final num latitude, 'longitude': final num longitude}
        when validCoordinates(latitude, longitude) =>
      (latitude: latitude.toDouble(), longitude: longitude.toDouble()),
    _ => throw const ApiException(ApiError.invalidResponse),
  };
}
