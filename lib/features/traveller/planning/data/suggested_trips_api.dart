import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/network/api_dto.dart';
import 'package:wayhunter_mobile/core/network/session_api.dart';
import 'package:wayhunter_mobile/features/traveller/planning/domain/suggested_trip_plan.dart';

class SuggestedTripsApi {
  const SuggestedTripsApi(this._api);

  static const defaultLimit = 20;
  static const maxLimit = 50;
  static const _path = ['api', 'mobile', 'trip-plans', 'suggested'];

  final SessionApi _api;

  Future<List<SuggestedTripPlan>> list({int limit = defaultLimit}) async {
    RangeError.checkValueInInterval(limit, 1, maxLimit, 'limit');
    final response = await _api.request(
      ApiMethod.get,
      _path,
      query: {'limit': '$limit'},
    );
    if (response is! List<Object?> || response.length > limit) {
      throw const ApiException(ApiError.invalidResponse);
    }
    return List.unmodifiable(response.map(SuggestedTripPlan.fromJson));
  }

  Future<SuggestedTripPlan> get(String id) async {
    if (!isApiGuid(id)) throw const ApiException(ApiError.notFound);
    final response = await _api.request(ApiMethod.get, [..._path, id]);
    final plan = SuggestedTripPlan.fromJson(response);
    if (plan.id.toLowerCase() != id.toLowerCase()) {
      throw const ApiException(ApiError.invalidResponse);
    }
    return plan;
  }
}
