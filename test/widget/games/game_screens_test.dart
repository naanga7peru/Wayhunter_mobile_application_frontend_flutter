import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wayhunter_mobile/app/bootstrap/foundation_services.dart';
import 'package:wayhunter_mobile/app/router/app_routes.dart';
import 'package:wayhunter_mobile/app/wayhunter_app.dart';
import 'package:wayhunter_mobile/core/auth/session_controller.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/storage/credential_store.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_controls.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_states.dart';
import 'package:wayhunter_mobile/features/auth/presentation/views/sign_in_screen.dart';
import 'package:wayhunter_mobile/features/games/data/game_preview_drafts.dart';
import 'package:wayhunter_mobile/features/games/domain/game_attempt_recovery.dart';
import 'package:wayhunter_mobile/features/games/domain/game_draft.dart';
import 'package:wayhunter_mobile/features/games/presentation/game_creation.dart';
import 'package:wayhunter_mobile/features/games/presentation/game_navigation.dart';
import 'package:wayhunter_mobile/features/games/presentation/my_games.dart';
import 'package:wayhunter_mobile/shared/domain/models/navigation_refs.dart';

void main() {
  testWidgets('Creator clue flow is picture-only and keeps submission locked', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: CreateGameScreen(isCurrent: () => true)),
    );
    await tester.pump(const Duration(milliseconds: 16));

    expect(find.text('Picture clue *'), findsOneWidget);
    expect(find.text('Video clue *'), findsNothing);
    expect(find.text('Stage 1 hint'), findsOneWidget);
    expect(
      find.textContaining(
        'Secure upload, upload progress and server verification are unavailable',
      ),
      findsOneWidget,
    );
    expect(find.text('Submit for Admin approval'), findsOneWidget);
  });

  testWidgets('Creator form keeps picture-only clues and submission locked', (
    tester,
  ) async {
    await _openGameZone(tester);
    await _tap(tester, 'Create game');

    expect(find.text('Game information'), findsOneWidget);
    expect(find.text('Hunt location'), findsOneWidget);
    expect(find.text('Stage 1 hint'), findsOneWidget);
    expect(find.text('Picture clue *'), findsOneWidget);
    expect(find.text('Video clue *'), findsNothing);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Semantics &&
            widget.properties.button == true &&
            widget.properties.enabled == false,
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'Creator keeps a picture-only draft locked until server requirements exist',
    (tester) async {
      final transport = _GamesTransport()..respond = (_) async => _response([]);
      await _openAuthenticatedGameZone(tester, transport);
      await _tap(tester, 'Create game');
      await _enter(tester, 'Game title', 'Local trail');

      expect(find.text('Picture clue *'), findsOneWidget);
      expect(find.text('Video clue *'), findsNothing);
      expect(find.text('Local trail'), findsOneWidget);
      expect(
        tester
            .widget<WayhunterButton>(
              find.widgetWithText(
                WayhunterButton,
                'Submit for Admin approval',
              ),
            )
            .onPressed,
        isNull,
      );
      expect(transport.gameRequests, isEmpty);
    },
  );

  testWidgets('Account switching clears the previous Creator workspace', (
    tester,
  ) async {
    final transport = _GamesTransport()..respond = (_) async => _response([]);
    await _openAuthenticatedGameZone(tester, transport);
    await _tap(tester, 'Create game');
    await _enter(tester, 'Game title', 'Previous account trail');
    await _signOut(tester, transport);
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.first, 'second@example.invalid');
    await tester.enterText(fields.last, 'SyntheticPassword42');
    await _tapFinder(tester, find.widgetWithText(FilledButton, 'Sign In'));
    await _selectGameModule(tester);
    await _tap(tester, 'Create game');
    expect(find.text('Previous account trail'), findsNothing);
    expect(find.text('Game title'), findsOneWidget);
  });

  testWidgets('Creator submission remains locked without verified clues', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CreateGameScreen(isCurrent: () => true),
        ),
      ),
    );
    final button = find.widgetWithText(
      WayhunterButton,
      'Submit for Admin approval',
    );
    expect(tester.widget<WayhunterButton>(button).onPressed, isNull);
    expect(find.text('Video clue *'), findsNothing);
  });

  for (final kind in [ApiError.conflict, ApiError.network]) {
    testWidgets(
      'Creator does not send an unverified submission after ${kind.name}',
      (tester) async {
        final transport = _GamesTransport()
          ..respond = (_) async =>
              _response(null, kind == ApiError.conflict ? 409 : 503);
        await _openAuthenticatedGameZone(tester, transport);
        await _tap(tester, 'Create game');
        final button = find.widgetWithText(
          WayhunterButton,
          'Submit for Admin approval',
        );
        expect(tester.widget<WayhunterButton>(button).onPressed, isNull);
        expect(transport.gameRequests, isEmpty);
      },
    );
  }

  for (final (status, title) in [
    (401, 'Session expired'),
    (403, 'Game history access denied'),
    (404, 'Game history unavailable'),
  ]) {
    testWidgets('My Games handles HTTP $status without offering retry', (
      tester,
    ) async {
      final transport = _GamesTransport()
        ..respond = (_) async => _response(null, status);
      await _openAuthenticatedGameZone(tester, transport);
      await _tap(tester, 'My Games');
      expect(find.text(title), findsOneWidget);
      expect(find.text('Retry'), findsNothing);
    });
  }

  testWidgets('Play game and My Games open separately from Game Arena', (
    tester,
  ) async {
    await _openGameZone(tester);
    await _tap(tester, 'Play game');
    expect(find.text('Live discovery unavailable'), findsOneWidget);
    await tester.pageBack();
    await _pumpFrames(tester);
    await _tap(tester, 'My Games');
    expect(find.text('Game history unavailable'), findsOneWidget);
    expect(find.text('Approved'), findsNothing);

    await _tap(tester, 'View development demo');
    expect(find.text('Development demo data'), findsOneWidget);
    for (final status in ['Pending', 'Approved', 'Rejected', 'Archived']) {
      expect(find.text(status), findsOneWidget);
    }
    expect(find.text('Development example'), findsNWidgets(4));
    expect(find.textContaining('Sample reason:'), findsOneWidget);

    await _tap(tester, 'Return to My Games');
    expect(find.text('Game history unavailable'), findsOneWidget);
    expect(find.text('Development demo data'), findsNothing);
    await tester.pageBack();
    await _pumpFrames(tester);
    expect(find.byType(GameZoneScreen), findsOneWidget);
  });

  testWidgets('My Games loads, handles read errors and retries to empty', (
    tester,
  ) async {
    final firstRead = Completer<List<CreatedGameSummary>>();
    var reads = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MyGamesScreen(
            loadHistory: () async => ++reads == 1 ? firstRead.future : [],
          ),
        ),
      ),
    );
    expect(find.byType(WayhunterLoadingView), findsOneWidget);
    firstRead.completeError(StateError('Private diagnostic'));
    await _pumpFrames(tester);
    expect(find.text('Could not load games'), findsOneWidget);
    expect(find.text('Private diagnostic'), findsNothing);

    await _tap(tester, 'Retry');
    expect(reads, 2);
    expect(find.text('No games yet'), findsOneWidget);
    expect(find.text('View development demo'), findsNothing);
  });

  testWidgets('My Games retries backend unavailability and network errors', (
    tester,
  ) async {
    var reads = 0;
    final transport = _GamesTransport()
      ..respond = (_) async => switch (++reads) {
        1 => _response(null, 503),
        2 => throw const TransportFailure(),
        _ => _response([]),
      };
    await _openAuthenticatedGameZone(tester, transport);
    await _tap(tester, 'My Games');
    expect(
      find.text('The Games service is unavailable right now.'),
      findsOneWidget,
    );
    await _tap(tester, 'Retry');
    expect(find.text('Check your connection and try again.'), findsOneWidget);
    await _tap(tester, 'Retry');
    expect(find.text('No games yet'), findsOneWidget);
    expect(reads, 3);
  });

  testWidgets(
    'Discovery loads server games, opens details and keeps demo isolated',
    (tester) async {
      final pending = Completer<TransportResponse>();
      final now = DateTime.now().toUtc();
      final game = {
        'gameId': _gameId,
        'title': 'Live trail',
        'description': 'A server description.',
        'durationMinutes': 30,
        'publishedAtUtc': now.toIso8601String(),
        'expiresAtUtc': now.add(const Duration(days: 30)).toIso8601String(),
      };
      final transport = _GamesTransport()
        ..respond = (request) async => request.uri.path.endsWith(_gameId)
            ? _response({...game, 'stageCount': 3})
            : pending.future;
      await _openAuthenticatedGameZone(tester, transport);
      await tester.tap(find.text('Play Game'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(WayhunterLoadingView), findsOneWidget);
      pending.complete(_response([game]));
      await _pumpFrames(tester);
      expect(find.text('Live trail'), findsOneWidget);
      expect(find.text('Coastal Clues'), findsNothing);

      await _tap(tester, 'Live trail');
      expect(find.text('Stages: 3'), findsOneWidget);
      expect(
        tester
            .widget<WayhunterButton>(
              find.widgetWithText(WayhunterButton, 'Accept Game'),
            )
            .onPressed,
        isNull,
      );
      expect(
        transport.gameRequests.last.uri.path,
        '/api/mobile/games/$_gameId',
      );
      await tester.pageBack();
      await _pumpFrames(tester);
      await _tap(tester, 'Browse DEMO games');
      expect(find.text('Coastal Clues'), findsOneWidget);
      expect(find.text('Live trail'), findsNothing);
      expect(transport.gameRequests, hasLength(2));
      await _signOut(tester, transport);
      expect(find.text('Live trail'), findsNothing);
    },
  );

  testWidgets(
    'Discovery retries unavailable and failed reads before showing empty',
    (tester) async {
      final results = [
        _response(null, 503),
        _response(null, 409),
        _response([]),
      ];
      final transport = _GamesTransport()
        ..respond = (_) async => results.removeAt(0);
      await _openAuthenticatedGameZone(tester, transport);
      await _tap(tester, 'Play Game');
      expect(find.text('Games service unavailable'), findsOneWidget);
      await _tap(tester, 'Retry');
      expect(find.text('Could not load Games data'), findsOneWidget);
      await _tap(tester, 'Retry');
      expect(find.text('No available games'), findsOneWidget);
      expect(find.text('Coastal Clues'), findsNothing);
      expect(transport.gameRequests, hasLength(3));
    },
  );

  testWidgets(
    'Accepting an eligible game starts an attempt and opens its current stage',
    (tester) async {
      final transport = _GamesTransport()
        ..respond = (request) async => switch (request.uri.path) {
          '/api/mobile/games' => _response([
            _publishedGame(),
            _publishedGame(
              id: _otherGameId,
              expiryOffset: const Duration(days: -1),
              title: 'Expired trail',
            ),
          ]),
          '/api/mobile/games/$_gameId' => _response({
            ..._publishedGame(),
            'stageCount': 3,
            'hiddenAnswer': 'SECRET fixture answer',
            'stages': [
              {'textHint': 'SECRET fixture clue'},
            ],
          }),
          '/api/mobile/games/$_gameId/attempts' => _response({
            'attemptId': _attemptId,
            'gameId': _gameId,
            'startedAtUtc': DateTime.now()
                .toUtc()
                .subtract(const Duration(minutes: 1))
                .toIso8601String(),
            'deadlineUtc': DateTime.now()
                .toUtc()
                .add(const Duration(minutes: 30))
                .toIso8601String(),
            'currentStepNumber': 1,
            'resumedExistingAttempt': false,
          }, 201),
          _attemptsPath => _response([_activeAttempt()]),
          '/api/mobile/games/$_gameId/attempts/$_attemptId/current-stage' =>
            _response({
              'attemptId': _attemptId,
              'gameId': _gameId,
              'currentStepNumber': 2,
              'totalSteps': 3,
              'progressStatus': 'InProgress',
              'deadlineUtc': DateTime.now()
                  .toUtc()
                  .add(const Duration(minutes: 10))
                  .toIso8601String(),
              'textHints': ['Look beside the old fort.'],
              'hasPhotoHint': false,
            }),
          _ => fail('Unexpected request to ${request.uri.path}'),
        };
      await _openAuthenticatedGameZone(tester, transport);
      await _tap(tester, 'Play Game');
      expect(find.text('Expired trail'), findsNothing);
      await _tap(tester, 'Published trail');
      expect(find.text('Stages: 3'), findsOneWidget);
      expect(
        find.textContaining('server checks player eligibility'),
        findsOneWidget,
      );
      expect(find.textContaining('SECRET fixture'), findsNothing);
      expect(find.text('Open read-only play preview'), findsNothing);
      await _tap(tester, 'Accept Game');
      await _pumpFrames(tester);
      expect(
        find.text('Your attempt and current stage come from the server.'),
        findsOneWidget,
      );
      expect(find.text('Stage 2 of 3'), findsOneWidget);
      expect(find.text('Look beside the old fort.'), findsOneWidget);
      expect(
        transport.gameRequests.map((r) => (r.method, r.uri.path)),
        containsAll([
          (ApiMethod.post, '/api/mobile/games/$_gameId/attempts'),
          (ApiMethod.get, _attemptsPath),
          (
            ApiMethod.get,
            '/api/mobile/games/$_gameId/attempts/$_attemptId/current-stage',
          ),
        ]),
      );
      expect(find.text('Start attempt'), findsNothing);
      expect(find.textContaining('SECRET fixture'), findsNothing);
      expect(find.textContaining('Coins'), findsNothing);
    },
  );

  testWidgets('Expired and unavailable public details cannot open play', (
    tester,
  ) async {
    final transport = _GamesTransport()
      ..respond = (request) async => request.uri.path.endsWith(_otherGameId)
          ? _response(null, 404)
          : _response({
              ..._publishedGame(expiryOffset: const Duration(days: -1)),
              'stageCount': 2,
            });
    await _openAuthenticatedGameZone(tester, transport);
    for (final (id, label) in [
      (_gameId, 'Game has expired'),
      (_otherGameId, 'Game not found'),
    ]) {
      unawaited(
        _navigator(tester).pushNamed<void>(gameDetailsRoute, arguments: id),
      );
      await _pumpFrames(tester);
      expect(find.text(label), findsOneWidget);
      await tester.pageBack();
      await _pumpFrames(tester);
    }
    expect(
      transport.gameRequests.map((r) => r.method),
      everyElement(ApiMethod.get),
    );
  });

  testWidgets('Owner history recovers progress and guards a pending refresh', (
    tester,
  ) async {
    final refresh = Completer<TransportResponse>();
    var reads = 0;
    final transport = _GamesTransport()
      ..respond = (request) async {
        expect(request.uri.path, _attemptsPath);
        if (++reads == 3) return refresh.future;
        return _response([
          {
            ..._activeAttempt(),
            'photoUrl': 'SECRET fixture proof',
            'answer': 'SECRET fixture answer',
          },
        ]);
      };
    await _openAuthenticatedGameZone(tester, transport);
    await _tap(tester, 'My Game Attempts');
    await _tap(tester, 'View attempt progress');
    expect(find.text('Recovery available'), findsOneWidget);
    expect(find.text('In progress'), findsOneWidget);
    expect(find.text('Current step: 2 of 3'), findsOneWidget);
    expect(find.text('Resume'), findsNothing);
    expect(find.text('Completed'), findsNothing);
    expect(find.textContaining('SECRET fixture'), findsNothing);
    final button = find.widgetWithText(
      WayhunterButton,
      'Refresh attempt status',
    );
    final callback = tester.widget<WayhunterButton>(button).onPressed!;
    callback();
    callback();
    await tester.pump();
    expect(reads, 3);
    expect(find.bySemanticsLabel('Loading attempt status'), findsOneWidget);
    refresh.complete(_response([]));
    await _pumpFrames(tester);
    expect(find.text('Attempt status could not be confirmed'), findsOneWidget);
    expect(find.text('In progress'), findsNothing);
    expect(find.text('Attempt ID: $_attemptId'), findsNothing);
  });

  testWidgets(
    'Preview distinguishes an expired attempt and a missing deadline',
    (tester) async {
      var reads = 0;
      final transport = _GamesTransport()
        ..respond = (_) async => _response([
          ++reads == 1
              ? _activeAttempt(expired: true)
              : {..._activeAttempt(), 'deadlineUtc': null, 'status': 2},
        ]);
      await _openAuthenticatedGameZone(tester, transport);
      await _openAttemptPreview(tester);
      await _pumpFrames(tester);
      expect(find.text('Attempt expired'), findsOneWidget);
      expect(find.text('In progress'), findsOneWidget);
      await _tap(tester, 'Refresh attempt status');
      expect(find.text('Recovery unavailable'), findsOneWidget);
      expect(find.text('Waiting for verification'), findsOneWidget);
      expect(find.text('Attempt expired'), findsNothing);
    },
  );

  testWidgets('Recovery retries unavailable history and network reads safely', (
    tester,
  ) async {
    var reads = 0;
    final transport = _GamesTransport()
      ..respond = (_) async => switch (++reads) {
        1 => _response(null, 503),
        2 => throw const TransportFailure(),
        _ => _response([_activeAttempt()]),
      };
    await _openAuthenticatedGameZone(tester, transport);
    await _openAttemptPreview(tester);
    await _pumpFrames(tester);
    expect(find.text('Recovery unavailable'), findsOneWidget);
    await _tap(tester, 'Retry');
    expect(find.text('Check your connection and try again.'), findsOneWidget);
    await _tap(tester, 'Retry');
    expect(find.text('Recovery available'), findsOneWidget);
    expect(
      transport.gameRequests.map((r) => r.uri.path),
      everyElement(_attemptsPath),
    );
  });

  for (final (status, title) in [
    (401, 'Session expired'),
    (403, 'Game access denied'),
    (404, 'Game unavailable'),
  ]) {
    testWidgets('Attempt preview handles HTTP $status without offering retry', (
      tester,
    ) async {
      final transport = _GamesTransport()
        ..respond = (_) async => _response(null, status);
      await _openAuthenticatedGameZone(tester, transport);
      await _openAttemptPreview(tester);
      await _pumpFrames(tester);
      expect(find.text(title), findsOneWidget);
      expect(find.text('Retry'), findsNothing);
    });
  }

  testWidgets('Leaving a pending attempt preview discards its old response', (
    tester,
  ) async {
    final pending = Completer<TransportResponse>();
    var reads = 0;
    final transport = _GamesTransport()
      ..respond = (_) async => ++reads == 1 ? pending.future : _response([]);
    await _openAuthenticatedGameZone(tester, transport);
    await _openAttemptPreview(tester);
    expect(find.bySemanticsLabel('Loading attempt status'), findsOneWidget);
    await tester.pageBack();
    await _pumpFrames(tester);
    await _openAttemptPreview(tester);
    await _pumpFrames(tester);
    pending.complete(_response([_activeAttempt()]));
    await _pumpFrames(tester);
    expect(find.text('No existing attempt'), findsOneWidget);
    expect(find.text('In progress'), findsNothing);
    expect(reads, 2);
  });

  testWidgets(
    'Player history discards the previous account response and stays separate from My Games',
    (tester) async {
      final previousAccount = Completer<TransportResponse>();
      final transport = _GamesTransport()
        ..respond = (request) async {
          if (request.uri.path == '/api/mobile/games/me') {
            return _response([
              {
                'gameId': _gameId,
                'title': 'Archived creator trail',
                'status': 3,
                'approvedAtUtc': '2026-10-20T10:00:00Z',
                'expiresAtUtc': '2026-11-19T10:00:00Z',
              },
            ]);
          }
          return request.headers['Authorization'] == 'Bearer first'
              ? previousAccount.future
              : _response([_attempt]);
        };
      final session = await _openAuthenticatedGameZone(tester, transport);
      await tester.ensureVisible(find.text('My Game Attempts'));
      await tester.tap(find.text('My Game Attempts'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(WayhunterLoadingView), findsOneWidget);

      await _signOut(tester, transport);
      expect(session.accessToken, isNull);
      expect(find.text('Player history'), findsNothing);

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.first, 'second@example.invalid');
      await tester.enterText(fields.last, 'SyntheticPassword42');
      await _tapFinder(tester, find.widgetWithText(FilledButton, 'Sign In'));
      expect(session.state.user?.id, 'second');
      expect(find.text('Choose your adventure'), findsOneWidget);
      expect(find.text('Player history'), findsNothing);
      expect(_navigator(tester).canPop(), isFalse);
      await _selectGameModule(tester);
      await _tap(tester, 'My Game Attempts');
      await _pumpFrames(tester);
      expect(find.text('Player history'), findsOneWidget);
      expect(find.text('Waiting for verification'), findsOneWidget);
      expect(find.text('Attempt ID: $_attemptId'), findsOneWidget);
      expect(find.text('Resume'), findsNothing);
      previousAccount.complete(
        _response([
          {..._attempt, 'status': 4},
        ]),
      );
      await _pumpFrames(tester);
      expect(find.text('Rejected'), findsNothing);
      expect(
        transport.gameRequests.map((r) => r.uri.path),
        everyElement('/api/mobile/games/me/attempts'),
      );
      expect(transport.gameRequests.map((r) => r.headers['Authorization']), [
        'Bearer first',
        'Bearer second',
      ]);
      await tester.pageBack();
      await _pumpFrames(tester);
      await _tap(tester, 'My Games');
      expect(find.text('Archived creator trail'), findsOneWidget);
      expect(find.text('Archived'), findsOneWidget);
      expect(find.text('Player history'), findsNothing);
      expect(find.text('Attempt ID: $_attemptId'), findsNothing);
      expect(transport.gameRequests, hasLength(3));
      expect(transport.gameRequests.last.uri.path, '/api/mobile/games/me');
      expect(
        transport.gameRequests.last.headers['Authorization'],
        'Bearer second',
      );
    },
  );

  testWidgets('Game routes reject unexpected arguments', (tester) async {
    await tester.pumpWidget(const WayhunterApp());
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    for (final route in [
      AppRoutes.games,
      createGameRoute,
      playGameRoute,
      gameDetailsRoute,
      myGameAttemptsRoute,
      AppRoutes.myGames,
    ]) {
      navigator.pushNamed<void>(route, arguments: 'unexpected');
      await _pumpFrames(tester);
      expect(find.text('This destination is unavailable.'), findsOneWidget);
      await tester.pageBack();
      await _pumpFrames(tester);
    }
  });

  testWidgets(
    'Refresh attempts reads current progress without sending a Game mutation',
    (tester) async {
      var reads = 0;
      final transport = _GamesTransport()
        ..respond = (request) async {
          expect(request.method, ApiMethod.get);
          expect(request.uri.path, '/api/mobile/games/me/attempts');
          expect(request.body, isNull);
          return _response([
            {..._attempt, 'status': ++reads == 1 ? 2 : 3},
          ]);
        };
      await _openAuthenticatedGameZone(tester, transport);
      await _tap(tester, 'My Game Attempts');
      expect(find.text('Waiting for verification'), findsOneWidget);
      await _tap(tester, 'Refresh attempts');
      expect(find.text('Completed'), findsOneWidget);
      expect(find.text('Waiting for verification'), findsNothing);
      expect(reads, 2);
    },
  );
}

