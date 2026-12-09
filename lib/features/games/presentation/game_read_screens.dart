import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/theme/wayhunter_tokens.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_controls.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_states.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_surface.dart';
import 'package:wayhunter_mobile/app/router/app_routes.dart';
import 'package:wayhunter_mobile/features/games/data/game_attempt_adapter.dart';
import 'package:wayhunter_mobile/features/games/domain/game_attempt_recovery.dart';
import 'package:wayhunter_mobile/features/hunter/presentation/hunter_live_camera_screen.dart';

import '../domain/games_reader.dart';
import 'game_navigation.dart';
import 'game_imperial_ui.dart';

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
                    subtitle: Text('Available ${_remaining(game.expiresAt)}'),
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

class GameDetailsScreen extends StatefulWidget {
  const GameDetailsScreen({
    super.key,
    required this.reader,
    required this.id,
    this.starter,
  });

  final GamesReader? reader;
  final String id;
  final ApiGameAttemptStarter? starter;

  @override
  State<GameDetailsScreen> createState() => _GameDetailsScreenState();
}

class _GameDetailsScreenState extends State<GameDetailsScreen> {
  bool _starting = false;
  String? _startError;

  @override
  Widget build(BuildContext context) => GameImperialPage(
    scrollable: false,
    children: [
      const GameImperialHeader(
        title: 'Game Details',
        subtitle: 'Prepare for your next adventure.',
        compact: true,
      ),

      if (widget.reader case final source?)
        Expanded(
          child: _GameRead(
            read: () => source.readGame(widget.id),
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
                return const WayhunterUnavailableView(
                  title: 'Game has expired',
                );
              }

              return _buildGameDetails(context, details);
            },
          ),
        )
      else
        const Expanded(
          child: WayhunterUnavailableView(title: 'Game details unavailable'),
        ),
    ],
  );

  Widget _buildGameDetails(BuildContext context, PublicGameDetails details) {
    final game = details.game;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 14,
              children: [
                const GameImperialHero(
                  eyebrow: 'MISSION BRIEFING',
                  title: 'Explore. Solve. Complete.',
                  subtitle: 'Your real-world challenge awaits.',
                  icon: Icons.terrain_rounded,
                  mode: 'route',
                ),

                GameImperialCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 12,
                    children: [
                      Text(
                        game.title,
                        style: const TextStyle(
                          color: GameImperial.navy,
                          fontSize: 25,
                          fontWeight: FontWeight.w900,
                        ),
                      ),

                      if (game.description case final description?
                          when description.trim().isNotEmpty)
                        Text(
                          description,
                          style: const TextStyle(
                            color: GameImperial.muted,
                            height: 1.5,
                          ),
                        ),

                      Row(
                        children: [
                          Expanded(
                            child: _GameMetric(
                              icon: Icons.layers_outlined,
                              label: 'Stages',
                              value: '${details.stageCount}',
                            ),
                          ),
                          const SizedBox(width: 9),
                          const Expanded(
                            child: _GameMetric(
                              icon: Icons.calendar_month_outlined,
                              label: 'Attempt window',
                              value: 'Up to 1 month',
                            ),
                          ),
                        ],
                      ),

                      Text(
                        'Expires ${_utc(game.expiresAt)}',
                        style: const TextStyle(
                          color: GameImperial.navy,
                          fontWeight: FontWeight.w700,
                        ),
                      ),

                      Text(
                        _remaining(game.expiresAt),
                        style: const TextStyle(
                          color: GameImperial.blue,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),

                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: const BoxDecoration(
                    gradient: GameImperial.gradient,
                    borderRadius: GameImperial.radius,
                  ),
                  child: const Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'WINNER REWARD',
                              style: TextStyle(
                                color: Color(0xFFFFE5A0),
                                fontSize: 10,
                                letterSpacing: 1.3,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            SizedBox(height: 8),
                            Text(
                              '+100 Coins',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 29,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            SizedBox(height: 8),
                            Text(
                              'Awarded once after Admin verifies the winning result.',
                              style: TextStyle(
                                color: Color(0xFFD4E7FA),
                                fontSize: 11,
                                height: 1.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(width: 10),
                      GameImperialCoin(),
                    ],
                  ),
                ),

                const _GameInfoStrip(
                  icon: Icons.verified_user_outlined,
                  fill: Color(0xFFDDF4EE),
                  ink: Color(0xFF176552),
                  title: 'Eligibility is checked by the server',
                  subtitle: 'Game creators cannot play or win their own game.',
                ),

                const _GameInfoStrip(
                  icon: Icons.menu_book_outlined,
                  fill: Colors.white,
                  ink: GameImperial.blue,
                  title: 'Game Rules',
                  subtitle:
                      'Complete each stage. One Admin-verified winner per game. Play safely.',
                ),

                if (details.stageCount == 0)
                  const Text(
                    'Stage information is unavailable.',
                    style: TextStyle(color: Color(0xFFB42318)),
                  ),

                if (widget.starter == null)
                  const Text(
                    'Sign in again to start this game.',
                    style: TextStyle(color: Color(0xFFB42318)),
                  ),
              ],
            ),
          ),
        ),

        if (_startError case final error?) ...[
          const SizedBox(height: 8),
          Text(error, style: const TextStyle(color: Color(0xFFB42318))),
        ],

        const SizedBox(height: 8),

        GameImperialButton(
          label: _starting ? 'Starting game...' : 'Start Game',
          onPressed:
              _starting || details.stageCount == 0 || widget.starter == null
              ? null
              : () => _startGame(context, game),
          icon: _starting
              ? const SizedBox.square(
                  dimension: 19,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.play_arrow_rounded),
        ),
      ],
    );
  }

  Future<void> _startGame(BuildContext context, PublicGame game) async {
    if (_starting) return;
    setState(() {
      _starting = true;
      _startError = null;
    });
    try {
      final reference = GameAttemptPreviewArgs(
        game.id,
        gameExpiresAt: game.expiresAt,
      );
      final previousAttempt = await widget.starter!.readProgress(reference);
      if (previousAttempt.state == GameRecoveryState.expired) {
        if (mounted) {
          setState(() {
            _startError =
                'Your one-month attempt window has expired. This account cannot restart this game.';
          });
        }
        return;
      }
      if (previousAttempt.state == GameRecoveryState.recoveryUnavailable ||
          previousAttempt.state == GameRecoveryState.uncertain) {
        if (mounted) {
          setState(() {
            _startError =
                'This account already has a closed or unverifiable attempt for this game. Choose another game or ask an Admin to review it.';
          });
        }
        return;
      }
      final receipt = await widget.starter!.startOrResume(reference);
      if (!context.mounted) return;
      Navigator.of(context).pushNamed<void>(
        gameAttemptPreviewRoute,
        arguments: GameAttemptPreviewArgs(
          game.id,
          attemptId: receipt.attemptId,
          gameExpiresAt: game.expiresAt,
        ),
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _startError = switch (error.kind) {
          ApiError.unauthorized => 'Sign in again to start this game.',
          ApiError.forbidden => 'Your account cannot start this game.',
          ApiError.notFound => 'This game is no longer available.',
          ApiError.conflict =>
            'The server rejected this attempt. The game may belong to your account, or the attempt may already be closed.',
          ApiError.unavailable || ApiError.network || ApiError.timeout =>
            'Could not reach the game service. Check the backend connection and retry.',
          _ => 'The backend could not start this game. Please try again.',
        };
      });
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }
}

