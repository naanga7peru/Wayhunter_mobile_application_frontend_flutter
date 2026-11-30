import 'package:wayhunter_mobile/core/network/api_dto.dart';
import 'package:wayhunter_mobile/features/games/domain/games_reader.dart';

class GameAttemptPreviewArgs {
  const GameAttemptPreviewArgs(
    this.gameId, {
    this.attemptId,
    this.gameExpiresAt,
  });

  final String gameId;
  final String? attemptId;
  final DateTime? gameExpiresAt;

  bool get isValid =>
      isApiGuid(gameId) && (attemptId == null || isApiGuid(attemptId!));
}

enum GameRecoveryState {
  noAttempt,
  progressAvailable,
  recoveryUnavailable,
  expired,
  uncertain,
}

/// UI projection of owner history. Expiry never changes the server status.
class GameAttemptRecovery {
  const GameAttemptRecovery._(this.state, [this.attempt]);

  final GameRecoveryState state;
  final MyGameAttempt? attempt;

  factory GameAttemptRecovery.fromHistory(
    Iterable<MyGameAttempt> history,
    GameAttemptPreviewArgs reference, {
    required DateTime now,
  }) {
    final matches = history
        .where((attempt) => _sameId(attempt.gameId, reference.gameId))
        .toList();
    if (matches.length > 1) {
      return const GameAttemptRecovery._(GameRecoveryState.uncertain);
    }
    final attempt = matches.singleOrNull;
    final requestedId = reference.attemptId;
    if (requestedId != null &&
        (attempt == null || !_sameId(attempt.id, requestedId))) {
      return const GameAttemptRecovery._(GameRecoveryState.uncertain);
    }
    if (attempt == null) {
      return const GameAttemptRecovery._(GameRecoveryState.noAttempt);
    }
    final active =
        attempt.status == GameAttemptStatus.inProgress ||
        attempt.status == GameAttemptStatus.waitingForVerification;
    if (!active) {
      return GameAttemptRecovery._(
        GameRecoveryState.recoveryUnavailable,
        attempt,
      );
    }
    final deadline = attempt.deadline;
    final gameExpiry = reference.gameExpiresAt;
    if ((deadline != null && !deadline.isAfter(now)) ||
        (gameExpiry != null && !gameExpiry.isAfter(now))) {
      return GameAttemptRecovery._(GameRecoveryState.expired, attempt);
    }
    if (attempt.currentStepNumber < 1 ||
        attempt.currentStepNumber > attempt.totalSteps) {
      return const GameAttemptRecovery._(GameRecoveryState.uncertain);
    }
    return GameAttemptRecovery._(
      deadline == null
          ? GameRecoveryState.recoveryUnavailable
          : GameRecoveryState.progressAvailable,
      attempt,
    );
  }

  static bool _sameId(String first, String second) =>
      first.toLowerCase() == second.toLowerCase();
}