Future<void> _openGameZone(WidgetTester tester) async {
  await tester.pumpWidget(const WayhunterApp());
  await _selectGameModule(tester);
}

Future<void> _fillDemoGame(WidgetTester tester) async {
  await _enter(tester, 'Game title', 'Local trail');
  await _enter(tester, 'Play duration (minutes)', '30');
  await _tap(tester, 'Stages and Hints');
  await _enter(tester, 'Stage 1 hint', 'Start near the bench.');
  await _tap(tester, 'Review Game');
}

Future<void> _leaveCreator(WidgetTester tester) async {
  for (var step = 0; step < 3; step++) {
    await tester.pageBack();
    await _pumpFrames(tester);
  }
}

class _DelayedGameSave extends GamePreviewDrafts {
  final pending = Completer<void>();
  int calls = 0;

  @override
  Future<GamePreviewDraft> save(
    GameDraftInput input, {
    GamePreviewDraft? current,
  }) async {
    calls++;
    await pending.future;
    return super.save(input, current: current);
  }
}

class _FailedGameSave extends GamePreviewDrafts {
  _FailedGameSave(this.kind);
  final ApiError kind;
  int calls = 0;

  @override
  Future<GamePreviewDraft> save(
    GameDraftInput input, {
    GamePreviewDraft? current,
  }) async {
    calls++;
    throw ApiException(kind);
  }
}

