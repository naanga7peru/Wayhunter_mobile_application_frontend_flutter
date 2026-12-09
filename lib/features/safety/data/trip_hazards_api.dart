import 'package:wayhunter_mobile/core/auth/session_controller.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/features/safety/domain/hazard_warning.dart';
import 'package:wayhunter_mobile/features/traveller/planning/domain/trip_plan.dart';

class TripHazardsApi {
  TripHazardsApi(this._api, this._session)
    : _token = _session.accessToken,
      _owner = _session.state.user?.id;

  final ApiClient _api;
  final SessionController _session;
  final String? _token;
  final String? _owner;

  bool get isCurrentAccount =>
      _token != null &&
      _owner != null &&
      _session.accessToken == _token &&
      _session.state.user?.id == _owner;

  Future<List<HazardWarning>> listForTrip(String tripPlanId) async {
    _checkAccount();
    if (!isTripPlanId(tripPlanId)) {
      throw const ApiException(ApiError.notFound);
    }
    final response = await _api.request(ApiMethod.get, [
      'api',
      'mobile',
      'trips',
      tripPlanId,
      'hazards',
    ], requiresSession: true);
    _checkAccount();
    if (response is! List<Object?>) {
      throw const ApiException(ApiError.invalidResponse);
    }
    return response.map(HazardWarning.fromJson).toList(growable: false);
  }

  Future<HazardWarning> reporterStatus(String hazardId) async {
    _checkAccount();
    if (!isTripPlanId(hazardId)) throw const ApiException(ApiError.notFound);
    final response = await _api.request(ApiMethod.get, [
      'api',
      'mobile',
      'hazards',
      hazardId,
      'status',
    ], requiresSession: true);
    _checkAccount();
    final result = HazardWarning.fromJson(response);
    if (result.id.toLowerCase() != hazardId.toLowerCase()) {
      throw const ApiException(ApiError.invalidResponse);
    }
    return result;
  }

  Future<HazardWarning> reportWithPhoto({
    required String tripPlanId,
    required double latitude,
    required double longitude,
    required String description,
    required List<int> jpegBytes,
  }) async {
    _checkAccount();
    if (!isTripPlanId(tripPlanId) ||
        !latitude.isFinite ||
        latitude < -90 ||
        latitude > 90 ||
        !longitude.isFinite ||
        longitude < -180 ||
        longitude > 180 ||
        description.trim().isEmpty ||
        description.trim().length > 1000 ||
        jpegBytes.length < 5 ||
        jpegBytes[0] != 0xff ||
        jpegBytes[1] != 0xd8 ||
        jpegBytes[2] != 0xff ||
        jpegBytes[jpegBytes.length - 2] != 0xff ||
        jpegBytes.last != 0xd9) {
      throw const ApiException(ApiError.rejected);
    }
    final response = await _api.request(
      ApiMethod.post,
      ['api', 'mobile', 'trips', tripPlanId, 'hazards', 'report-with-photo'],
      query: {
        'latitude': latitude.toString(),
        'longitude': longitude.toString(),
        'description': description.trim(),
      },
      rawBody: jpegBytes,
      rawContentType: 'image/jpeg',
      requiresSession: true,
      expectedSuccessStatus: 201,
      timeout: const Duration(minutes: 3),
    );
    _checkAccount();
    return HazardWarning.fromJson(response);
  }

  void _checkAccount() {
    if (!isCurrentAccount) throw const ApiException(ApiError.unauthorized);
  }
}
