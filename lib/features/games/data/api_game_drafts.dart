import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:wayhunter_mobile/core/configuration/release_feature_policy.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/network/api_dto.dart';
import 'package:wayhunter_mobile/core/network/session_api.dart';
import 'package:wayhunter_mobile/features/games/domain/game_draft.dart';

const _liveGameDraftMutationsRequested = bool.fromEnvironment(
  'WAYHUNTER_ENABLE_LIVE_GAME_DRAFT_MUTATIONS',
);

bool get enableLiveGameDraftMutations => releaseFeatureEnabled(
  releaseBuild: kReleaseMode,
  requested: _liveGameDraftMutationsRequested,
);

/// HTTP contract adapter. The Creator demo has no dependency on this adapter.
class ApiGameDrafts {
  ApiGameDrafts(this._api, {bool? mutationsEnabled})
    : mutationsEnabled = releaseFeatureEnabled(
        releaseBuild: kReleaseMode,
        requested: mutationsEnabled ?? _liveGameDraftMutationsRequested,
      );

  final SessionApi _api;
  final bool mutationsEnabled;
  static const _base = ['api', 'mobile', 'games', 'drafts'];
  static const _invalid = ApiException(ApiError.invalidResponse);

  Future<ServerGameDraft> create(
    GameDraftInput input, {
    required String idempotencyKey,
  }) async {
    _requireMutations();
    if (!input.isValid || !ApiClient.isValidIdempotencyKey(idempotencyKey)) {
      throw const ApiException(ApiError.rejected);
    }
    return _decode(
      await _api.request(
        ApiMethod.post,
        _base,
        body: input.toJson(),
        idempotencyKey: idempotencyKey,
        expectedSuccessStatus: 201,
      ),
    );
  }

  Future<ServerGameDraft> read(String id) async => _decode(
    await _api.request(ApiMethod.get, [
      ..._base,
      _id(id),
    ], expectedSuccessStatus: 200),
    expectedId: id,
  );

  Future<ServerGameDraft> update(
    String id,
    GameDraftInput input, {
    required String? revision,
  }) async {
    _requireMutations();
    if (!input.isValid || !_validRevision(revision)) {
      throw const ApiException(ApiError.rejected);
    }
    return _decode(
      await _api.request(
        ApiMethod.put,
        [..._base, _id(id)],
        body: input.toJson(),
        ifMatch: revision == null ? null : '"$revision"',
        expectedSuccessStatus: 200,
      ),
      expectedId: id,
    );
  }

  Future<void> delete(String id) async {
    _requireMutations();
    await _api.request(ApiMethod.delete, [
      ..._base,
      _id(id),
    ], expectedSuccessStatus: 204);
  }

  Future<GameReviewReceipt> submitForReview(
    String id, {
    String? revision,
  }) async {
    _requireMutations();
    if (!_validRevision(revision)) throw const ApiException(ApiError.rejected);
    final response = await _api.request(
      ApiMethod.post,
      [..._base, _id(id), 'submit'],
      ifMatch: revision == null ? null : '"$revision"',
      expectedSuccessStatus: 200,
    );
    if (response
        case {
          'gameId': final String gameId,
          'creatorUserId': final String creator,
          'creatorNameSnapshot': final String creatorName,
          'gameTitle': final String title,
          'submittedAtUtc': final String submitted,
        }
        when _sameId(gameId, id) &&
            creator.toLowerCase() == _api.owner?.toLowerCase() &&
            creatorName.trim().isNotEmpty &&
            title.trim().isNotEmpty) {
      return (
        gameId: gameId,
        creatorUserId: creator,
        creatorNameSnapshot: creatorName,
        gameTitle: title,
        submittedAt: decodeApiUtc(submitted),
      );
    }
    throw _invalid;
  }

  Future<String> reserveCreatorPicture(String gameId, int stepNumber) async {
    _requireMutations();

    if (stepNumber <= 0) {
      throw const ApiException(ApiError.rejected);
    }

    final response = await _api.request(ApiMethod.post, [
      ..._base,
      _id(gameId),
      'stages',
      stepNumber.toString(),
      'pictures',
      'reservations',
    ], expectedSuccessStatus: 200);

    if (response case {
      'reservationId': final String reservationId,
      'expiresAtUtc': final String expiresAt,
    } when isApiGuid(reservationId)) {
      final expiry = DateTime.tryParse(expiresAt);

      if (expiry != null && expiry.isAfter(DateTime.now().toUtc())) {
        return reservationId;
      }
    }

    throw _invalid;
  }