Future<void> _selectGameModule(WidgetTester tester) async {
  await _tapFinder(tester, find.byKey(const ValueKey('home-module-game')));
  expect(find.byType(GameZoneScreen), findsOneWidget);
}

NavigatorState _navigator(WidgetTester tester) =>
    tester.state<NavigatorState>(find.byType(Navigator));

Future<void> _signOut(WidgetTester tester, _GamesTransport transport) async {
  final protectedNavigator = _navigator(tester);
  unawaited(protectedNavigator.pushNamed<void>(AppRoutes.profile));
  await _pumpFrames(tester);
  await _tap(tester, 'Sign out');
  expect(transport.logoutRequests, 1);
  expect(protectedNavigator.mounted, isFalse);
  expect(find.byType(SignInScreen), findsOneWidget);
  expect(_navigator(tester).canPop(), isFalse);
  await tester.binding.handlePopRoute();
  await _pumpFrames(tester);
  expect(find.byType(SignInScreen), findsOneWidget);
}

Future<void> _tap(WidgetTester tester, String label) =>
    _tapFinder(tester, find.text(label));

Future<void> _tapFinder(WidgetTester tester, Finder finder) async {
  final target = await _makeHitTestable(tester, finder);
  await tester.tap(target);
  await _pumpFrames(tester);
}

