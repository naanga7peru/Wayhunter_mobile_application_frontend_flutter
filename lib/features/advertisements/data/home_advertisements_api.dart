import 'package:wayhunter_mobile/core/auth/session_controller.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/network/session_api.dart';
import 'package:wayhunter_mobile/features/profile/data/my_profile_api.dart';

enum HomeAdvertisementPlacement {
  homeBanner(1, 'HomeBanner'),
  sponsoredPoi(2, 'SponsoredPoi');

  const HomeAdvertisementPlacement(this.value, this.queryValue);
  final int value;
  final String queryValue;
}

class HomeAdvertisement {
  const HomeAdvertisement({
    required this.id,
    required this.title,
    required this.imageUrl,
    required this.destinationUrl,
    required this.startAtUtc,
    required this.endAtUtc,
    this.placement = HomeAdvertisementPlacement.homeBanner,
  });

  final String id;
  final String title;
  final Uri? imageUrl;
  final Uri? destinationUrl;
  final DateTime startAtUtc;
  final DateTime endAtUtc;
  final HomeAdvertisementPlacement placement;

  static HomeAdvertisement? eligible(
    Object? json, {
    HomeAdvertisementPlacement placement =
        HomeAdvertisementPlacement.homeBanner,
  }) {
    if (json case {
      'id': final String id,
      'title': final String title,
      'startAtUtc': final String start,
      'endAtUtc': final String end,
      'isEnabled': true,
      'placement': final int placementValue,
      'status': 1,
    } when placementValue == placement.value) {
      final from = DateTime.tryParse(start);
      final to = DateTime.tryParse(end);
      if (id.isEmpty ||
          title.trim().isEmpty ||
          from?.isUtc != true ||
          to?.isUtc != true ||
          !to!.isAfter(from!)) {
        return null;
      }
      final fields = json as Map;
      final image = fields['imageUrl'];
      final destination = fields['destinationUrl'];
      return HomeAdvertisement(
        id: id,
        title: title,
        imageUrl: image is String ? safePublicHttpsUrl(image) : null,
        destinationUrl: destination is String
            ? safePublicHttpsUrl(destination)
            : null,
        startAtUtc: from,
        endAtUtc: to,
        placement: placement,
      );
    }
    return null;
  }
}

class HomeAdvertisementsApi {
  HomeAdvertisementsApi(this._api, this._session);

  final ApiClient _api;
  final SessionController _session;

  final _pending =
      <
        HomeAdvertisementPlacement,
        ({SessionState session, Future<List<HomeAdvertisement>> response})
      >{};

  bool uses(ApiClient api, SessionController session) =>
      identical(_api, api) && identical(_session, session);

  Future<List<HomeAdvertisement>> read() =>
      _readPlacement(HomeAdvertisementPlacement.homeBanner);

  Future<List<HomeAdvertisement>> readSponsored() =>
      _readPlacement(HomeAdvertisementPlacement.sponsoredPoi);

  Future<List<HomeAdvertisement>> _readPlacement(
    HomeAdvertisementPlacement placement,
  ) async {
    final state = _session.state;
    final api = SessionApi(_api, _session);
    if (!api.isCurrent || _session.currentSessionRejected) {
      throw const ApiException(ApiError.unauthorized);
    }
    final pending = _pending[placement];
    if (pending != null && identical(pending.session, state)) {
      return pending.response;
    }
    late final Future<List<HomeAdvertisement>> response;
    response = _read(api, placement).whenComplete(() {
      if (identical(_pending[placement]?.response, response)) {
        _pending.remove(placement);
      }
    });
    _pending[placement] = (session: state, response: response);
    return response;
  }

  Future<List<HomeAdvertisement>> _read(
    SessionApi api,
    HomeAdvertisementPlacement placement,
  ) async {
    final response = await api.request(
      ApiMethod.get,
      ['api', 'mobile', 'advertisements', 'active'],
      query: {'placement': placement.queryValue},
    );
    if (_session.currentSessionRejected) {
      throw const ApiException(ApiError.unauthorized);
    }
    if (response is! List<Object?>) {
      throw const ApiException(ApiError.invalidResponse);
    }
    return response
        .map((item) => HomeAdvertisement.eligible(item, placement: placement))
        .nonNulls
        .toList(growable: false);
  }
}
