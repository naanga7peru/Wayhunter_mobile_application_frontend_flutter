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
  testWidgets('Game draft validates, reorders hints and returns for edits', (
    tester,
  ) async {
    await _openGameZone(tester);
    await _tap(tester, 'Create Game');
    await _tap(tester, 'Stages and Hints');
    expect(find.text('Enter a game title.'), findsOneWidget);
    expect(find.text('District'), findsNothing);
    expect(find.text('Latitude'), findsNothing);
    expect(
      find.text('Enter a positive whole number of minutes.'),
      findsOneWidget,
    );

    await _enter(tester, 'Game title', 'x' * 151);
    await _enter(tester, 'Description', 'x' * 2001);
    await _enter(tester, 'Play duration (minutes)', '2147483648');
    await _tap(tester, 'Stages and Hints');
    expect(find.text('Use at most 150 characters.'), findsOneWidget);
    expect(find.text('Use at most 2000 characters.'), findsOneWidget);
    expect(find.text('Use at most 2147483647 minutes.'), findsOneWidget);
    await _enter(tester, 'Game title', '  Coastal trail  ');
    await _enter(tester, 'Description', '');
    await _enter(tester, 'Play duration (minutes)', '30');
    await _tap(tester, 'Stages and Hints');
    await _tap(tester, 'Review Game');
    expect(find.text('Enter a hint for this stage.'), findsOneWidget);

    await _enter(tester, 'Stage 1 hint', '  Look by the pier.  ');
    await _tap(tester, 'Add stage');
    await _enter(tester, 'Stage 2 hint', 'Find the lighthouse.');
    await _tap(tester, 'Add stage');
    await _tapFinder(tester, find.byTooltip('Remove stage 3'));
    expect(find.text('Stage 3 hint'), findsNothing);
    await _tapFinder(tester, find.byTooltip('Move stage 2 up'));
    await _tap(tester, 'Review Game');

    expect(find.text('Coastal trail'), findsOneWidget);
    expect(find.text('Play duration 30 minutes'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Find the lighthouse.')).dy,
      lessThan(tester.getTopLeft(find.text('Look by the pier.')).dy),
    );
    expect(
      tester
          .widget<WayhunterButton>(
            find.widgetWithText(WayhunterButton, 'Submit for Admin review'),
          )
          .onPressed,
      isNull,
    );
    expect(find.text('Pending'), findsNothing);

    await _tap(tester, 'Edit stages and hints');
    expect(find.text('Find the lighthouse.'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('  Coastal trail  '), findsOneWidget);
    await _enter(tester, 'Description', 'Follow the shoreline.');
    await _tap(tester, 'Stages and Hints');
    expect(find.text('Find the lighthouse.'), findsOneWidget);
    await _tap(tester, 'Review Game');
    expect(find.text('Follow the shoreline.'), findsOneWidget);
  });

  testWidgets(
    'Demo creator saves, reopens, edits and discards without Games writes',
    (tester) async {
      final transport = _GamesTransport()..respond = (_) async => _response([]);
      await _openAuthenticatedGameZone(tester, transport);
      await _tap(tester, 'Create Game');
      await _fillDemoGame(tester);
      await _tap(tester, 'Save demo draft');
      expect(
        find.text('Demo game draft saved for this session'),
        findsOneWidget,
      );
      expect(find.text('Approved'), findsNothing);
      expect(find.text('Pending'), findsNothing);
      expect(transport.gameRequests, isEmpty);
      await _leaveCreator(tester);
      await _tap(tester, 'Play Game');
      expect(find.text('No available games'), findsOneWidget);
      expect(find.text('Local trail'), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await _tap(tester, 'My Games');
      expect(find.text('No games yet'), findsOneWidget);
      expect(find.text('Demo drafts'), findsOneWidget);
      await _tap(tester, 'Local trail');
      expect(find.text('Edit demo game draft'), findsOneWidget);
      expect(find.text('30'), findsOneWidget);
      await _enter(tester, 'Game title', 'Updated local trail');
      await _tap(tester, 'Stages and Hints');
      expect(find.text('Start near the bench.'), findsOneWidget);
      await _enter(tester, 'Stage 1 hint', 'Look beside the stone bench.');
      await _tap(tester, 'Review Game');
      expect(find.text('Look beside the stone bench.'), findsOneWidget);
      await _tap(tester, 'Save demo draft');
      await _leaveCreator(tester);
      expect(find.text('Local trail'), findsNothing);
      await _tap(tester, 'Updated local trail');
      await _tap(tester, 'Stages and Hints');
      await _tap(tester, 'Review Game');
      final discard = find.text('Discard demo draft');
      await tester.ensureVisible(discard);
      await tester.pumpAndSettle();
      await tester.tap(discard);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Discard demo draft?'), findsOneWidget);
      await tester.tap(find.text('Discard draft'));
      await tester.pumpAndSettle();
      expect(find.text('No demo game drafts yet.'), findsOneWidget);
      expect(transport.gameRequests.map((r) => (r.method, r.uri.path)), [
        (ApiMethod.get, '/api/mobile/games'),
        (ApiMethod.get, '/api/mobile/games/me'),
      ]);
    },
  );

  testWidgets('Account switching clears the previous Creator workspace', (
    tester,
  ) async {
    final transport = _GamesTransport()..respond = (_) async => _response([]);
    await _openAuthenticatedGameZone(tester, transport);
    await _tap(tester, 'Create Game');
    await _fillDemoGame(tester);
    await _tap(tester, 'Save demo draft');
    await _leaveCreator(tester);
    await _tap(tester, 'My Games');
    await _tap(tester, 'Local trail');
    await _signOut(tester, transport);
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.first, 'second@example.invalid');
    await tester.enterText(fields.last, 'SyntheticPassword42');
    await _tapFinder(tester, find.widgetWithText(FilledButton, 'Sign In'));
    await _selectGameModule(tester);
    await _tap(tester, 'My Games');
    expect(find.text('No demo game drafts yet.'), findsOneWidget);
    expect(find.text('Local trail'), findsNothing);
  });

  testWidgets('A pending demo save ignores duplicate actions', (tester) async {
    final workspace = _DelayedGameSave();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CreateGameScreen(workspace: workspace, isCurrent: () => true),
        ),
      ),
    );
    await _fillDemoGame(tester);
    final button = find.widgetWithText(WayhunterButton, 'Save demo draft');
    final save = tester.widget<WayhunterButton>(button).onPressed!;
    save();
    save();
    await tester.pump();
    expect(find.bySemanticsLabel('Updating demo game draft'), findsOneWidget);
    expect(tester.widget<WayhunterButton>(button).onPressed, isNull);
    expect(workspace.calls, 1);
    workspace.pending.complete();
    await tester.pumpAndSettle();
    save();
    expect(workspace.calls, 1);
    expect(find.text('Demo game draft saved for this session'), findsOneWidget);
  });

  for (final (kind, message) in [
    (
      ApiError.conflict,
      'This draft changed. Open Demo drafts again before editing.',
    ),
    (
      ApiError.network,
      'The change could not be confirmed. Check Demo drafts before trying again.',
    ),
  ]) {
    testWidgets('Creator surfaces ${kind.name} and avoids an uncertain retry', (
      tester,
    ) async {
      final workspace = _FailedGameSave(kind);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CreateGameScreen(workspace: workspace, isCurrent: () => true),
          ),
        ),
      );
      await _fillDemoGame(tester);
      final button = find.widgetWithText(WayhunterButton, 'Save demo draft');
      final save = tester.widget<WayhunterButton>(button).onPressed!;
      await _tap(tester, 'Save demo draft');
      expect(find.text(message), findsOneWidget);
      expect(tester.widget<WayhunterButton>(button).onPressed, isNull);
      save();
      expect(workspace.calls, 1);
      expect(find.text('Local trail'), findsOneWidget);
    });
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
      expect(find.text('No demo game drafts yet.'), findsOneWidget);
    });
  }

  testWidgets('Play Game and My Games open separately from Game Zone', (
    tester,
  ) async {
    await _openGameZone(tester);
    await _tap(tester, 'Play Game');
    expect(find.text('Live discovery unavailable'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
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
    await tester.pumpAndSettle();
    expect(find.text('Game Zone'), findsOneWidget);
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
    await tester.pumpAndSettle();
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
    expect(find.text('Demo drafts'), findsOneWidget);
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
      await tester.pumpAndSettle();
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
      await tester.pumpAndSettle();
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
    'Published details open a read-only preview with no existing attempt',
    (tester) async {
      final pending = Completer<TransportResponse>();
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
          _attemptsPath => pending.future,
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
      final accept = find.widgetWithText(WayhunterButton, 'Accept Game');
      expect(tester.widget<WayhunterButton>(accept).onPressed, isNull);
      final preview = find.text('Open read-only play preview');
      await tester.ensureVisible(preview);
      await tester.pumpAndSettle();
      await tester.tap(preview);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.bySemanticsLabel('Loading attempt status'), findsOneWidget);
      pending.complete(_response([]));
      await tester.pumpAndSettle();
      expect(find.text('No existing attempt'), findsOneWidget);
      expect(
        find.textContaining(
          'Live resume, stage clues, and proof submission are unavailable',
        ),
        findsOneWidget,
      );
      expect(find.text('Start attempt'), findsNothing);
      expect(find.textContaining('SECRET fixture'), findsNothing);
      expect(find.textContaining('Coins'), findsNothing);
      expect(transport.gameRequests.map((r) => r.uri.path), [
        '/api/mobile/games',
        '/api/mobile/games/$_gameId',
        _attemptsPath,
      ]);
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
      await tester.pumpAndSettle();
      expect(find.text(label), findsOneWidget);
      expect(find.text('Open read-only play preview'), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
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
    await tester.pumpAndSettle();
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
      await tester.pumpAndSettle();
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
    await tester.pumpAndSettle();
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
      await tester.pumpAndSettle();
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
    await tester.pumpAndSettle();
    await _openAttemptPreview(tester);
    await tester.pumpAndSettle();
    pending.complete(_response([_activeAttempt()]));
    await tester.pumpAndSettle();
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
      expect(find.text('Choose a module'), findsOneWidget);
      expect(find.text('Player history'), findsNothing);
      expect(_navigator(tester).canPop(), isFalse);
      await _selectGameModule(tester);
      await _tap(tester, 'My Game Attempts');
      await tester.pumpAndSettle();
      expect(find.text('Player history'), findsOneWidget);
      expect(find.text('Waiting for verification'), findsOneWidget);
      expect(find.text('Attempt ID: $_attemptId'), findsOneWidget);
      expect(find.text('Resume'), findsNothing);
      previousAccount.complete(
        _response([
          {..._attempt, 'status': 4},
        ]),
      );
      await tester.pumpAndSettle();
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
      await tester.pumpAndSettle();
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
      await tester.pumpAndSettle();
      expect(find.text('This destination is unavailable.'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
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
    await tester.pumpAndSettle();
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
  await _tapFinder(tester, find.text('Game').first);
  expect(find.text('Game Zone'), findsOneWidget);
}

NavigatorState _navigator(WidgetTester tester) =>
    tester.state<NavigatorState>(find.byType(Navigator));

Future<void> _signOut(WidgetTester tester, _GamesTransport transport) async {
  final protectedNavigator = _navigator(tester);
  unawaited(protectedNavigator.pushNamed<void>(AppRoutes.profile));
  await tester.pumpAndSettle();
  await _tap(tester, 'Sign out');
  expect(transport.logoutRequests, 1);
  expect(protectedNavigator.mounted, isFalse);
  expect(find.byType(SignInScreen), findsOneWidget);
  expect(_navigator(tester).canPop(), isFalse);
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
  expect(find.byType(SignInScreen), findsOneWidget);
}

Future<void> _tap(WidgetTester tester, String label) =>
    _tapFinder(tester, find.text(label));

Future<void> _tapFinder(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _enter(WidgetTester tester, String label, String value) async {
  final field = find.widgetWithText(TextFormField, label);
  await tester.ensureVisible(field);
  await tester.enterText(field, value);
  await tester.pumpAndSettle();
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
  await tester.pumpAndSettle();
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
