import 'package:wayhunter_mobile/core/auth/session_controller.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/network/session_api.dart';

class ModuleRanking {
  const ModuleRanking(this.name, this.position, this.score);
  final String name;
  final int position;
  final int score;
}

class ModuleLeaderboardApi {
  ModuleLeaderboardApi(ApiClient api, SessionController session)
      : _api = SessionApi(api, session);
  final SessionApi _api;

  Future<List<ModuleRanking>> read(String module) async {
    if (!const {'hunter', 'game'}.contains(module)) {
      throw const ApiException(ApiError.rejected);
    }
    final result = await _api.request(ApiMethod.get,
        ['api', 'mobile', 'leaderboards', module]);
    if (result is! List) throw const ApiException(ApiError.invalidResponse);
    return result.map((row) {
      if (row case {'displayName': final String name,
          'position': final int position, 'score': final int score}) {
        return ModuleRanking(name, position, score);
      }
      throw const ApiException(ApiError.invalidResponse);
    }).toList();
  }
}