class _GameMetric extends StatelessWidget {
  const _GameMetric({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 88),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
    decoration: BoxDecoration(
      color: const Color(0xFFEAF3FF),
      borderRadius: BorderRadius.circular(17),
    ),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, color: const Color(0xFF06469C), size: 20),
        const SizedBox(height: 4),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Color(0xFF526E80), fontSize: 10),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            maxLines: 1,
            style: const TextStyle(
              color: Color(0xFF102343),
              fontSize: 13,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
      ],
    ),
  );
}

class _GameInfoStrip extends StatelessWidget {
  const _GameInfoStrip({
    required this.icon,
    required this.fill,
    required this.ink,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final Color fill;
  final Color ink;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(13),
    decoration: BoxDecoration(
      color: fill,
      borderRadius: BorderRadius.circular(18),
    ),
    child: Row(
      children: [
        Icon(icon, color: ink, size: 27),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(color: ink, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                style: const TextStyle(color: Color(0xFF526E80), fontSize: 13),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class MyGameAttemptsScreen extends StatelessWidget {
  const MyGameAttemptsScreen({super.key, required this.reader});

  final GamesReader? reader;

  @override
  Widget build(BuildContext context) => GameImperialPage(
    children: [
      const GameImperialHeader(
        title: 'My Game Attempts',
        subtitle: 'Track every hunt and its progress.',
      ),
      const GameImperialHero(
        eyebrow: 'HUNTER JOURNEY',
        title: 'Every hunt counts.',
        subtitle: 'Track your progress and submitted proof.',
        icon: Icons.shield_outlined,
        mode: 'journey',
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
                    const Text(
                      'Pending Admin approval',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),
                    if (!attempts.any(
                      (a) =>
                          a.status == GameAttemptStatus.waitingForVerification,
                    ))
                      const Text('No attempts awaiting approval.'),
                    for (final attempt in attempts.where(
                      (a) =>
                          a.status == GameAttemptStatus.waitingForVerification,
                    ))
                      _AttemptSummary(
                        attempt: attempt,
                        reader: source,
                        openProgress: () => _openAttempt(
                          context,
                          GameAttemptPreviewArgs(
                            attempt.gameId,
                            attemptId: attempt.id,
                          ),
                        ),
                      ),
                    const Text(
                      'Other played games',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),
                    for (final attempt in attempts.where(
                      (a) =>
                          a.status != GameAttemptStatus.waitingForVerification,
                    ))
                      _AttemptSummary(
                        attempt: attempt,
                        reader: source,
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
    this.starter,
    this.readCurrentStage,
    this.now = DateTime.now,
  });

  final GameAttemptPreviewArgs reference;
  final GameAttemptAdapter? adapter;
  final ApiGameAttemptStarter? starter;
  final Future<CurrentGameStage> Function(GameAttemptPreviewArgs reference)?
  readCurrentStage;
  final DateTime Function() now;

  @override
  Widget build(BuildContext context) => GameImperialPage(
    children: [
      const GameImperialHeader(
        title: 'Capture Proof',
        subtitle: 'Follow the server clue and capture a live photo.',
      ),
      if (adapter case final source?) ...[
        if (reference.gameExpiresAt case final expiry?
            when !expiry.isAfter(now()))
          const WayhunterUnavailableView(title: 'Game has expired'),
        _GameRead(
          read: () => source.readProgress(reference, now: now),
          refreshLabel: 'Refresh attempt status',
          loadingLabel: 'Loading attempt status',
          unavailableTitle: 'Recovery unavailable',
          builder: (_, recovery) => _AttemptProgress(
            recovery: recovery,
            reference: reference,
            starter: starter,
            readCurrentStage: readCurrentStage,
          ),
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
  const _AttemptProgress({
    required this.recovery,
    required this.reference,
    required this.starter,
    required this.readCurrentStage,
  });

  final GameAttemptRecovery recovery;
  final GameAttemptPreviewArgs reference;
  final ApiGameAttemptStarter? starter;
  final Future<CurrentGameStage> Function(GameAttemptPreviewArgs reference)?
  readCurrentStage;

  @override
  Widget build(BuildContext context) {
    final stageReader = readCurrentStage;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: WayhunterLayout.medium,
      children: [
        switch (recovery.state) {
          GameRecoveryState.noAttempt => const WayhunterEmptyView(
            title: 'No existing attempt',
            message: 'Your attempt history has no record for this game.',
          ),
          GameRecoveryState.progressAvailable => const SizedBox.shrink(),
          GameRecoveryState.recoveryUnavailable => switch (recovery.attempt) {
            final attempt? when attempt.status == GameAttemptStatus.completed =>
              attempt.isVerifiedWinner
                  ? _VerifiedWinnerCard(attempt: attempt)
                  : const _CompletedAdventureCard(),
            final attempt? when attempt.status == GameAttemptStatus.rejected =>
              const WayhunterUnavailableView(
                title: 'Attempt Rejected',
                message: 'The server reports that this attempt was rejected.',
              ),
            _ => WayhunterUnavailableView(
              title: 'Recovery unavailable',
              message: recovery.attempt?.status == GameAttemptStatus.notStarted
                  ? 'The server reports that this attempt has yet to start.'
                  : 'The server record has no active deadline.',
            ),
          },
          GameRecoveryState.expired => const WayhunterUnavailableView(
            title: 'Attempt expired',
            message: 'The game expiry or the attempt deadline has passed.',
          ),
          GameRecoveryState.uncertain => const WayhunterUnavailableView(
            title: 'Attempt status could not be confirmed',
            message: 'Refresh the history to check for an up-to-date record.',
          ),
        },
        if (recovery.attempt case final attempt?) ...[
          if (recovery.state == GameRecoveryState.progressAvailable &&
              attempt.status == GameAttemptStatus.waitingForVerification)
            const WayhunterUnavailableView(
              title: 'Pending Admin approval',
              message:
                  'Your proof has been submitted. Refresh the attempt status after Admin reviews it.',
            ),
          if (recovery.state == GameRecoveryState.progressAvailable &&
              attempt.status != GameAttemptStatus.waitingForVerification &&
              stageReader != null)
            _GameRead(
              read: () => stageReader(reference),
              loadingLabel: 'Loading your current game clue',
              unavailableTitle: 'Game clue unavailable',
              builder: (_, stage) => _CurrentStageCard(
                key: ValueKey(
                  '${reference.gameId}:${attempt.id}:${stage.currentStepNumber}',
                ),
                stage: stage,
                reference: reference,
                starter: starter,
              ),
            ),
        ],
      ],
    );
  }
}

class _CurrentStageCard extends StatefulWidget {
  const _CurrentStageCard({
    super.key,
    required this.stage,
    required this.reference,
    this.starter,
  });

  final CurrentGameStage stage;
  final GameAttemptPreviewArgs reference;
  final ApiGameAttemptStarter? starter;

  @override
  State<_CurrentStageCard> createState() => _CurrentStageCardState();
}

class _CurrentStageCardState extends State<_CurrentStageCard> {
  Future<Uint8List>? _cluePictureFuture;
  MemoryImage? _cluePictureImage;
  int _clueRequestVersion = 0;

  @override
  void initState() {
    super.initState();
    _prepareCluePicture();
  }

  void _clearCluePicture() {
    _clueRequestVersion++;
    _cluePictureImage?.evict();
    _cluePictureImage = null;
    _cluePictureFuture = null;
  }

  void _prepareCluePicture() {
    if (widget.stage.hasPhotoHint && widget.starter != null) {
      _cluePictureFuture = _loadCluePicture();
    }
  }

  Future<Uint8List> _loadCluePicture() async {
    final version = _clueRequestVersion;
    final bytes = await widget.starter!.readCurrentStagePicture(
      widget.reference,
      stepNumber: widget.stage.currentStepNumber,
    );

    if (!mounted || version != _clueRequestVersion) {
      throw StateError('Clue request is no longer current.');
    }

    _cluePictureImage = MemoryImage(bytes);
    return bytes;
  }

  @override
  void didUpdateWidget(covariant _CurrentStageCard oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.stage.gameId != widget.stage.gameId ||
        oldWidget.stage.attemptId != widget.stage.attemptId ||
        oldWidget.stage.currentStepNumber != widget.stage.currentStepNumber ||
        oldWidget.stage.hasPhotoHint != widget.stage.hasPhotoHint ||
        oldWidget.stage.progressStatus != widget.stage.progressStatus ||
        oldWidget.starter != widget.starter) {
      _clearCluePicture();
      _prepareCluePicture();
    }
  }

  @override
  void dispose() {
    _clearCluePicture();
    super.dispose();
  }

  void _retryCluePicture() {
    setState(() {
      _clearCluePicture();
      _prepareCluePicture();
    });
  }

  Widget _cluePictureError() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Icon(
        Icons.broken_image_outlined,
        size: 38,
        color: GameImperial.gold,
      ),
      const SizedBox(height: 8),
      const Text('Clue picture unavailable', textAlign: TextAlign.center),
      TextButton.icon(
        onPressed: widget.starter == null ? null : _retryCluePicture,
        icon: const Icon(Icons.refresh),
        label: const Text('Retry picture'),
      ),
    ],
  );

  Widget _cluePictureLoading() => const Padding(
    padding: EdgeInsets.all(24),
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(color: GameImperial.gold),
          SizedBox(height: 12),
          Text('Loading creator clue picture...'),
        ],
      ),
    ),
  );

  Widget _buildCluePicture() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 10),
      const Text(
        'CREATOR PHOTO CLUE',
        style: TextStyle(
          color: GameImperial.navy,
          fontSize: 13,
          fontWeight: FontWeight.w900,
          letterSpacing: 1.1,
        ),
      ),
      const SizedBox(height: 10),
      Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: GameImperial.gold, width: 1.5),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: FutureBuilder<Uint8List>(
            future: _cluePictureFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return _cluePictureLoading();
              }

              if (snapshot.hasError ||
                  !snapshot.hasData ||
                  _cluePictureImage == null) {
                return _cluePictureError();
              }

              return Image(
                image: _cluePictureImage!,
                height: 230,
                width: double.infinity,
                fit: BoxFit.contain,
                loadingBuilder: (context, child, progress) {
                  if (progress == null) return child;
                  return _cluePictureLoading();
                },
                errorBuilder: (context, error, stackTrace) =>
                    _cluePictureError(),
              );
            },
          ),
        ),
      ),
      const SizedBox(height: 8),
      const Text(
        'Use this picture as a clue to find the correct location.',
        style: TextStyle(color: GameImperial.navy, fontSize: 13, height: 1.4),
      ),
    ],
  );

  String? _photoPath;
  bool _openingCamera = false;
  bool _submitting = false;
  String? _submitError;

  Future<void> _submitProof() async {
    final photo = _photoPath;
    final starter = widget.starter;
    if (_submitting ||
        photo == null ||
        starter == null ||
        widget.stage.progressStatus == 'WaitingForVerification') {
      return;
    }
    setState(() {
      _submitting = true;
      _submitError = null;
    });
    try {
      final receipt = await starter.submitCurrentStageProof(
        widget.reference,
        photo,
        expectedStepNumber: widget.stage.currentStepNumber,
      );
      if (!mounted) return;
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => GameProofSubmittedScreen(
            gameId: widget.reference.gameId,
            attemptId: widget.reference.attemptId!,
            evidenceId: receipt.evidenceId,
          ),
        ),
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(
        () => _submitError = switch (error.statusCode) {
          401 => 'Please sign in again to submit this proof.',
          403 => 'This proof capture was rejected by the server.',
          409 =>
            error.apiMessage == null
                ? 'The server rejected this proof (HTTP 409). Refresh the attempt status and retry.'
                : '${error.apiCode ?? 'HTTP 409'}: ${error.apiMessage}',
          503 =>
            'Proof storage is unavailable. Your photo is still on this device; retry when the service is back.',
          _ => 'Could not submit proof to the server. Please retry.',
        },
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _capturePhoto() async {
    if (_openingCamera ||
        widget.stage.progressStatus == 'WaitingForVerification') {
      return;
    }
    setState(() => _openingCamera = true);
    try {
      final path = await Navigator.of(context).push<String>(
        MaterialPageRoute(
          builder: (_) => const HunterLiveCameraScreen(
            videoMode: false,
            purpleTheme: false,
            screenLabel: 'GAME PLAYER',
          ),
        ),
      );
      if (mounted && path != null) setState(() => _photoPath = path);
    } finally {
      if (mounted) setState(() => _openingCamera = false);
    }
  }

  @override
  Widget build(BuildContext context) => GameImperialCard(
    child: widget.stage.progressStatus == 'WaitingForVerification'
        ? const WayhunterUnavailableView(
            title: 'Pending Admin approval',
            message:
                'Your proof has been submitted. Refresh the attempt status after Admin reviews it.',
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 13,
            children: [
              GameImperialHero(
                eyebrow: 'CURRENT CHALLENGE',
                title:
                    'Stage ${widget.stage.currentStepNumber} of ${widget.stage.totalSteps}',
                subtitle: 'Deadline: ${_utc(widget.stage.deadline)}',
                icon: Icons.my_location_rounded,
                mode: 'mission',
              ),

              const Text(
                'YOUR STAGE CLUE',
                style: TextStyle(
                  color: GameImperial.gold,
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.3,
                ),
              ),

              Container(
                padding: const EdgeInsets.all(15),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF8E7),
                  borderRadius: BorderRadius.circular(12),
                  border: const Border(
                    left: BorderSide(color: GameImperial.gold, width: 3),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 8,
                  children: [
                    if (widget.stage.textHints.isEmpty)
                      const Text('No text clue is available for this stage.'),

                    for (final hint in widget.stage.textHints)
                      Text(
                        hint,
                        style: const TextStyle(
                          color: GameImperial.navy,
                          fontSize: 16,
                          height: 1.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),

                    if (widget.stage.hasPhotoHint) _buildCluePicture(),
                  ],
                ),
              ),

              const Text(
                'LIVE PHOTO EVIDENCE',
                style: TextStyle(
                  color: GameImperial.blue,
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.3,
                ),
              ),

              if (_photoPath case final path?) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(15),
                  child: Image.file(
                    File(path),
                    height: 180,
                    width: double.infinity,
                    fit: BoxFit.cover,
                  ),
                ),

                GameImperialButton(
                  label: 'Retake photo',
                  onPressed: _openingCamera || _submitting
                      ? null
                      : _capturePhoto,
                  icon: const Icon(Icons.replay),
                ),
              ] else ...[
                const GameImperialScanner(),

                GameImperialButton(
                  label: _openingCamera
                      ? 'Opening camera...'
                      : 'Capture live photo',
                  onPressed: _openingCamera || _submitting
                      ? null
                      : _capturePhoto,
                  icon: const Icon(Icons.camera_alt_outlined),
                ),
              ],

              if (_submitError case final error?)
                _GameInfoStrip(
                  icon: Icons.error_outline,
                  fill: const Color(0xFFFFE8EA),
                  ink: const Color(0xFF9B2635),
                  title: 'Proof not submitted',
                  subtitle: error,
                ),

              GameImperialButton(
                label: _submitting ? 'Uploading proof...' : 'Submit Proof',
                onPressed:
                    _photoPath == null ||
                        _submitting ||
                        _openingCamera ||
                        widget.starter == null
                    ? null
                    : _submitProof,
                icon: _submitting
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.send_outlined),
              ),
            ],
          ),
  );
}

