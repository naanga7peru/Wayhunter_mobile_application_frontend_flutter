import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:wayhunter_mobile/core/network/api_client.dart';

class PackageHttpTransport implements HttpTransport {
  PackageHttpTransport(this._client);

  final http.Client _client;

  @override
  Future<TransportResponse> send(TransportRequest request) async {
    final isLoginRequest =
        request.method == ApiMethod.post &&
        request.uri.path == '/api/mobile/identity/login';
    final outgoing =
        http.Request(request.method.name.toUpperCase(), request.uri)
          ..followRedirects = false
          ..headers.addAll(request.headers);
    if (request.rawBody case final rawBody?) {
      outgoing.bodyBytes = rawBody;
    } else if (request.body case final body?) {
      outgoing.body = body;
    }
    final pendingLog = kDebugMode && isLoginRequest
        ? Timer(const Duration(seconds: 14), () {
            debugPrint(
              'Wayhunter API POST /api/mobile/identity/login has no response after 14s.',
            );
          })
        : null;
    try {
      final response = await http.Response.fromStream(
        await _client.send(outgoing),
      );
      pendingLog?.cancel();
      if (kDebugMode && isLoginRequest) {
        debugPrint(
          'Wayhunter API POST /api/mobile/identity/login -> HTTP ${response.statusCode}',
        );
      }
      return TransportResponse(
        response.statusCode,
        response.bodyBytes,
        retryAfter: response.headers['retry-after'],
      );
    } on http.ClientException catch (error) {
      pendingLog?.cancel();
      if (kDebugMode && isLoginRequest) {
        debugPrint(
          'Wayhunter API POST /api/mobile/identity/login transport failure: ${_safeTransportMessage(error.message)}; ${_transportFailureDetails(error)}',
        );
      }
      throw const TransportFailure();
    } finally {
      pendingLog?.cancel();
    }
  }
}

String _transportFailureDetails(http.ClientException error) {
  final details = ['type=${error.runtimeType}'];
  if (error case final SocketException socketError) {
    details.add('socket=true');
    final code = socketError.osError?.errorCode;
    final address = socketError.address?.address;
    final port = socketError.port;
    if (code != null) details.add('osErrorCode=$code');
    if (address != null) details.add('address=$address');
    if (port != null) details.add('port=$port');
  } else {
    details.add('socket=false');
  }
  return details.join(', ');
}

String _safeTransportMessage(String message) {
  final safe = message
      .replaceAll(RegExp(r'[\r\n\t]+'), ' ')
      .replaceAll(
        RegExp(r'Bearer\s+\S+', caseSensitive: false),
        'Bearer <redacted>',
      )
      .replaceAll(
        RegExp(
          r'\b(password|token|secret|authorization)\s*[:=]\s*\S+',
          caseSensitive: false,
        ),
        r'$1=<redacted>',
      )
      .replaceAll(RegExp(r'\b[^\s@]+@[^\s@]+\.[^\s@]+\b'), '<redacted-email>');
  return safe.length <= 240 ? safe : safe.substring(0, 240);
}
