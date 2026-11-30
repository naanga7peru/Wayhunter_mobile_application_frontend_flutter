import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/features/traveller/active_trip/domain/trip_session.dart';
import 'package:wayhunter_mobile/features/traveller/planning/domain/trip_plan.dart';
import 'package:wayhunter_mobile/shared/domain/models/navigation_refs.dart';

abstract interface class CurrentTripSessionDiscovery {
  Future<TripSession?> find(TripPlanRef plan);
}

/// Uses the proposed M3 contract once the backend supports it.
class HttpCurrentTripSessionDiscovery implements CurrentTripSessionDiscovery {
  const HttpCurrentTripSessionDiscovery(this._api);

  final ApiClient _api;

  @override
  Future<TripSession?> find(TripPlanRef plan) async {
    if (!isTripPlanId(plan.id)) throw const ApiException(ApiError.notFound);
    final response = await _api.request(
      ApiMethod.get,
      ['api', 'mobile', 'trips', plan.id, 'sessions', 'current'],
      requiresSession: true,
      expectedSuccessStatus: 200,
    );
    if (response is Map<String, Object?> && response.containsKey('session')) {
      final session = response['session'];
      return session == null ? null : TripSession.fromJson(session);
    }
    throw const ApiException(ApiError.invalidResponse);
  }
}
