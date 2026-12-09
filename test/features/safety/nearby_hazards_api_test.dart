import 'package:flutter_test/flutter_test.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/features/safety/data/nearby_hazards_api.dart';

void main() {
  final hazard = <String, Object?>{
    'hazardId': '11111111-1111-1111-1111-111111111111',
    'description': 'Road hazard',
    'latitude': 7.1,
    'longitude': 80.2,
    'photoCapturedAtUtc': '2026-12-08T06:00:00Z',
    'distanceMeters': 999,
  };

  test('accepts a real nearby payload within the radius', () {
    final parsed = NearbyHazard.fromJson(hazard);
    expect(parsed.distanceMeters, 999);
    expect(parsed.latitude, 7.1);
  });

  test('rejects a result beyond the radius', () {
    expect(
      () => NearbyHazard.fromJson({...hazard, 'distanceMeters': 1001}),
      throwsA(isA<ApiException>()),
    );
  });
}
