import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:wayhunter_mobile/core/auth/access_token_source.dart';

enum ApiMethod { get, post, put, delete }

enum ApiError {
  unavailable,
  timeout,
  network,
  unauthorized,
  forbidden,
  notFound,
  conflict,
  server,
  rejected,
  invalidResponse,
}

class ApiException implements Exception {
  const ApiException(
    this.kind, {
    this.statusCode,
    this.retryAfterSeconds,
    this.apiCode,
    this.apiMessage,
  });

  final ApiError kind;
  final int? statusCode;
  final int? retryAfterSeconds;
  final String? apiCode;
  final String? apiMessage;

  @override
  String toString() => 'ApiException(${kind.name}, status: $statusCode)';
}

class TransportRequest {
  const TransportRequest(
    this.method,
    this.uri,
    this.headers,
    this.body, {
    this.rawBody,
  });

  final ApiMethod method;
  final Uri uri;
  final Map<String, String> headers;
  final String? body;
  final List<int>? rawBody;
}

class TransportResponse {
  const TransportResponse(this.statusCode, this.bodyBytes, {this.retryAfter});

  final int statusCode;
  final List<int> bodyBytes;
  final String? retryAfter;
}

class TransportFailure implements Exception {
  const TransportFailure();
}

abstract interface class HttpTransport {
  Future<TransportResponse> send(TransportRequest request);
}

class ApiClient {
  ApiClient({
    required Uri? baseUrl,
    required HttpTransport transport,
    required AccessTokenSource tokens,
    bool allowEmulatorHttp = false,
    Duration timeout = const Duration(seconds: 15),
    void Function() Function()? captureUnauthorizedHandler,
  }) : _baseUrl = validatedBaseUrl(
         baseUrl,
         allowEmulatorHttp: allowEmulatorHttp,
       ),
       _transport = transport,
       _tokens = tokens,
       _timeout = timeout,
       _captureUnauthorizedHandler = captureUnauthorizedHandler;

  final Uri? _baseUrl;
  final HttpTransport _transport;
  final AccessTokenSource _tokens;
  final Duration _timeout;
  final void Function() Function()? _captureUnauthorizedHandler;

