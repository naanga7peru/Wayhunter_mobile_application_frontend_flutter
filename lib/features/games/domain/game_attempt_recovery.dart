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
    final gameExpiry = reference.gameExpiresAt;
    if (attempt.deadline == null) {
      return GameAttemptRecovery._(
        GameRecoveryState.recoveryUnavailable,
        attempt,
      );
    }
    // Older rows may retain the former 60-minute deadline. The backend
    // migrates that same active attempt when it is resumed.
    final attemptWindowEnd = attempt.startedAt.add(const Duration(days: 30));
    final deadline = gameExpiry != null && gameExpiry.isBefore(attemptWindowEnd)
        ? gameExpiry
        : attemptWindowEnd;
    if (!deadline.isAfter(now) ||
        (gameExpiry != null && !gameExpiry.isAfter(now))) {
      return GameAttemptRecovery._(GameRecoveryState.expired, attempt);
    }
    if (attempt.currentStepNumber < 1 ||
        attempt.currentStepNumber > attempt.totalSteps) {
      return const GameAttemptRecovery._(GameRecoveryState.uncertain);
    }
    return GameAttemptRecovery._(
      GameRecoveryState.progressAvailable,
      attempt,
    );
  }

  static bool _sameId(String first, String second) =>
      first.toLowerCase() == second.toLowerCase();
}
