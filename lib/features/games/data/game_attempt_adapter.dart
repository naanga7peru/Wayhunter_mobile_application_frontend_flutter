import 'package:flutter/foundation.dart';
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