class GameProofSubmittedScreen extends StatelessWidget {
  const GameProofSubmittedScreen({
    super.key,
    required this.gameId,
    required this.attemptId,
    required this.evidenceId,
  });

  final String gameId;
  final String attemptId;
  final String evidenceId;

  static const _navy = Color(0xFF062348);
  static const _blue = Color(0xFF0878C8);
  static const _gold = Color(0xFFD4AF37);
  static const _green = Color(0xFF16875B);

  static const _radius = BorderRadius.only(
    topLeft: Radius.circular(8),
    topRight: Radius.circular(32),
    bottomLeft: Radius.circular(32),
    bottomRight: Radius.circular(8),
  );

  @override
  Widget build(BuildContext context) {
    final motion = GameImperial.motion(context);

    return GameImperialPage(
      children: [
        const GameImperialHeader(
          title: 'Game Submission',
          subtitle: 'Every adventure is a new achievement.',
          showBack: false,
        ),

        TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0, end: 1),
          duration: motion ? const Duration(milliseconds: 850) : Duration.zero,
          curve: Curves.easeOutCubic,
          builder: (context, value, child) {
            return Opacity(
              opacity: value.clamp(0.0, 1.0).toDouble(),
              child: Transform.translate(
                offset: Offset(0, 24 * (1 - value)),
                child: child,
              ),
            );
          },
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: _radius,
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Colors.white, Color(0xFFF0F7FF), Colors.white],
              ),
              border: Border.all(color: const Color(0xFF79B8F5), width: 1.3),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x200078D4),
                  blurRadius: 25,
                  offset: Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _successHero(context),

                const SizedBox(height: 16),

                _pendingCard(context),

                const SizedBox(height: 24),

                const Text(
                  'SUBMISSION JOURNEY',
                  style: TextStyle(
                    color: _navy,
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.6,
                  ),
                ),

                const SizedBox(height: 14),

                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFFDCEBFA)),
                  ),
                  child: Column(
                    children: [
                      _journeyStep(
                        icon: Icons.cloud_done_rounded,
                        title: 'Proof uploaded',
                        subtitle: 'Successfully received by the server.',
                        status: 'COMPLETED',
                        color: _green,
                        fill: const Color(0xFFE5F6EE),
                        last: false,
                      ),
                      _journeyStep(
                        icon: Icons.fact_check_outlined,
                        title: 'Admin verification',
                        subtitle: 'Your evidence is awaiting review.',
                        status: 'PENDING',
                        color: const Color(0xFF9A6809),
                        fill: const Color(0xFFFFF3D6),
                        last: false,
                      ),
                      _journeyStep(
                        icon: Icons.emoji_events_outlined,
                        title: 'Reward decision',
                        subtitle: 'No reward has been confirmed yet.',
                        status: 'LOCKED',
                        color: const Color(0xFF64748B),
                        fill: const Color(0xFFEDF3FA),
                        last: true,
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 18),

                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEAF3FF),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFD4E6FA)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(
                            Icons.verified_user_outlined,
                            color: _blue,
                            size: 19,
                          ),
                          SizedBox(width: 8),
                          Text(
                            'Evidence reference',
                            style: TextStyle(
                              color: _navy,
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      SelectableText(
                        evidenceId,
                        style: const TextStyle(
                          color: Color(0xFF516B89),
                          fontSize: 11,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),

                GameImperialButton(
                  label: 'View My Game Attempts',
                  onPressed: () =>
                      const AppDestination(myGameAttemptsRoute).open(context),
                  icon: const Icon(Icons.sports_esports_outlined),
                ),

                const SizedBox(height: 8),

                TextButton(
                  onPressed: () =>
                      Navigator.of(context).popUntil((route) => route.isFirst),
                  child: const Text(
                    'Back to Game Zone',
                    style: TextStyle(
                      color: _blue,
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _successHero(BuildContext context) {
    return Column(
      children: [
        const SizedBox(height: 8),

        const Center(child: GameImperialSuccess()),

        const SizedBox(height: 16),

        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF5DC),
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: const Color(0xFFE9CE83)),
          ),
          child: const Text(
            'ADVENTURE MILESTONE',
            style: TextStyle(
              color: Color(0xFF926409),
              fontSize: 10,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.5,
            ),
          ),
        ),

        const SizedBox(height: 15),

        const Text(
          'Proof Submitted\nSuccessfully!',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: _navy,
            fontSize: 28,
            fontWeight: FontWeight.w900,
            height: 1.15,
            letterSpacing: -0.7,
          ),
        ),

        const SizedBox(height: 10),

        const Text(
          'Your proof has been safely received.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Color(0xFF57708D), fontSize: 14, height: 1.6),
        ),

        const SizedBox(height: 18),

        Container(
          width: 72,
          height: 3,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(4),
            gradient: const LinearGradient(
              colors: [Color(0xFFFFEDB3), _gold, Color(0xFFFFEDB3)],
            ),
          ),
        ),
      ],
    );
  }

  Widget _pendingCard(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFFFF8E7), Color(0xFFFFE9B2)],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE9CB75)),
      ),
      child: Row(
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0.65, end: 1),
            duration: GameImperial.motion(context)
                ? const Duration(milliseconds: 800)
                : Duration.zero,
            curve: Curves.easeOutBack,
            builder: (context, value, child) =>
                Transform.scale(scale: value, child: child),
            child: Container(
              width: 46,
              height: 46,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0xFFFFD977),
              ),
              child: const Icon(
                Icons.hourglass_top_rounded,
                color: Color(0xFF926409),
                size: 26,
              ),
            ),
          ),

          const SizedBox(width: 12),

          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Pending Admin approval',
                  style: TextStyle(
                    color: Color(0xFF845507),
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                SizedBox(height: 5),
                Text(
                  'Stage progress will update after review.',
                  style: TextStyle(
                    color: Color(0xFF8C7245),
                    fontSize: 12,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _journeyStep({
    required IconData icon,
    required String title,
    required String subtitle,
    required String status,
    required Color color,
    required Color fill,
    required bool last,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: fill,
                shape: BoxShape.circle,
                border: Border.all(color: color.withAlpha(70)),
              ),
              child: Icon(icon, color: color, size: 23),
            ),
            if (!last)
              Container(
                height: 42,
                width: 2,
                margin: const EdgeInsets.symmetric(vertical: 5),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [color.withAlpha(140), const Color(0xFFDDE8F4)],
                  ),
                ),
              ),
          ],
        ),

        const SizedBox(width: 12),

        Expanded(
          child: Padding(
            padding: EdgeInsets.only(top: 2, bottom: last ? 0 : 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: color,
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                  ),
                ),

                const SizedBox(height: 5),

                Text(
                  subtitle,
                  style: const TextStyle(
                    color: Color(0xFF5B718B),
                    fontSize: 12,
                    height: 1.5,
                  ),
                ),

                const SizedBox(height: 7),

                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: fill,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    status,
                    style: TextStyle(
                      color: color,
                      fontSize: 9,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.9,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _CompletedAdventureCard extends StatelessWidget {
  const _CompletedAdventureCard();

  @override
  Widget build(BuildContext context) {
    return GameImperialCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          const Center(child: GameImperialSuccess()),
          const Text(
            'Game Completed!',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: GameImperial.navy,
              fontSize: 27,
              fontWeight: FontWeight.w900,
            ),
          ),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF3D6),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFFE5C66F)),
            ),
            child: const Column(
              spacing: 10,
              children: [
                Icon(
                  Icons.hourglass_top_rounded,
                  color: Color(0xFFA87912),
                  size: 36,
                ),
                Text(
                  'Winner decision not confirmed',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Color(0xFF946407),
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Text(
                  'Your attempt is completed. Refresh your status to check for a verified winner decision.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: GameImperial.muted, height: 1.5),
                ),
              ],
            ),
          ),
          GameImperialButton(
            label: 'View My Game Attempts',
            icon: const Icon(Icons.history_rounded),
            onPressed: () =>
                const AppDestination(myGameAttemptsRoute).open(context),
          ),
        ],
      ),
    );
  }
}

