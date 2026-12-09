import 'package:flutter/foundation.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/network/api_dto.dart';
import 'package:wayhunter_mobile/core/configuration/release_feature_policy.dart';
import 'package:wayhunter_mobile/core/network/session_api.dart';
import 'package:wayhunter_mobile/features/games/data/api_games_reader.dart';
import 'package:wayhunter_mobile/features/games/domain/game_attempt_recovery.dart';
import 'package:wayhunter_mobile/features/games/domain/games_reader.dart';

const _liveGameAttemptWritesRequested = bool.fromEnvironment(
  'WAYHUNTER_ENABLE_LIVE_GAME_ATTEMPT_WRITES',
);

bool get enableLiveGameAttemptWrites => releaseFeatureEnabled(
  releaseBuild: kReleaseMode,
  requested: _liveGameAttemptWritesRequested,
);

enum GameAttemptAvailability { liveDisabled, liveUnavailable }

/// Recovery uses only authenticated owner history. This adapter has no write
/// transport, including in builds that request live attempt support.
class GameAttemptAdapter {
  GameAttemptAdapter(this._reader, {bool? liveWritesRequested})
    : liveWritesRequested = releaseFeatureEnabled(
        releaseBuild: kReleaseMode,
        requested: liveWritesRequested ?? _liveGameAttemptWritesRequested,
      );

  final GamesReader _reader;
  final bool liveWritesRequested;

  GameAttemptAvailability get availability => liveWritesRequested
      ? GameAttemptAvailability.liveUnavailable
      : GameAttemptAvailability.liveDisabled;

  Future<List<MyGameAttempt>> readHistory() => _reader.readMyAttempts();

  Future<GameAttemptRecovery> readProgress(
    GameAttemptPreviewArgs reference, {
    required DateTime Function() now,
  }) async {
    if (!reference.isValid) throw const ApiException(ApiError.notFound);
    final history = await readHistory();
    return GameAttemptRecovery.fromHistory(history, reference, now: now());
  }
}

typedef GameAttemptReceipt = ({
  String attemptId,
  String gameId,
  DateTime startedAt,
  DateTime deadline,
  int currentStepNumber,
  bool resumed,
});

typedef GameProofReceipt = ({
  String evidenceId,
  int stepNumber,
  DateTime submittedAt,
});

/// Start/resume transport for an explicitly approved integration. Owner history
/// supplies the attempt status, which is absent from the start/resume receipt.
class ApiGameAttemptStarter {
  ApiGameAttemptStarter(this._api, {bool? enabled})
    : enabled = releaseFeatureEnabled(
        releaseBuild: kReleaseMode,
        requested: enabled ?? _liveGameAttemptWritesRequested,
      ),
      _history = GameAttemptAdapter(ApiGamesReader(_api));

  final SessionApi _api;
  final GameAttemptAdapter _history;
  final bool enabled;
  final _uncertainGames = <String>{};
  bool _writing = false;

  Future<GameAttemptReceipt> startOrResume(
    GameAttemptPreviewArgs reference, {
    DateTime Function() now = DateTime.now,
  }) async {
    if (!enabled) throw const ApiException(ApiError.unavailable);
    if (!_api.isCurrent) throw const ApiException(ApiError.unauthorized);
    if (!reference.isValid) throw const ApiException(ApiError.notFound);
    final gameId = reference.gameId.toLowerCase();
    final expiry = reference.gameExpiresAt;
    if (_writing ||
        _uncertainGames.contains(gameId) ||
        (expiry != null && !expiry.isAfter(now()))) {
      throw const ApiException(ApiError.conflict);
    }
    _writing = true;
    try {
      int? status;
      final response = await _api.request(ApiMethod.post, [
        'api',
        'mobile',
        'games',
        gameId,
        'attempts',
      ], onSuccessStatus: (value) => status = value);
      return _decode(response, status, reference);
    } on ApiException catch (error) {
      switch (error.kind) {
        case ApiError.timeout:
        case ApiError.network:
        case ApiError.server:
        case ApiError.invalidResponse:
          _uncertainGames.add(gameId);
        default:
          break;
      }
      rethrow;
    } finally {
      _writing = false;
    }
  }

