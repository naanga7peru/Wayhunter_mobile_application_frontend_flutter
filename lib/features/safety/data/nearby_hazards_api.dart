import 'package:wayhunter_mobile/core/network/api_client.dart';

class NearbyHazard {
  const NearbyHazard(
    this.id,
    this.description,
    this.latitude,
    this.longitude,
    this.capturedAt,
    this.distanceMeters,
  );
  final String id;
  final String? description;
  final double latitude;
  final double longitude;
  final DateTime capturedAt;
  final double distanceMeters;

  static NearbyHazard fromJson(Object? value) {
    if (value is! Map<String, Object?> ||
        value['hazardId'] is! String ||
        value['latitude'] is! num ||
        value['longitude'] is! num ||
        value['distanceMeters'] is! num ||
        value['photoCapturedAtUtc'] is! String) {
      throw const ApiException(ApiError.invalidResponse);
    }
    final distance = (value['distanceMeters'] as num).toDouble();
    final latitude = (value['latitude'] as num).toDouble();
    final longitude = (value['longitude'] as num).toDouble();
    final captured = DateTime.tryParse(value['photoCapturedAtUtc'] as String);
    if (distance < 0 ||
        distance > 1000 ||
        !distance.isFinite ||
        latitude.abs() > 90 ||
        longitude.abs() > 180 ||
        captured == null) {
      throw const ApiException(ApiError.invalidResponse);
    }
    return NearbyHazard(
      value['hazardId'] as String,
      value['description'] as String?,
      latitude,
      longitude,
      captured,
      distance,
    );
  }
}

class NearbyHazardsApi {
  const NearbyHazardsApi(this.api);
  final ApiClient api;
  Future<List<NearbyHazard>> search(double latitude, double longitude) async {
    final response = await api.request(
      ApiMethod.get,
      ['api', 'mobile', 'hazards', 'nearby'],
      query: {'latitude': '$latitude', 'longitude': '$longitude'},
      requiresSession: true,
    );
    if (response is! List<Object?>) {
      throw const ApiException(ApiError.invalidResponse);
    }
    return response.map(NearbyHazard.fromJson).toList(growable: false);
  }
}
