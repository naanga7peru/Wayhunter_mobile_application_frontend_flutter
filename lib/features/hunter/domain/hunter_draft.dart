class HunterDraftInput {
  const HunterDraftInput({
    required this.placeName,
    required this.claimedDistrict,
    required this.latitude,
    required this.longitude,
    this.description,
    this.gpsAccuracyMeters,
    this.locationCapturedAtUtc,
  });

  static const placeNameLimit = 200;
  static const districtLimit = 100;
  static const descriptionLimit = 2000;

  final String placeName;
  final String claimedDistrict;
  final double latitude;
  final double longitude;
  final String? description;
  final double? gpsAccuracyMeters;
  final DateTime? locationCapturedAtUtc;

  static double? parseCoordinate(String value, {required int limit}) {
    final coordinate = double.tryParse(value.trim());
    return coordinate != null &&
            coordinate.isFinite &&
            coordinate.abs() <= limit
        ? coordinate
        : null;
  }

  bool isValid(DateTime now) {
    final name = placeName.trim();
    final district = claimedDistrict.trim();
    final accuracy = gpsAccuracyMeters;
    final capturedAt = locationCapturedAtUtc;
    return name.isNotEmpty &&
        name.length <= placeNameLimit &&
        district.isNotEmpty &&
        district.length <= districtLimit &&
        (description?.trim().length ?? 0) <= descriptionLimit &&
        latitude.isFinite &&
        latitude.abs() <= 90 &&
        longitude.isFinite &&
        longitude.abs() <= 180 &&
        (accuracy == null || accuracy.isFinite && accuracy > 0) &&
        (capturedAt == null ||
            capturedAt.isUtc &&
                capturedAt.year >= 1 &&
                !capturedAt.isAfter(now.add(const Duration(minutes: 5))));
  }

  Map<String, Object> toJson() => {
    'placeName': placeName.trim(),
    'claimedDistrict': claimedDistrict.trim(),
    'latitude': latitude,
    'longitude': longitude,
    'description': ?description?.trim(),
    'gpsAccuracyMeters': ?gpsAccuracyMeters,
    'locationCapturedAtUtc': ?locationCapturedAtUtc?.toIso8601String(),
  };
}