  /// Reads owner history after restart or an uncertain write. Explicit absence
  /// does not prove the prior POST will never commit.
  Future<GameAttemptRecovery> readProgress(
    GameAttemptPreviewArgs reference, {
    DateTime Function() now = DateTime.now,
  }) async {
    final result = await _history.readProgress(reference, now: now);
    if (result.state == GameRecoveryState.progressAvailable) {
      _uncertainGames.remove(reference.gameId.toLowerCase());
    }
    return result;
  }

  Future<CurrentGameStage> readCurrentStage(
    GameAttemptPreviewArgs reference,
  ) async {
    if (!reference.isValid || reference.attemptId == null) {
      throw const ApiException(ApiError.notFound);
    }
    final response = await _api.request(ApiMethod.get, [
      'api',
      'mobile',
      'games',
      reference.gameId,
      'attempts',
      reference.attemptId!,
      'current-stage',
    ]);
    if (response is! Map<String, Object?>) {
      throw const ApiException(ApiError.invalidResponse);
    }
    Object? field(String name) => response.entries
        .where((entry) => entry.key.toLowerCase() == name.toLowerCase())
        .map((entry) => entry.value)
        .firstOrNull;
    final attemptId = field('attemptId');
    final gameId = field('gameId');
    final step = field('currentStepNumber');
    final total = field('totalSteps');
    final status = field('progressStatus');
    final decodedStatus = switch (status) {
      0 => 'NotStarted',
      1 => 'InProgress',
      2 => 'WaitingForVerification',
      3 => 'Completed',
      4 => 'Rejected',
      String name => name,
      _ => null,
    };
    final deadline = field('deadlineUtc');
    final hints = field('textHints');
    final hasPhoto = field('hasPhotoHint');
    if (attemptId is! String ||
        !isApiGuid(attemptId) ||
        attemptId.toLowerCase() != reference.attemptId!.toLowerCase() ||
        gameId is! String ||
        !isApiGuid(gameId) ||
        gameId.toLowerCase() != reference.gameId.toLowerCase() ||
        step is! int ||
        total is! int ||
        step < 1 ||
        total < step ||
        decodedStatus == null ||
        deadline is! String ||
        hints is! List<Object?> ||
        hints.any((hint) => hint is! String) ||
        hasPhoto is! bool) {
      throw const ApiException(ApiError.invalidResponse);
    }
    final decodedDeadline = decodeApiUtc(deadline);
    if (!decodedDeadline.isAfter(DateTime.now())) {
      throw const ApiException(ApiError.conflict);
    }
    return (
      attemptId: attemptId,
      gameId: gameId,
      currentStepNumber: step,
      totalSteps: total,
      progressStatus: decodedStatus,
      deadline: decodedDeadline,
      textHints: List<String>.unmodifiable(hints.cast<String>()),
      hasPhotoHint: hasPhoto,
    );
  }

  Future<Uint8List> readCurrentStagePicture(
    GameAttemptPreviewArgs reference, {
    required int stepNumber,
  }) async {
    if (!_api.isCurrent) {
      throw const ApiException(ApiError.unauthorized);
    }

    if (!reference.isValid || reference.attemptId == null || stepNumber <= 0) {
      throw const ApiException(ApiError.notFound);
    }

    final response = await _api.request(
      ApiMethod.get,
      [
        'api',
        'mobile',
        'games',
        reference.gameId,
        'attempts',
        reference.attemptId!,
        'current-stage',
        stepNumber.toString(),
        'picture',
      ],
      binaryResponseType: 'image/jpeg',
      maximumResponseBytes: 12 * 1024 * 1024,
      expectedSuccessStatus: 200,
      timeout: const Duration(seconds: 45),
    );

    if (!_api.isCurrent) {
      throw const ApiException(ApiError.unauthorized);
    }

    if (response is! Uint8List ||
        response.length < 5 ||
        response[0] != 0xff ||
        response[1] != 0xd8 ||
        response[2] != 0xff ||
        response[response.length - 2] != 0xff ||
        response.last != 0xd9) {
      throw const ApiException(ApiError.invalidResponse);
    }

    return response;
  }