Future<void> _enter(WidgetTester tester, String label, String value) async {
  final field = find.widgetWithText(TextFormField, label);
  final target = await _makeHitTestable(tester, field);
  await tester.enterText(target, value);
  await _pumpFrames(tester);
}

Future<Finder> _makeHitTestable(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  final target = finder.hitTestable().first;
  for (var frame = 0; frame < 30; frame++) {
    if (target.evaluate().isNotEmpty) return target;
    await tester.pump(const Duration(milliseconds: 16));
  }
  expect(
    target,
    findsOneWidget,
    reason: 'The target should be visible and hit-testable before interaction.',
  );
  return target;
}

Future<void> _pumpFrames(WidgetTester tester) async {
  for (var frame = 0; frame < 30; frame++) {
    await tester.pump(const Duration(milliseconds: 16));
    if (tester.binding.transientCallbackCount == 0) return;
  }
}

const _gameId = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee';
const _otherGameId = 'bbbbbbbb-bbbb-cccc-dddd-eeeeeeeeeeee';
const _attemptId = '11111111-2222-3333-4444-555555555555';
const _attemptsPath = '/api/mobile/games/me/attempts';
const _timestamp = '2026-11-23T08:00:00Z';
const _attempt = {
  'attemptId': _attemptId,
  'gameId': _gameId,
  'startedAtUtc': _timestamp,
  'deadlineUtc': null,
  'status': 2,
  'currentStepNumber': 1,
  'totalSteps': 3,
};

