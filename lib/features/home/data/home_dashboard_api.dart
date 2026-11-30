import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/network/api_dto.dart';
import 'package:wayhunter_mobile/core/network/session_api.dart';
import 'package:wayhunter_mobile/features/advertisements/data/home_advertisements_api.dart';
import 'package:wayhunter_mobile/features/home/domain/home_dashboard.dart';
import 'package:wayhunter_mobile/features/traveller/planning/domain/trip_plan.dart';
import 'package:wayhunter_mobile/features/wallet/domain/repositories/wallet_reader.dart';
import 'package:wayhunter_mobile/shared/domain/models/coordinates.dart';

/// One adapter per authenticated Home session.
class HomeDashboardApi {
  HomeDashboardApi(this._api);

  final SessionApi _api;
  Future<HomeDashboard>? _pending;
  static const _invalid = ApiException(ApiError.invalidResponse);

  Future<HomeDashboard> read() =>
      _pending ??= _read().whenComplete(() => _pending = null);

  Future<HomeDashboard> _read() async {
    final dto = _object(
      await _api.request(ApiMethod.get, const [
        'api',
        'mobile',
        'home',
      ], expectedSuccessStatus: 200),
    );
    final profile = _object(dto['profile']);
    final owner = _id(profile, 'userId');
    if (owner.toLowerCase() != _api.owner?.toLowerCase()) {
      throw const ApiException(ApiError.forbidden);
    }
    return HomeDashboard(
      profile: (
        userId: owner,
        displayName: _text(profile, 'displayName'),
        bio: _optional<String>(profile, 'bio'),
      ),
      wallet: dto['wallet'] == null ? null : _wallet(_object(dto['wallet'])),
      trips: _list(dto, 'upcomingTrips', _trip),
      games: _list(dto, 'availableGames', _game),
      approvedPlaces: _list(dto, 'approvedHunterPlaces', _place),
      homeBanners: _ads(
        dto,
        'homeBanners',
        HomeAdvertisementPlacement.homeBanner,
      ),
      sponsoredPlaces: _ads(
        dto,
        'sponsoredPois',
        HomeAdvertisementPlacement.sponsoredPoi,
      ),
    );
  }

  static LiveWalletBalance _wallet(Map<String, Object?> dto) => (
    posted: _field<int>(dto, 'postedCoins'),
    reserved: _field<int>(dto, 'reservedCoins'),
    spendable: _field<int>(dto, 'spendableCoins'),
    lifetimeEarned: _field<int>(dto, 'lifetimeEarnedCoins'),
  );

  static HomeTripSummary _trip(Map<String, Object?> dto) {
    final start = parseTripDate(_field<String>(dto, 'startDate'));
    final end = parseTripDate(_field<String>(dto, 'endDate'));
    final stops = _field<int>(dto, 'stopCount');
    if (start == null || end == null || end.isBefore(start) || stops < 0) {
      throw _invalid;
    }
    return (
      id: _routableId(dto['tripPlanId']),
      name: _text(dto, 'name'),
      startDate: start,
      endDate: end,
      stopCount: stops,
    );
  }

  static HomeGameSummary _game(Map<String, Object?> dto) {
    final duration = _optional<int>(dto, 'durationMinutes');
    final expiry = _optional<String>(dto, 'expiresAtUtc');
    if (duration != null && duration <= 0) throw _invalid;
    return (
      id: _routableId(dto['gameId']),
      title: _optional<String>(dto, 'title'),
      description: _optional<String>(dto, 'description'),
      durationMinutes: duration,
      expiresAt: expiry == null ? null : decodeApiUtc(expiry),
    );
  }

  static HomePlaceSummary _place(Map<String, Object?> dto) {
    final latitude = _field<num>(dto, 'latitude');
    final longitude = _field<num>(dto, 'longitude');
    if (!validCoordinates(latitude, longitude)) throw _invalid;
    return (
      id: _id(dto, 'submissionId'),
      name: _text(dto, 'placeName'),
      district: _text(dto, 'district'),
      latitude: latitude,
      longitude: longitude,
    );
  }

  static List<HomeAdvertisement> _ads(
    Map<String, Object?> dto,
    String key,
    HomeAdvertisementPlacement placement,
  ) => List.unmodifiable(
    _field<List<Object?>>(dto, key)
        .map((item) => HomeAdvertisement.eligible(item, placement: placement))
        .nonNulls,
  );

  static List<T> _list<T>(
    Map<String, Object?> dto,
    String key,
    T Function(Map<String, Object?>) decode,
  ) => List.unmodifiable(
    _field<List<Object?>>(dto, key).map((item) => decode(_object(item))),
  );

  static Map<String, Object?> _object(Object? value) {
    if (value is Map<String, Object?>) return value;
    throw _invalid;
  }

  static T _field<T>(Map<String, Object?> dto, String key) {
    final value = dto[key];
    if (value is T) return value;
    throw _invalid;
  }

  static T? _optional<T>(Map<String, Object?> dto, String key) {
    final value = dto[key];
    if (value == null || value is T) return value as T?;
    throw _invalid;
  }

  static String _text(Map<String, Object?> dto, String key) {
    final value = _field<String>(dto, key);
    if (value.trim().isEmpty) throw _invalid;
    return value;
  }

  static String _id(Map<String, Object?> dto, String key) {
    final id = _field<String>(dto, key);
    if (!isApiGuid(id)) throw _invalid;
    return id;
  }

  static String? _routableId(Object? value) =>
      value is String && isApiGuid(value) ? value : null;
}