  Future<String> uploadCreatorPicture(
    String gameId,
    int stepNumber,
    String reservationId,
    List<int> jpegBytes,
  ) async {
    _requireMutations();

    if (stepNumber <= 0 ||
        jpegBytes.length < 4 ||
        jpegBytes.length > 12 * 1024 * 1024 ||
        jpegBytes[0] != 255 ||
        jpegBytes[1] != 216 ||
        jpegBytes[2] != 255) {
      throw const ApiException(ApiError.rejected);
    }

    final boundary = 'wayhunter-${DateTime.now().microsecondsSinceEpoch}';

    final multipart = <int>[
      ...utf8.encode(
        '--$boundary\r\n'
        'Content-Disposition: form-data; '
        'name="file"; filename="creator-picture.jpg"\r\n'
        'Content-Type: image/jpeg\r\n\r\n',
      ),
      ...jpegBytes,
      ...utf8.encode('\r\n--$boundary--\r\n'),
    ];

    final response = await _api.request(
      ApiMethod.post,
      [
        ..._base,
        _id(gameId),
        'stages',
        stepNumber.toString(),
        'pictures',
        'reservations',
        _id(reservationId),
      ],
      rawBody: multipart,
      rawContentType: 'multipart/form-data; boundary=$boundary',
      timeout: const Duration(minutes: 4),
      expectedSuccessStatus: 200,
    );

    if (response case {
      'mediaId': final String mediaId,
      'verified': true,
    } when isApiGuid(mediaId)) {
      return mediaId;
    }

    throw _invalid;
  }

  void _requireMutations() {
    if (!mutationsEnabled) throw const ApiException(ApiError.unavailable);
  }

  static String _id(String id) {
    if (!isApiGuid(id)) throw const ApiException(ApiError.notFound);
    return id;
  }

  static bool _sameId(String left, String right) =>
      left.toLowerCase() == right.toLowerCase();

  static bool _validRevision(String? value) {
    if (value == null) return true;
    try {
      return value.isNotEmpty && base64Encode(base64Decode(value)) == value;
    } on FormatException {
      return false;
    }
  }

  static ServerGameDraft _decode(Object? value, {String? expectedId}) {
    if (value
        case {
          'gameId': final String id,
          'title': final String? title,
          'description': final String? description,
          'durationMinutes': final int? duration,
          'status': 'Draft',
          'stages': final List<Object?> rawStages,
          'revision': final String? revision,
        }
        when isApiGuid(id) &&
            (expectedId == null || _sameId(id, expectedId)) &&
            _validRevision(revision)) {
      final stages = <GameDraftStage>[];
      final map = value as Map<String, Object?>;
      final lat = map['latitude'], lon = map['longitude'];
      if ((lat == null) != (lon == null) ||
          (lat != null && (lat is! num || !lat.isFinite || lat.abs() > 90)) ||
          (lon != null && (lon is! num || !lon.isFinite || lon.abs() > 180))) {
        throw _invalid;
      }
      if (map['district'] != null && map['district'] is! String) throw _invalid;
      for (final item in rawStages) {
        if (item
            case {
              'stepNumber': final int step,
              'textHint': final String? hint,
              'photoMediaId': final String? photo,
            }
            when step > 0 &&
                step <= GameDraftInput.maxInt32 &&
                (stages.isEmpty || step > stages.last.stepNumber)) {
          stages.add(GameDraftStage(step, textHint: hint, photoMediaId: photo));
        } else {
          throw _invalid;
        }
      }
      return (
        id: id,
        title: title,
        description: description,
        district: map['district'] as String?,
        latitude: (lat as num?)?.toDouble(),
        longitude: (lon as num?)?.toDouble(),
        durationMinutes: duration,
        stages: List.unmodifiable(stages),
        revision: revision,
      );
    }
    throw _invalid;
  }
}
