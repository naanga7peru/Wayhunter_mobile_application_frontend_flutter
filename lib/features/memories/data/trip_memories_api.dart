import 'dart:typed_data';

import 'package:wayhunter_mobile/core/auth/session_controller.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/network/session_api.dart';
import 'package:wayhunter_mobile/features/memories/domain/trip_memory.dart';
import 'package:wayhunter_mobile/features/traveller/planning/domain/trip_plan.dart';

class TripMemoriesApi {
  TripMemoriesApi(ApiClient api, this._controller)
    : _session = SessionApi(api, _controller);

  final SessionController _controller;
  final SessionApi _session;

  String? get owner => _session.owner;
  bool get isCurrentAccount =>
      _session.isCurrent && !_controller.currentSessionRejected;

  Future<List<TripMemory>> list(String tripId) async {
    final response = await _request(ApiMethod.get, tripId, []);
    if (response is! List<Object?>) {
      throw const ApiException(ApiError.invalidResponse);
    }
    return response
        .map((item) => _decode(item, expectedTripId: tripId))
        .toList(growable: false);
  }

  Future<TripMemory> get(String tripId, String memoryId) async => _decode(
    await _request(ApiMethod.get, tripId, [memoryId]),
    expectedTripId: tripId,
    expectedMemoryId: memoryId,
  );

  Future<TripMemory> create(
    String tripId, {
    required String operationId,
    required String caption,
    String? tripStopId,
  }) async {
    if (!isMemoryGuid(operationId) ||
        (tripStopId != null && !isMemoryGuid(tripStopId))) {
      throw const ApiException(ApiError.notFound);
    }
    final memory = _decode(
      await _request(ApiMethod.post, tripId, [], {
        'operationId': operationId,
        'tripStopId': tripStopId,
        'caption': caption,
        'visibility': TripMemoryVisibility.private.wireValue,
      }),
      expectedTripId: tripId,
    );
    if (memory.caption != caption.trim() ||
        memory.tripStopId?.toLowerCase() != tripStopId?.toLowerCase() ||
        memory.visibility != TripMemoryVisibility.private) {
      throw const ApiException(ApiError.invalidResponse);
    }
    return memory;
  }

  Future<void> delete(String tripId, String memoryId) async {
    await _request(ApiMethod.delete, tripId, [memoryId]);
  }

  Future<void> uploadDirect(
    String tripId, {
    required String memoryId,
    required String operationId,
    required String contentType,
    required List<int> bytes,
  }) async {
    _requireAccount();
    if (!isTripPlanId(tripId) ||
        !isMemoryGuid(memoryId) ||
        !isMemoryGuid(operationId) ||
        bytes.isEmpty ||
        !const {'image/jpeg', 'image/png', 'video/mp4'}.contains(contentType)) {
      throw const ApiException(ApiError.rejected);
    }
    final result = await _session.request(
      ApiMethod.post,
      [
        'api',
        'mobile',
        'trips',
        tripId,
        'memories',
        memoryId,
        'media',
        'direct',
      ],
      query: {'operationId': operationId},
      rawBody: bytes,
      rawContentType: contentType,
      timeout: const Duration(minutes: 3),
    );
    _requireAccount();
    if (result is! Map<String, Object?> ||
        result['contentType'] != contentType ||
        result['contentLength'] != bytes.length) {
      throw const ApiException(ApiError.invalidResponse);
    }
  }

  Future<Uint8List> downloadMedia(String tripId, TripMemory memory) async {
    _requireAccount();

    if (!isTripPlanId(tripId) ||
        !isMemoryGuid(memory.id) ||
        memory.tripPlanId.toLowerCase() != tripId.toLowerCase()) {
      throw const ApiException(ApiError.notFound);
    }

    final media = memory.media;

    if (media == null) {
      throw const ApiException(ApiError.notFound);
    }

    final maximum = switch (media.contentType) {
      'image/jpeg' || 'image/png' => 5 * 1024 * 1024,
      'video/mp4' => 16 * 1024 * 1024,
      _ => 0,
    };

    if (maximum == 0 ||
        media.contentLength <= 0 ||
        media.contentLength > maximum) {
      throw const ApiException(ApiError.invalidResponse);
    }

    final result = await _session.request(
      ApiMethod.get,
      ['api', 'mobile', 'trips', tripId, 'memories', memory.id, 'media'],
      binaryResponseType: media.contentType,
      maximumResponseBytes: maximum,
      expectedSuccessStatus: 200,
      timeout: const Duration(seconds: 90),
    );

    _requireAccount();

    if (result is! Uint8List ||
        result.length != media.contentLength ||
        !_matchesMediaSignature(media.contentType, result)) {
      throw const ApiException(ApiError.invalidResponse);
    }

    return result;
  }

  static bool _matchesMediaSignature(String type, Uint8List bytes) {
    bool matches(List<int> signature, [int offset = 0]) {
      if (bytes.length < offset + signature.length) {
        return false;
      }

      for (var i = 0; i < signature.length; i++) {
        if (bytes[offset + i] != signature[i]) {
          return false;
        }
      }

      return true;
    }

    return switch (type) {
      'image/jpeg' =>
        bytes.length >= 5 &&
            matches(const [255, 216, 255]) &&
            matches(const [255, 217], bytes.length - 2),

      'image/png' =>
        bytes.length >= 45 && matches(const [137, 80, 78, 71, 13, 10, 26, 10]),

      'video/mp4' =>
        bytes.length >= 24 && matches(const [102, 116, 121, 112], 4),

      _ => false,
    };
  }

  Future<Object?> _request(
    ApiMethod method,
    String tripId,
    List<String> tail, [
    Object? body,
  ]) async {
    _requireAccount();
    if (!isTripPlanId(tripId) || tail.any((id) => !isMemoryGuid(id))) {
      throw const ApiException(ApiError.notFound);
    }
    final result = await _session.request(
      method,
      ['api', 'mobile', 'trips', tripId, 'memories', ...tail],
      body: body,
      onSuccessStatus: method == ApiMethod.post ? _validateCreateStatus : null,
    );
    _requireAccount();
    return result;
  }

  void _requireAccount() {
    if (!isCurrentAccount) throw const ApiException(ApiError.unauthorized);
  }

  static void _validateCreateStatus(int status) {
    if (status != 200 && status != 201) {
      throw ApiException(ApiError.invalidResponse, statusCode: status);
    }
  }

  static TripMemory _decode(
    Object? value, {
    required String expectedTripId,
    String? expectedMemoryId,
  }) {
    final memory = TripMemory.fromJson(value);
    if (memory.tripPlanId.toLowerCase() != expectedTripId.toLowerCase() ||
        (expectedMemoryId != null &&
            memory.id.toLowerCase() != expectedMemoryId.toLowerCase())) {
      throw const ApiException(ApiError.invalidResponse);
    }
    return memory;
  }
}
