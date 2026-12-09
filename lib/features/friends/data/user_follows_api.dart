import 'package:wayhunter_mobile/core/auth/session_controller.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/network/session_api.dart';

class FollowPerson {
  const FollowPerson(this.id, this.name);
  final String id;
  final String name;
}

class FollowPage {
  const FollowPage(this.items, this.hasMore);
  final List<FollowPerson> items;
  final bool hasMore;
}

class PublicFollowProfile {
  const PublicFollowProfile(this.person, this.bio, this.avatarUrl, this.status);
  final FollowPerson person;
  final String? bio;
  final String? avatarUrl;
  final String status;
}

class UserFollowsApi {
  UserFollowsApi(ApiClient api, SessionController session)
      : _api = SessionApi(api, session);
  final SessionApi _api;
  static const _path = ['api', 'mobile', 'identity', 'follows'];

  FollowPage _page(Object? value) {
    if (value case {'items': final List items, 'hasMore': final bool more}) {
      final people = <FollowPerson>[];
      for (final item in items) {
        if (item case {'userId': final String id, 'displayName': final String name}) {
          people.add(FollowPerson(id, name));
        } else {
          throw const ApiException(ApiError.invalidResponse);
        }
      }
      return FollowPage(people, more);
    }
    throw const ApiException(ApiError.invalidResponse);
  }

  Future<FollowPage> list(String kind, {int page = 1}) async {
    if (!const {'followers', 'following', 'requests'}.contains(kind)) {
      throw const ApiException(ApiError.rejected);
    }
    return _page(await _api.request(ApiMethod.get, [..._path, kind],
        query: {'page': '$page'}));
  }

  Future<FollowPage> search(String query, {int page = 1}) async {
    final term = query.trim();
    if (term.length < 2 || term.length > 100) {
      throw const ApiException(ApiError.rejected);
    }
    return _page(await _api.request(ApiMethod.get, [..._path, 'search'],
        query: {'q': term, 'page': '$page'}));
  }

  Future<PublicFollowProfile> profile(String id) async {
    final value = await _api.request(ApiMethod.get, [..._path, 'profiles', id]);
    if (value case {'userId': final String userId,
      'displayName': final String name, 'followStatus': final String status}) {
      final fields = value as Map;
      return PublicFollowProfile(FollowPerson(userId, name),
          fields['bio'] as String?, fields['avatarUrl'] as String?, status);
    }
    throw const ApiException(ApiError.invalidResponse);
  }

  Future<void> follow(String id) async {
    await _api.request(ApiMethod.post, [..._path, 'outgoing', id]);
  }
  Future<void> unfollow(String id) async {
    await _api.request(ApiMethod.delete, [..._path, 'outgoing', id]);
  }
  Future<void> accept(String id) async {
    await _api.request(ApiMethod.post, [..._path, 'requests', id, 'accept']);
  }
  Future<void> decline(String id) async {
    await _api.request(ApiMethod.delete, [..._path, 'requests', id]);
  }
}
