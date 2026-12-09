import 'dart:convert';
import 'dart:typed_data';

import 'package:wayhunter_mobile/core/auth/session_controller.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/network/session_api.dart';

class MyAvatarApi {
  MyAvatarApi(ApiClient api, SessionController session)
      : _api = SessionApi(api, session);
  final SessionApi _api;
  static const _path = ['api', 'mobile', 'identity', 'me', 'avatar'];

  Future<Uint8List?> read() async {
    final response = await _api.request(ApiMethod.get, _path);
    if (response == null) return null;
    if (response case {'contentType': 'image/png', 'base64': final String encoded}) {
      try {
        return base64Decode(encoded);
      } on FormatException {
        throw const ApiException(ApiError.invalidResponse);
      }
    }
    throw const ApiException(ApiError.invalidResponse);
  }

  Future<void> update({required String contentType, required Uint8List bytes}) async {
    if (!const {'image/jpeg', 'image/png', 'image/webp'}.contains(contentType) ||
        bytes.isEmpty || bytes.length > 512 * 1024) {
      throw const ApiException(ApiError.rejected);
    }
    await _api.request(ApiMethod.put, _path,
        body: {'contentType': contentType, 'base64': base64Encode(bytes)});
  }
}