  Future<GameProofReceipt> submitCurrentStageProof(
    GameAttemptPreviewArgs reference,
    String photoPath, {
    required int expectedStepNumber,
  }) async {
    if (!enabled ||
        !_api.isCurrent ||
        !reference.isValid ||
        reference.attemptId == null ||
        photoPath.trim().isEmpty) {
      throw const ApiException(ApiError.unavailable);
    }
    final session = await _api.request(ApiMethod.post, [
      'api',
      'mobile',
      'games',
      reference.gameId,
      'attempts',
      reference.attemptId!,
      'proof',
      'capture-sessions',
    ]);
    if (session is! Map<String, Object?> ||
        session['captureSessionId'] is! String ||
        session['stepNumber'] != expectedStepNumber) {
      throw const ApiException(ApiError.invalidResponse);
    }
    final captureSessionId = session['captureSessionId']! as String;
    if (!isApiGuid(captureSessionId)) {
      throw const ApiException(ApiError.invalidResponse);
    }
    final file = File(photoPath);
    if (!await file.exists()) throw const ApiException(ApiError.rejected);
    final bytes = await file.readAsBytes();
    if (bytes.length < 4 ||
        bytes.length > 12 * 1024 * 1024 ||
        bytes[0] != 0xff ||
        bytes[1] != 0xd8 ||
        bytes[2] != 0xff) {
      throw const ApiException(ApiError.rejected);
    }
    final boundary =
        'wh${DateTime.now().microsecondsSinceEpoch}${Random.secure().nextInt(1 << 32)}';
    final prefix = utf8.encode(
      '--$boundary\r\n'
      'Content-Disposition: form-data; name="photo"; filename="game-proof.jpg"\r\n'
      'Content-Type: image/jpeg\r\n\r\n',
    );
    final suffix = utf8.encode('\r\n--$boundary--\r\n');
    final body = <int>[...prefix, ...bytes, ...suffix];
    final result = await _api.request(
      ApiMethod.post,
      [
        'api',
        'mobile',
        'games',
        reference.gameId,
        'attempts',
        reference.attemptId!,
        'proof',
        'capture-sessions',
        captureSessionId,
        'submit',
      ],
      rawBody: body,
      rawContentType: 'multipart/form-data; boundary=$boundary',
      timeout: const Duration(minutes: 3),
    );
    if (result is! Map<String, Object?> ||
        result['status'] != 'PendingAdminReview' ||
        result['evidenceId'] is! String ||
        !isApiGuid(result['evidenceId'] as String) ||
        result['stepNumber'] != expectedStepNumber ||
        result['submittedAtUtc'] is! String) {
      throw const ApiException(ApiError.invalidResponse);
    }
    return (
      evidenceId: result['evidenceId'] as String,
      stepNumber: expectedStepNumber,
      submittedAt: decodeApiUtc(result['submittedAtUtc'] as String),
    );
  }

  static GameAttemptReceipt _decode(
    Object? response,
    int? status,
    GameAttemptPreviewArgs reference,
  ) {
    const invalid = ApiException(ApiError.invalidResponse);
    if (response
        case {
          'attemptId': final String attemptId,
          'gameId': final String gameId,
          'startedAtUtc': final String startedAtUtc,
          'deadlineUtc': final String deadlineUtc,
          'currentStepNumber': final int step,
          'resumedExistingAttempt': final bool resumed,
        }
        when isApiGuid(attemptId) &&
            gameId.toLowerCase() == reference.gameId.toLowerCase() &&
            step >= 1 &&
            step <= 2147483647 &&
            status == (resumed ? 200 : 201) &&
            (reference.attemptId == null ||
                (resumed &&
                    reference.attemptId!.toLowerCase() ==
                        attemptId.toLowerCase()))) {
      final start = decodeApiUtc(startedAtUtc);
      final deadline = decodeApiUtc(deadlineUtc);
      if (!deadline.isAfter(start)) throw invalid;
      return (
        attemptId: attemptId,
        gameId: gameId,
        startedAt: start,
        deadline: deadline,
        currentStepNumber: step,
        resumed: resumed,
      );
    }
    throw invalid;
  }
}