  /// Feature adapters supply exact path segments and decode the returned JSON.
  /// A null result represents an empty response or a JSON null.
  Future<Object?> request(
    ApiMethod method,
    List<String> path, {
    Map<String, String>? query,
    Object? jsonBody,
    List<int>? rawBody,
    String? rawContentType,
    bool requiresSession = false,
    String? ifMatch,
    String? idempotencyKey,
    int? expectedSuccessStatus,
    void Function(int statusCode)? onSuccessStatus,
    Duration? timeout,
    String? binaryResponseType,
    int? maximumResponseBytes,
  }) async {
    final baseUrl = _baseUrl;
    if (baseUrl == null) throw const ApiException(ApiError.unavailable);
    if (path.isEmpty || path.any(_invalidSegment)) {
      throw ArgumentError('Invalid API path segments.');
    }
    final uri = baseUrl.replace(
      pathSegments: [
        ...baseUrl.pathSegments.where((segment) => segment.isNotEmpty),
        ...path,
      ],
      queryParameters: query,
    );
    if (binaryResponseType != null &&
        (method != ApiMethod.get ||
            !requiresSession ||
            maximumResponseBytes == null ||
            maximumResponseBytes <= 0 ||
            maximumResponseBytes > 16 * 1024 * 1024 ||
            !const {
              'image/jpeg',
              'image/png',
              'video/mp4',
            }.contains(binaryResponseType))) {
      throw ArgumentError('Invalid binary response configuration.');
    }

    final headers = <String, String>{
      'Accept': binaryResponseType ?? 'application/json',
    };

    if (binaryResponseType != null) {
      headers['Cache-Control'] = 'no-store';
    }
    if (ifMatch != null) {
      if (_strongEntityTag.stringMatch(ifMatch) != ifMatch) {
        throw ArgumentError('If-Match requires a single strong entity tag.');
      }
      headers['If-Match'] = ifMatch;
    }
    if (idempotencyKey != null) {
      if (!isValidIdempotencyKey(idempotencyKey)) {
        throw ArgumentError(
          'Idempotency-Key requires 1–128 printable ASCII characters.',
        );
      }
      headers['Idempotency-Key'] = idempotencyKey;
    }
    if (jsonBody != null && rawBody != null) {
      throw ArgumentError('JSON and raw request bodies cannot be combined.');
    }
    final body = jsonBody == null ? null : jsonEncode(jsonBody);
    if (body != null) {
      headers['Content-Type'] = 'application/json; charset=utf-8';
    } else if (rawBody != null) {
      if (rawContentType == null || rawContentType.trim().isEmpty) {
        throw ArgumentError('Raw request content type is required.');
      }
      headers['Content-Type'] = rawContentType;
    }
    void Function()? onUnauthorized;
    if (requiresSession) {
      final token = _tokens.accessToken;
      if (token == null) throw const ApiException(ApiError.unauthorized);
      headers['Authorization'] = 'Bearer $token';
      onUnauthorized = _captureUnauthorizedHandler?.call();
    }

    final TransportResponse response;
    try {
      response = await _transport
          .send(TransportRequest(method, uri, headers, body, rawBody: rawBody))
          .timeout(timeout ?? _timeout);
    } on TimeoutException {
      throw const ApiException(ApiError.timeout);
    } on TransportFailure {
      throw const ApiException(ApiError.network);
    }

    final status = response.statusCode;
    if (status == 401) onUnauthorized?.call();
    if (status < 200 || status >= 300) {
      final kind = switch (status) {
        401 => ApiError.unauthorized,
        403 => ApiError.forbidden,
        404 => ApiError.notFound,
        409 => ApiError.conflict,
        >= 500 && < 600 => ApiError.server,
        _ => ApiError.rejected,
      };
      String? apiCode;
      String? apiMessage;
      try {
        final decoded = jsonDecode(utf8.decode(response.bodyBytes));
        if (decoded is Map<String, Object?>) {
          final code = decoded['code'];
          final message = decoded['message'];
          if (code is String && code.trim().isNotEmpty) {
            final cleanCode = code.trim();
            apiCode = cleanCode.length > 80
                ? cleanCode.substring(0, 80)
                : cleanCode;
          }
          if (message is String && message.trim().isNotEmpty) {
            final cleanMessage = message.trim().replaceAll(
              RegExp(r'[\r\n\t]+'),
              ' ',
            );
            apiMessage = cleanMessage.length > 240
                ? cleanMessage.substring(0, 240)
                : cleanMessage;
          }
        }
      } on FormatException {
        // Keep the HTTP status fallback when the server response isn't JSON.
      }
      throw ApiException(
        kind,
        statusCode: status,
        retryAfterSeconds: status == 429
            ? _retryAfterSeconds(response.retryAfter)
            : null,
        apiCode: apiCode,
        apiMessage: apiMessage,
      );
    }
    if (expectedSuccessStatus != null && status != expectedSuccessStatus) {
      throw ApiException(ApiError.invalidResponse, statusCode: status);
    }
    onSuccessStatus?.call(status);
    if (binaryResponseType != null) {
      if (status != 200 ||
          response.bodyBytes.isEmpty ||
          response.bodyBytes.length > maximumResponseBytes!) {
        throw ApiException(ApiError.invalidResponse, statusCode: status);
      }

      return Uint8List.fromList(response.bodyBytes);
    }

    if (response.bodyBytes.isEmpty || status == 204) return null;
    try {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw ApiException(ApiError.invalidResponse, statusCode: status);
    }
  }

  static Uri? validatedBaseUrl(Uri? url, {bool allowEmulatorHttp = false}) {
    if (url == null ||
        (url.scheme != 'https' &&
            !(allowEmulatorHttp &&
                url.scheme == 'http' &&
                url.host == '10.0.2.2')) ||
        url.host.isEmpty ||
        url.userInfo.isNotEmpty ||
        url.hasQuery ||
        url.hasFragment ||
        url.pathSegments
            .where((segment) => segment.isNotEmpty)
            .any(_invalidSegment)) {
      return null;
    }
    return url;
  }

  static bool isValidIdempotencyKey(String key) =>
      key.isNotEmpty &&
      key.length <= 128 &&
      key.codeUnits.every((code) => code >= 0x21 && code <= 0x7e);

  static int? _retryAfterSeconds(String? header) {
    final value = header?.trim();
    if (value == null || !_delaySeconds.hasMatch(value)) return null;
    final seconds = int.tryParse(value);
    return seconds != null && seconds > 0 && seconds <= 0x7fffffff
        ? seconds
        : null;
  }

  static bool _invalidSegment(String segment) =>
      segment.isEmpty ||
      segment == '.' ||
      segment == '..' ||
      RegExp(r'[/\\%\x00-\x20\x7F]').hasMatch(segment);

  static final _strongEntityTag = RegExp(r'^"[\x21\x23-\x7e]*"$');
  static final _delaySeconds = RegExp(r'^[0-9]+$');
}
