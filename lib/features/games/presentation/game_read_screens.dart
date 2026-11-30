import 'package:flutter/material.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/theme/wayhunter_tokens.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_controls.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_page.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_states.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_surface.dart';
import 'package:wayhunter_mobile/features/games/data/game_attempt_adapter.dart';
import 'package:wayhunter_mobile/features/games/domain/game_attempt_recovery.dart';

import '../domain/games_reader.dart';
import 'game_navigation.dart';

class GameDiscovery extends StatelessWidget {
  const GameDiscovery({super.key, required this.reader});

  final GamesReader reader;

  @override
  Widget build(BuildContext context) => _GameRead(
    read: () async {
      final games = await reader.readGames();
      final now = DateTime.now();
      return games.where((game) => game.expiresAt.isAfter(now)).toList();
    },
    builder: (context, games) => games.isEmpty
        ? const WayhunterEmptyView(
            title: 'No available games',
            message: 'Check back for newly published games.',
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: WayhunterLayout.medium,
            children: [
              for (final game in games)
                WayhunterSurfaceCard(
                  padding: EdgeInsets.zero,
                  child: ListTile(
                    title: Text(game.title),
                    subtitle: Text('${game.durationMinutes} minutes'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(
                      context,
                    ).pushNamed<void>(gameDetailsRoute, arguments: game.id),
                  ),
                ),
            ],
          ),
  );
}

class GameDetailsScreen extends StatelessWidget {
  const GameDetailsScreen({super.key, required this.reader, required this.id});

  final GamesReader? reader;
  final String id;

  @override
  Widget build(BuildContext context) => GameContent(
    children: [
      const WayhunterHeader(title: 'Game Details'),
      if (reader case final source?)
        _GameRead(
          read: () => source.readGame(id),
          builder: (context, details) {
            if (details == null) {
              return const WayhunterUnavailableView(
                title: 'Game not found',
                message:
                    'The game may have expired or been removed from discovery.',
              );
            }
            final game = details.game;
            if (!game.expiresAt.isAfter(DateTime.now())) {
              return const WayhunterUnavailableView(title: 'Game has expired');
            }
            return WayhunterSurfaceCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: WayhunterLayout.small,
                children: [
                  WayhunterHeader(title: game.title),
                  if (game.description case final description?)
                    Text(description),
                  Text('${game.durationMinutes} minutes'),
                  Text('Stages: ${details.stageCount}'),
                  Text('Published: ${_utc(game.publishedAt)}'),
                  Text('Expires: ${_utc(game.expiresAt)}'),
                  Text(_remaining(game.expiresAt)),
                  const Text('Creators cannot play or win their own games.'),
                  const Text(
                    'The server checks player eligibility at start or resume.',
                  ),
                  const Text(
                    'Each game can have one eligible Admin-verified winner.',
                  ),
                  const Text(
                    'Games expire 30 days after Admin creation approval and remain in the creator’s archive.',
                  ),
                  const WayhunterButton.primary(
                    label: 'Accept Game',
                    onPressed: null,
                  ),
                  if (details.stageCount > 0)
                    WayhunterButton.secondary(
                      label: 'Open read-only play preview',
                      onPressed: () => _openAttempt(
                        context,
                        GameAttemptPreviewArgs(
                          game.id,
                          gameExpiresAt: game.expiresAt,
                        ),
                      ),
                    )
                  else
                    const Text(
                      'Stage information is unavailable for this game.',
                    ),
                ],
              ),
            );
          },
        )
      else
        const WayhunterUnavailableView(title: 'Game details unavailable'),
    ],
  );
}

class MyGameAttemptsScreen extends StatelessWidget {
  const MyGameAttemptsScreen({super.key, required this.reader});

  final GamesReader? reader;

