import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/network/session_api.dart';
import 'package:wayhunter_mobile/features/traveller/planning/domain/traveller_place.dart';

class TravellerPlacesApi {
  const TravellerPlacesApi(this._api);

  final SessionApi _api;
  static const _base = ['api', 'mobile', 'trip-plans', 'places'];

  bool get isCurrent => _api.isCurrent;

  Future<List<TravellerPlace>> search(String input) async {
    final query = input.trim();
    if (!TravellerPlace.isValidQuery(query)) {
      throw const ApiException(ApiError.rejected);
    }
    final result = await _api.request(
      ApiMethod.get,
      [..._base, 'search'],
      query: {'query': query},
    );
    if (result is! List<Object?>) {
      throw const ApiException(ApiError.invalidResponse);
    }
    return result.map(TravellerPlace.fromJson).toList(growable: false);
  }

  Future<TravellerPlace> details(String id) async {
    if (!TravellerPlace.isValidProviderId(id)) {
      throw const ApiException(ApiError.rejected);
    }
    final place = TravellerPlace.fromJson(
      await _api.request(ApiMethod.get, [..._base, id]),
    );
    if (place.id != id) throw const ApiException(ApiError.invalidResponse);
    return place;
  }
}
