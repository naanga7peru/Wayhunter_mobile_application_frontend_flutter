import 'package:wayhunter_mobile/core/auth/session_controller.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/network/session_api.dart';

class MyPasswordApi {
  MyPasswordApi(ApiClient api, SessionController session)
      : _api = SessionApi(api, session), _session = session;
  final SessionApi _api;
  final SessionController _session;

  Future<void> change(String current, String next, String confirm) async {
    await _api.request(ApiMethod.put,
        const ['api', 'mobile', 'identity', 'me', 'password'],
        body: {
          'currentPassword': current,
          'newPassword': next,
          'confirmPassword': confirm,
        });
    await _session.expire();
  }
}