class _VerifiedWinnerCard extends StatelessWidget {
  const _VerifiedWinnerCard({required this.attempt});

  final MyGameAttempt attempt;

  static const _navy = Color(0xFF071F42);
  static const _blue = Color(0xFF075DA5);
  static const _gold = Color(0xFFD4AF37);
  static const _green = Color(0xFF16875B);

  @override
  Widget build(BuildContext context) {
    final motion = GameImperial.motion(context);
    final reward = attempt.rewardCoins;

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: motion ? const Duration(milliseconds: 1100) : Duration.zero,
      curve: Curves.easeOutCubic,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, 18 * (1 - value)),
          child: child,
        ),
      ),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Colors.white, Color(0xFFEAF4FF), Color(0xFFFFFAEC)],
          ),
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(9),
            topRight: Radius.circular(32),
            bottomLeft: Radius.circular(32),
            bottomRight: Radius.circular(9),
          ),
          border: Border.all(color: _gold, width: 1.5),
          boxShadow: const [
            BoxShadow(
              color: Color(0x220755A5),
              blurRadius: 24,
              offset: Offset(0, 9),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            _celebration(context),

            Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFEFC1),
                  borderRadius: BorderRadius.circular(30),
                  border: Border.all(color: _gold),
                ),
                child: const Text(
                  'VERIFIED GAME WINNER',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Color(0xFF906008),
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.3,
                  ),
                ),
              ),
            ),

            const Text(
              'Congratulations!',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _navy,
                fontSize: 30,
                height: 1.15,
                fontWeight: FontWeight.w900,
                letterSpacing: -1,
              ),
            ),

            const Text(
              'You Won the Adventure!',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _blue,
                fontSize: 21,
                fontWeight: FontWeight.w800,
              ),
            ),

            const Text(
              'Your adventure has been verified and approved by an Admin.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: GameImperial.muted,
                fontSize: 14,
                height: 1.6,
              ),
            ),

            _rewardCard(context, reward),

            Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: const Color(0xFFE7F7EF),
                borderRadius: BorderRadius.circular(15),
                border: Border.all(color: const Color(0xFFB6E3CB)),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.verified_rounded, color: _green, size: 24),
                  SizedBox(width: 9),
                  Flexible(
                    child: Text(
                      'Winner verified by Admin',
                      style: TextStyle(
                        color: _green,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            GameImperialButton(
              label: 'View My Game Attempts',
              icon: const Icon(Icons.emoji_events_outlined),
              onPressed: () =>
                  const AppDestination(myGameAttemptsRoute).open(context),
            ),

            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text(
                'Back',
                style: TextStyle(color: _blue, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _celebration(BuildContext context) {
    return SizedBox(
      height: 190,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: 1),
        duration: GameImperial.motion(context)
            ? const Duration(milliseconds: 1600)
            : Duration.zero,
        curve: Curves.easeOutCubic,
        builder: (context, value, child) {
          return Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: CustomPaint(painter: _WinnerConfettiPainter(value)),
              ),
              Transform.scale(scale: 0.65 + value * 0.35, child: child),
            ],
          );
        },
        child: Container(
          width: 135,
          height: 135,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const RadialGradient(
              colors: [Color(0xFFFFF9DF), Color(0xFFFFE29A)],
            ),
            border: Border.all(color: _gold, width: 3),
            boxShadow: const [
              BoxShadow(
                color: Color(0x44D4AF37),
                blurRadius: 30,
                spreadRadius: 4,
              ),
            ],
          ),
          child: ShaderMask(
            shaderCallback: (bounds) => const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFFFEBA2), Color(0xFFD4AF37), Color(0xFFA36B0B)],
            ).createShader(bounds),
            child: const Icon(
              Icons.emoji_events_rounded,
              color: Colors.white,
              size: 92,
            ),
          ),
        ),
      ),
    );
  }

  Widget _rewardCard(BuildContext context, int? reward) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_navy, Color(0xFF104A83), _blue],
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _gold, width: 1.5),
        boxShadow: const [
          BoxShadow(
            color: Color(0x330755A5),
            blurRadius: 18,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        spacing: 12,
        children: [
          Container(
            width: 64,
            height: 64,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(
                colors: [
                  Color(0xFFFFE9A5),
                  Color(0xFFC59529),
                  Color(0xFFFFD56A),
                ],
              ),
              border: Border.all(color: const Color(0xFFFFEEB3), width: 3),
            ),
            child: const Text(
              'W',
              style: TextStyle(
                color: Color(0xFF80550D),
                fontSize: 32,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),

          const Text(
            'WINNER REWARD',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Color(0xFFFFE8A0),
              fontSize: 12,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.7,
            ),
          ),

          if (reward != null && reward > 0) ...[
            TweenAnimationBuilder<int>(
              tween: IntTween(begin: 0, end: reward),
              duration: GameImperial.motion(context)
                  ? const Duration(milliseconds: 1300)
                  : Duration.zero,
              curve: Curves.easeOutCubic,
              builder: (context, amount, child) => Text(
                '+$amount Coins',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xFFFFD76C),
                  fontSize: 36,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            const Text(
              'Successfully credited to your wallet',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white, fontSize: 13, height: 1.5),
            ),
          ] else ...[
            const Text(
              'Reward not yet confirmed',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Color(0xFFFFD76C),
                fontSize: 22,
                fontWeight: FontWeight.w800,
              ),
            ),
            const Text(
              'Refresh your status to check the reward.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white, height: 1.5),
            ),
          ],
        ],
      ),
    );
  }
}