  @override
  Widget build(BuildContext context) => GameContent(
    children: [
      const WayhunterHeader(
        title: 'My Game Attempts',
        subtitle: 'Player history',
      ),
      if (reader case final source?)
        _GameRead(
          read: GameAttemptAdapter(source).readHistory,
          loadingLabel: 'Loading game attempts',
          refreshLabel: 'Refresh attempts',
          builder: (context, attempts) => attempts.isEmpty
              ? const WayhunterEmptyView(title: 'No game attempts yet')
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: WayhunterLayout.medium,
                  children: [
                    for (final attempt in attempts)
                      _AttemptSummary(
                        attempt: attempt,
                        openProgress: () => _openAttempt(
                          context,
                          GameAttemptPreviewArgs(
                            attempt.gameId,
                            attemptId: attempt.id,
                          ),
                        ),
                      ),
                  ],
                ),
        )
      else
        const WayhunterUnavailableView(title: 'Player history unavailable'),
    ],
  );
}

class GameAttemptPreviewScreen extends StatelessWidget {
  const GameAttemptPreviewScreen({
    super.key,
    required this.reference,
    required this.adapter,
    this.now = DateTime.now,
  });

  final GameAttemptPreviewArgs reference;
  final GameAttemptAdapter? adapter;
  final DateTime Function() now;

  @override
  Widget build(BuildContext context) => GameContent(
    children: [
      const WayhunterHeader(
        title: 'Game play preview',
        subtitle: 'Read-only attempt progress',
      ),
      if (adapter case final source?) ...[
        Text(switch (source.availability) {
          GameAttemptAvailability.liveDisabled =>
            'Live game attempts are disabled.',
          GameAttemptAvailability.liveUnavailable =>
            'Live game attempts are unavailable in this build.',
        }),
        const Text(
          'Live resume, stage clues, and proof submission are unavailable in this build.',
        ),
        if (reference.gameExpiresAt case final expiry?
            when !expiry.isAfter(now()))
          const WayhunterUnavailableView(title: 'Game has expired'),
        _GameRead(
          read: () => source.readProgress(reference, now: now),
          refreshLabel: 'Refresh attempt status',
          loadingLabel: 'Loading attempt status',
          unavailableTitle: 'Recovery unavailable',
          builder: (_, recovery) => _AttemptProgress(recovery: recovery),
        ),
      ] else
        const WayhunterUnavailableView(
          title: 'Recovery unavailable',
          message: 'Sign in to view your attempt history.',
        ),
    ],
  );
}

class _AttemptProgress extends StatelessWidget {
  const _AttemptProgress({required this.recovery});

  final GameAttemptRecovery recovery;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: WayhunterLayout.medium,
    children: [
      switch (recovery.state) {
        GameRecoveryState.noAttempt => const WayhunterEmptyView(
          title: 'No existing attempt',
          message: 'Your attempt history has no record for this game.',
        ),
        GameRecoveryState.progressAvailable => const WayhunterHeader(
          title: 'Recovery available',
          subtitle: 'Your latest server-reported progress is shown below.',
        ),
        GameRecoveryState.recoveryUnavailable => WayhunterUnavailableView(
          title: 'Recovery unavailable',
          message: switch (recovery.attempt?.status) {
            GameAttemptStatus.completed || GameAttemptStatus.rejected =>
              'The server reports that this attempt is closed.',
            GameAttemptStatus.notStarted =>
              'The server reports that this attempt has yet to start.',
            _ => 'The server record has no active deadline.',
          },
        ),
        GameRecoveryState.expired => const WayhunterUnavailableView(
          title: 'Attempt expired',
          message: 'The game expiry or the attempt deadline has passed.',
        ),
        GameRecoveryState.uncertain => const WayhunterUnavailableView(
          title: 'Attempt status could not be confirmed',
          message: 'Refresh the history to check for an up-to-date record.',
        ),
      },
      if (recovery.attempt case final attempt?)
        _AttemptSummary(attempt: attempt),
    ],
  );
}

class _AttemptSummary extends StatelessWidget {
  const _AttemptSummary({required this.attempt, this.openProgress});

  final MyGameAttempt attempt;
  final VoidCallback? openProgress;