Map<String, Object?> _publishedGame({
  String id = _gameId,
  String title = 'Published trail',
  Duration expiryOffset = const Duration(days: 1),
}) {
  final expiry = DateTime.now().toUtc().add(expiryOffset);
  return {
    'gameId': id,
    'title': title,
    'description': 'Public description.',
    'durationMinutes': 30,
    'publishedAtUtc': expiry
        .subtract(const Duration(days: 30))
        .toIso8601String(),
    'expiresAtUtc': expiry.toIso8601String(),
  };
}

Map<String, Object?> _activeAttempt({bool expired = false}) {
  final now = DateTime.now().toUtc();
  return {
    ..._attempt,
    'startedAtUtc': now.subtract(const Duration(minutes: 10)).toIso8601String(),
    'deadlineUtc': now
        .add(Duration(minutes: expired ? -1 : 10))
        .toIso8601String(),
    'status': 1,
    'currentStepNumber': 2,
  };
}

Future<void> _openAttemptPreview(WidgetTester tester) async {
  unawaited(
    _navigator(tester).pushNamed<void>(
      gameAttemptPreviewRoute,
      arguments: const GameAttemptPreviewArgs(_gameId),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
}

Future<SessionController> _openAuthenticatedGameZone(
  WidgetTester tester,
  _GamesTransport transport,
) async {
  final session = SessionController(_TestStore());
  addTearDown(session.dispose);
  await tester.pumpWidget(
    FoundationServices(
      session: session,
      api: ApiClient(
        baseUrl: Uri.parse('https://wayhunter.test'),
        tokens: session,
        transport: transport,
      ),
      child: const WayhunterApp.authenticated(apiConfigured: true),
    ),
  );
  await _pumpFrames(tester);
  expect(session.state.user?.id, 'first');
  expect(transport.gameRequests, isEmpty);
  await _selectGameModule(tester);
  return session;
}

TransportResponse _response(Object? data, [int status = 200]) =>
    TransportResponse(status, utf8.encode(jsonEncode(data)));

class _GamesTransport implements HttpTransport {
  final gameRequests = <TransportRequest>[];
  int logoutRequests = 0;
  late Future<TransportResponse> Function(TransportRequest) respond;

  @override
  Future<TransportResponse> send(TransportRequest request) async {
    final bearer = request.headers['Authorization'];
    switch ((request.method, request.uri.path)) {
      case (ApiMethod.get, '/api/mobile/identity/me'):
        expect(bearer, anyOf('Bearer first', 'Bearer second'));
        return _response({
          'userId': bearer == 'Bearer first' ? 'first' : 'second',
          'displayName': 'Synthetic visitor',
          'email': 'visitor@example.invalid',
        });
      case (ApiMethod.get, '/api/mobile/advertisements/active'):
        return _response([]);
      case (ApiMethod.post, '/api/mobile/auth/logout'):
        expect(bearer, 'Bearer first');
        logoutRequests++;
        return const TransportResponse(204, []);
      case (ApiMethod.post, '/api/mobile/identity/login'):
        expect(jsonDecode(request.body!)['email'], 'second@example.invalid');
        return _response({
          'userId': 'second',
          'accessToken': 'second',
          'expiresAtUtc': '2099-01-01T00:00:00Z',
        });
      case (ApiMethod.get, final path)
          when path == '/api/mobile/games' ||
              path.startsWith('/api/mobile/games/'):
        expect(bearer, anyOf('Bearer first', 'Bearer second'));
        gameRequests.add(request);
        return respond(request);
      default:
        fail('Unexpected request: ${request.method} ${request.uri.path}');
    }
  }
}

class _TestStore implements CredentialStore {
  SessionCredential? _value = const SessionCredential(
    user: UserRef('first'),
    accessToken: 'first',
  );

  @override
  Future<void> clear() async => _value = null;

  @override
  Future<SessionCredential?> read() async => _value;

  @override
  Future<void> write(SessionCredential credential) async => _value = credential;
}
