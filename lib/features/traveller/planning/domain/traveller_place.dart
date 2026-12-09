import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/features/traveller/planning/domain/trip_plan.dart';
import 'package:wayhunter_mobile/shared/domain/models/coordinates.dart';

class TravellerPlace {
  const TravellerPlace._({
    required this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.provider,
    required this.isVerified,
    this.address,
    this.distanceMeters,
  });

  final String id;
  final String name;
  final num latitude;
  final num longitude;
  final String provider;
  final bool isVerified;
  final String? address;
  final num? distanceMeters;

  static bool isValidProviderId(String id) =>
      RegExp(r'[A-Za-z0-9_-]{1,512}').stringMatch(id) == id;

  static bool isValidQuery(String query) =>
      query.isNotEmpty &&
      query.length <= 200 &&
      !RegExp(r'[\x00-\x1F\x7F-\x9F]').hasMatch(query);

  factory TravellerPlace.fromJson(Object? value) {
    if (value
        case {
          'providerPlaceId': final String id,
          'name': final String name,
          'latitude': final num latitude,
          'longitude': final num longitude,
          'providerName': final String provider,
          'isVerified': final bool isVerified,
        }
        when isValidProviderId(id) &&
            name.trim().isNotEmpty &&
            validCoordinates(latitude, longitude) &&
            provider.trim().isNotEmpty) {
      return TravellerPlace._(
        id: id,
        name: name,
        latitude: latitude,
        longitude: longitude,
        provider: provider,
        isVerified: isVerified,
        address: value['address'] is String ? value['address'] as String : null,
        distanceMeters:
            value['distanceMeters'] is num &&
                (value['distanceMeters'] as num).isFinite &&
                (value['distanceMeters'] as num) >= 0
            ? value['distanceMeters'] as num
            : null,
      );
    }
    throw const ApiException(ApiError.invalidResponse);
  }

  TripStopDraft? get stopDraft =>
      TripStopDraft.isValidName(name) &&
          id.length <= TripStopDraft.maxPlaceIdLength
      ? TripStopDraft(
          name.trim(),
          placeId: id,
          latitude: latitude,
          longitude: longitude,
        )
      : null;
}