  @override
  Widget build(BuildContext context) => WayhunterSurfaceCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        WayhunterHeader(title: attempt.status.label),
        Text('Attempt ID: ${attempt.id}'),
        Text('Game ID: ${attempt.gameId}'),
        Text('Started: ${_utc(attempt.startedAt)}'),
        if (attempt.deadline case final deadline?)
          Text('Deadline: ${_utc(deadline)}'),
        Text(
          'Current step: ${attempt.currentStepNumber} of ${attempt.totalSteps}',
        ),
        if (openProgress case final open?)
          WayhunterButton.secondary(
            label: 'View attempt progress',
            onPressed: open,
          ),
      ],
    ),
  );
}

void _openAttempt(BuildContext context, GameAttemptPreviewArgs reference) {
  if (ModalRoute.of(context)?.isCurrent != true) return;
  Navigator.of(
    context,
  ).pushNamed<void>(gameAttemptPreviewRoute, arguments: reference);
}

String _utc(DateTime date) => '${date.toString().split('.').first} UTC';

String _remaining(DateTime expiry) {
  final remaining = expiry.difference(DateTime.now());
  if (remaining <= Duration.zero) return 'Scheduled expiry has passed';
  if (remaining.inDays > 0) {
    return '${remaining.inDays}d ${remaining.inHours.remainder(24)}h remaining';
  }
  if (remaining.inHours > 0) return '${remaining.inHours}h remaining';
  if (remaining.inMinutes > 0) return '${remaining.inMinutes} min remaining';
  return 'Less than a minute remaining';
}

class _GameRead<T> extends StatefulWidget {
  const _GameRead({
    required this.read,
    required this.builder,
    this.refreshLabel,
    this.loadingLabel = 'Loading Games data',
    this.unavailableTitle = 'Games service unavailable',
  });

  final Future<T> Function() read;
  final Widget Function(BuildContext, T) builder;
  final String? refreshLabel;
  final String loadingLabel;
  final String unavailableTitle;

  @override
  State<_GameRead<T>> createState() => _GameReadState<T>();
}

class _GameReadState<T> extends State<_GameRead<T>> {
  late Future<AsyncSnapshot<T>> _result = _read();
  bool _loading = false;

  Future<AsyncSnapshot<T>> _read() async {
    _loading = true;
    try {
      return AsyncSnapshot.withData(ConnectionState.done, await widget.read());
    } catch (error, stack) {
      return AsyncSnapshot.withError(ConnectionState.done, error, stack);
    } finally {
      _loading = false;
    }
  }

  void _retry() {
    if (_loading || !mounted) return;
    final result = _read();
    setState(() {
      _result = result;
    });
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<AsyncSnapshot<T>>(
    key: ObjectKey(_result),
    future: _result,
    builder: (context, response) {
      final snapshot = response.data;
      if (snapshot == null) {
        return WayhunterLoadingView(label: widget.loadingLabel);
      }
      if (snapshot.hasError) {
        final error = snapshot.error;
        if (error is ApiException) {
          if (error.kind == ApiError.unavailable || error.statusCode == 503) {
            return WayhunterUnavailableView(
              title: widget.unavailableTitle,
              action: WayhunterButton.secondary(
                label: 'Retry',
                onPressed: _retry,
              ),
            );
          }
          switch (error.kind) {
            case ApiError.unauthorized:
              return const WayhunterUnavailableView(
                title: 'Session expired',
                message: 'Sign in again to view Games data.',
              );
            case ApiError.forbidden:
              return const WayhunterUnavailableView(
                title: 'Game access denied',
              );
            case ApiError.notFound:
              return const WayhunterUnavailableView(title: 'Game unavailable');
            default:
              break;
          }
        }
        return WayhunterErrorView(
          title: 'Could not load Games data',
          message:
              error is ApiException &&
                  (error.kind == ApiError.network ||
                      error.kind == ApiError.timeout)
              ? 'Check your connection and try again.'
              : null,
          onRetry: _retry,
        );
      }
      final content = widget.builder(context, snapshot.data as T);
      final refreshLabel = widget.refreshLabel;
      if (refreshLabel == null) return content;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: WayhunterLayout.medium,
        children: [
          WayhunterButton.secondary(label: refreshLabel, onPressed: _retry),
          content,
        ],
      );
    },
  );
}