class _WinnerConfettiPainter extends CustomPainter {
  const _WinnerConfettiPainter(this.progress);

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    const colors = [
      Color(0xFFD4AF37),
      Color(0xFFFFD76C),
      Color(0xFF2186D8),
      Color(0xFF8CC8FF),
    ];

    for (var i = 0; i < 36; i++) {
      final x = size.width * ((i * 37 % 100) / 100);
      final y = size.height * ((i * 23 % 100) / 100);

      final paint = Paint()
        ..color = colors[i % colors.length].withAlpha((220 * progress).round());

      canvas.save();

      canvas.translate(
        size.width / 2 + (x - size.width / 2) * progress,
        size.height / 2 + (y - size.height / 2) * progress,
      );

      canvas.rotate(i * 0.45 + progress * 2);

      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset.zero,
            width: i.isEven ? 4 : 3,
            height: i.isEven ? 9 : 6,
          ),
          const Radius.circular(1.5),
        ),
        paint,
      );

      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _WinnerConfettiPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class _AttemptSummary extends StatelessWidget {
  const _AttemptSummary({
    required this.attempt,
    this.reader,
    this.openProgress,
  });

  final MyGameAttempt attempt;
  final GamesReader? reader;
  final VoidCallback? openProgress;

  @override
  Widget build(BuildContext context) => GameImperialCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 9,
      children: [
        if (reader case final source?)
          FutureBuilder<PublicGameDetails?>(
            future: source.readGame(attempt.gameId),
            builder: (context, snapshot) => Text(
              snapshot.data?.game.title ?? 'Game details unavailable',
              style: const TextStyle(
                color: GameImperial.navy,
                fontSize: 19,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),

        Align(
          alignment: Alignment.centerLeft,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: attempt.status == GameAttemptStatus.waitingForVerification
                  ? const Color(0xFFFFF2D0)
                  : const Color(0xFFEAF3FF),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              attempt.status.label,
              style: TextStyle(
                color:
                    attempt.status == GameAttemptStatus.waitingForVerification
                    ? const Color(0xFF946407)
                    : GameImperial.blue,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),

        Text(
          'Current stage: ${attempt.currentStepNumber} of ${attempt.totalSteps}',
          style: const TextStyle(
            color: GameImperial.blue,
            fontWeight: FontWeight.w800,
          ),
        ),

        if (attempt.totalSteps > 0)
          TweenAnimationBuilder<double>(
            tween: Tween<double>(
              begin: 0,
              end: ((attempt.currentStepNumber - 1) / attempt.totalSteps)
                  .clamp(0.0, 1.0)
                  .toDouble(),
            ),
            duration: GameImperial.motion(context)
                ? const Duration(milliseconds: 700)
                : Duration.zero,
            builder: (context, value, child) => LinearProgressIndicator(
              value: value,
              minHeight: 6,
              color: GameImperial.sapphire,
              backgroundColor: const Color(0xFFE1EDFA),
              borderRadius: BorderRadius.circular(6),
            ),
          ),

        Text('Started: ${_utc(attempt.startedAt)}'),

        if (attempt.deadline case final deadline?)
          Text('Deadline: ${_utc(deadline)}'),

        if (attempt.status == GameAttemptStatus.waitingForVerification)
          const _GameInfoStrip(
            icon: Icons.schedule_rounded,
            fill: Color(0xFFFFF5DF),
            ink: Color(0xFF946407),
            title: 'Proof submitted',
            subtitle: 'Waiting for Admin verification.',
          ),

        if (openProgress case final open?)
          GameImperialButton(
            label: 'View attempt progress',
            onPressed: open,
            icon: const Icon(Icons.explore_outlined),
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

String _utc(DateTime date) => '${date.toUtc().toString().split('.').first} UTC';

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
          GameImperialButton(
            label: refreshLabel,
            onPressed: _retry,
            icon: const Icon(Icons.refresh_rounded),
          ),
          content,
        ],
      );
    },
  );
}
