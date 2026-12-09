import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:wayhunter_mobile/core/auth/session_controller.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/network/session_api.dart';
import 'package:wayhunter_mobile/core/storage/credential_store.dart';
import 'package:wayhunter_mobile/features/games/data/api_games_reader.dart';
import 'package:wayhunter_mobile/features/games/data/game_attempt_adapter.dart';
import 'package:wayhunter_mobile/features/games/domain/game_attempt_recovery.dart';
import 'package:wayhunter_mobile/features/games/domain/games_reader.dart';
import 'package:wayhunter_mobile/shared/domain/models/navigation_refs.dart';

import '../../foundation/api_client_test.dart' show FakeTransport;
import '../../foundation/session_and_device_test.dart'
    show MemoryCredentialStore;

const _game = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee';
const _attempt = '11111111-2222-3333-4444-555555555555';
const _unmatched = '22222222-2222-3333-4444-555555555555';
const _path = '/api/mobile/games/me/attempts';
const _startPath = '/api/mobile/games/$_game/attempts';
const _reference = GameAttemptPreviewArgs(_game);
const _dto = {
  'attemptId': _attempt,
  'gameId': _game,
  'startedAtUtc': '2026-11-28T08:00:00Z',
  'deadlineUtc': '2026-11-28T08:30:00Z',
  'status': 1,
  'currentStepNumber': 2,
  'totalSteps': 4,
};

DateTime _now() => DateTime.utc(2026, 11, 28, 8, 15);

TransportResponse _response(Object data, {int status = 200}) =>
    TransportResponse(status, utf8.encode(jsonEncode(data)));

Map<String, Object?> _receipt(bool resumed) => {
  'attemptId': _attempt,
  'gameId': _game,
  'startedAtUtc': _dto['startedAtUtc'],
  'deadlineUtc': _dto['deadlineUtc'],
  'currentStepNumber': resumed ? 2 : 1,
  'resumedExistingAttempt': resumed,
};

Matcher _error(ApiError kind) =>
    isA<ApiException>().having((value) => value.kind, 'kind', kind);

void main() {
  late SessionController session;
  setUp(() async {
    session = SessionController(MemoryCredentialStore());
    addTearDown(session.dispose);
    await session.authenticate(
      const SessionCredential(
        user: UserRef('owner'),
        accessToken: 'game-history-token',
      ),
    );
  });

  GameAttemptAdapter adapter(FakeTransport transport, {bool enabled = false}) =>
      GameAttemptAdapter(
        ApiGamesReader(
          SessionApi(
            ApiClient(
              baseUrl: Uri.https('example.invalid'),
              transport: transport,
              tokens: session,
            ),
            session,
          ),
        ),
        liveWritesRequested: enabled,
      );

  ApiGameAttemptStarter starter(
    FakeTransport transport, {
    bool enabled = true,
    Duration timeout = const Duration(seconds: 15),
  }) => ApiGameAttemptStarter(
    SessionApi(
      ApiClient(
        baseUrl: Uri.https('example.invalid'),
        transport: transport,
        tokens: session,
        timeout: timeout,
      ),
      session,
    ),
    enabled: enabled,
  );

  for (final (wireStatus, expectedStatus) in [
    (1, 'InProgress'),
    ('InProgress', 'InProgress'),
  ]) {
    test('reads current stage with $wireStatus progress status', () async {
      final deadline = DateTime.now().toUtc().add(
        const Duration(minutes: 20),
      );
      final transport = FakeTransport(
        (_) async => _response({
          'attemptId': _attempt,
          'gameId': _game,
          'currentStepNumber': 1,
          'totalSteps': 1,
          'progressStatus': wireStatus,
          'deadlineUtc': deadline.toIso8601String(),
          'textHints': ['Find the hidden marker'],
          'hasPhotoHint': false,
        }),
      );

      final stage = await starter(
        transport,
      ).readCurrentStage(GameAttemptPreviewArgs(_game, attemptId: _attempt));

      expect(stage.progressStatus, expectedStatus);
      expect(stage.textHints, ['Find the hidden marker']);
      expect(transport.requests.single.uri.path,
          '/api/mobile/games/$_game/attempts/$_attempt/current-stage');
    });
  }

  for (final (status, resumed) in [(201, false), (200, true)]) {
    test(
      'start/resume accepts HTTP $status and reads authoritative status',
      () async {
        final transport = FakeTransport((request) async {
          expect(request.headers['Authorization'], 'Bearer game-history-token');
          expect(request.body, isNull);
          return request.method == ApiMethod.post
              ? _response(_receipt(resumed), status: status)
              : _response([
                  {..._dto, 'status': 2},
                ]);
        });
        final api = starter(transport);
        final receipt = await api.startOrResume(
          GameAttemptPreviewArgs(_game, attemptId: resumed ? _attempt : null),
        );
        expect(receipt.attemptId, _attempt);
        expect(receipt.gameId, _game);
        expect(receipt.resumed, resumed);
        expect(receipt.currentStepNumber, resumed ? 2 : 1);
        expect(receipt.deadline, DateTime.utc(2026, 11, 28, 8, 30));
        final progress = await api.readProgress(
          GameAttemptPreviewArgs(receipt.gameId, attemptId: receipt.attemptId),
          now: _now,
        );
        expect(
          progress.attempt?.status,
          GameAttemptStatus.waitingForVerification,
        );
        expect(transport.requests.map((r) => (r.method, r.uri.path)), [
          (ApiMethod.post, _startPath),
          (ApiMethod.get, _path),
        ]);
      },
    );
  }

  test('disabled, invalid and expired attempts send no writes', () async {
    final transport = FakeTransport((_) async => fail('Unexpected request'));
    await expectLater(
      starter(transport, enabled: false).startOrResume(_reference),
      throwsA(_error(ApiError.unavailable)),
    );
    final api = starter(transport);
    await expectLater(
      api.startOrResume(const GameAttemptPreviewArgs('invalid')),
      throwsA(_error(ApiError.notFound)),
    );
    await expectLater(
      api.startOrResume(
        GameAttemptPreviewArgs(_game, gameExpiresAt: _now()),
        now: _now,
      ),
      throwsA(_error(ApiError.conflict)),
    );
    expect(transport.requests, isEmpty);
  });

  test(
    'duplicate Start and uncertain outcomes block POST until confirmed by history',
    () async {
      final pending = Completer<TransportResponse>();
      var confirmed = false;
      final transport = FakeTransport((request) async {
        if (request.method == ApiMethod.post) return pending.future;
        return _response(confirmed ? [_dto] : []);
      });
      final api = starter(transport, timeout: const Duration(milliseconds: 10));
      final timedOut = expectLater(
        api.startOrResume(_reference),
        throwsA(_error(ApiError.timeout)),
      );
      await expectLater(
        api.startOrResume(_reference),
        throwsA(_error(ApiError.conflict)),
      );
      await timedOut;
      expect(
        (await api.readProgress(_reference, now: _now)).state,
        GameRecoveryState.noAttempt,
      );
      await expectLater(
        api.startOrResume(_reference),
        throwsA(_error(ApiError.conflict)),
      );
      confirmed = true;
      final recovered = await api.readProgress(_reference, now: _now);
      expect(recovered.attempt?.id, _attempt);
      expect(transport.requests.map((r) => (r.method, r.uri.path)), [
        (ApiMethod.post, _startPath),
        (ApiMethod.get, _path),
        (ApiMethod.get, _path),
      ]);
      pending.complete(_response(_receipt(true)));
      expect((await api.startOrResume(_reference)).attemptId, _attempt);
      expect(transport.requests.last.uri.path, _startPath);
    },
  );

  test(
    'a fresh adapter can recover after restart with owner history GET only',
    () async {
      final transport = FakeTransport((request) async {
        expect(request.method, ApiMethod.get);
        expect(request.uri.path, _path);
        return _response([_dto]);
      });
      final result = await starter(
        transport,
      ).readProgress(_reference, now: _now);
      expect(result.state, GameRecoveryState.progressAvailable);
      expect(result.attempt?.id, _attempt);
      expect(transport.requests, hasLength(1));
    },
  );

  for (final (status, error) in [
    (401, ApiError.unauthorized),
    (403, ApiError.forbidden),
    (404, ApiError.notFound),
    (409, ApiError.conflict),
    (503, ApiError.server),
  ]) {
    test('start/resume surfaces HTTP $status without retrying', () async {
      final transport = FakeTransport(
        (_) async => TransportResponse(status, const []),
      );
      await expectLater(
        starter(transport).startOrResume(_reference),
        throwsA(_error(error)),
      );
      expect(transport.requests, hasLength(1));
    });
  }

  test(
    'malformed receipts and contradictory status codes are uncertain',
    () async {
      for (final response in [
        _response(_receipt(false)),
        _response(_receipt(true), status: 201),
        _response(_receipt(false), status: 202),
        const TransportResponse(201, [123]),
        _response({..._receipt(true), 'gameId': _unmatched}),
        _response({..._receipt(true), 'attemptId': 'invalid'}),
        _response({..._receipt(true), 'currentStepNumber': 0}),
        _response({..._receipt(true), 'deadlineUtc': _dto['startedAtUtc']}),
      ]) {
        final transport = FakeTransport((_) async => response);
        final api = starter(transport);
        await expectLater(
          api.startOrResume(_reference),
          throwsA(_error(ApiError.invalidResponse)),
        );
        await expectLater(
          api.startOrResume(_reference),
          throwsA(_error(ApiError.conflict)),
        );
        expect(transport.requests, hasLength(1));
      }
    },
  );

  for (final replace in [false, true]) {
    test(
      'pending write receipt is discarded after ${replace ? 'account switch' : 'logout'}',
      () async {
        final pending = Completer<TransportResponse>();
        final transport = FakeTransport((_) => pending.future);
        final api = starter(transport);
        final rejected = expectLater(
          api.startOrResume(_reference),
          throwsA(_error(ApiError.unauthorized)),
        );
        expect(transport.requests, hasLength(1));
        if (replace) {
          await session.authenticate(
            const SessionCredential(
              user: UserRef('other-owner'),
              accessToken: 'new-token',
            ),
          );
        } else {
          await session.clear();
        }
        pending.complete(_response(_receipt(false), status: 201));
        await rejected;
        await expectLater(
          api.startOrResume(_reference),
          throwsA(_error(ApiError.unauthorized)),
        );
        expect(transport.requests, hasLength(1));
      },
    );
  }

  test(
    'Both flag settings only dispatch the authenticated owner history GET',
    () async {
      expect(enableLiveGameAttemptWrites, isFalse);
      for (final enabled in [false, true]) {
        final api = adapter(
          FakeTransport((request) async {
            expect(request.method, ApiMethod.get);
            expect(request.uri.path, _path);
            expect(request.uri.hasQuery, isFalse);
            expect(
              request.headers['Authorization'],
              'Bearer game-history-token',
            );
            expect(request.body, isNull);
            return _response([
              {
                ..._dto,
                'proofUrl': 'unauthorized-proof-data',
                'answer': 'hidden answer',
              },
            ]);
          }),
          enabled: enabled,
        );
        expect(
          api.availability,
          enabled
              ? GameAttemptAvailability.liveUnavailable
              : GameAttemptAvailability.liveDisabled,
        );
        final result = await api.readProgress(_reference, now: _now);
        expect(result.state, GameRecoveryState.progressAvailable);
        expect(result.attempt?.id, _attempt);
        expect(result.attempt?.status, GameAttemptStatus.inProgress);
        expect(result.attempt?.currentStepNumber, 2);
      }
    },
  );

  test(
    'Missing, expired, terminal and ambiguous records stay distinct',
    () async {
      Future<GameAttemptRecovery> read(
        Object dto, [
        GameAttemptPreviewArgs reference = _reference,
      ]) => adapter(
        FakeTransport((_) async => _response(dto)),
      ).readProgress(reference, now: _now);

      expect((await read([])).state, GameRecoveryState.noAttempt);
      final missing = await read([
        _dto,
      ], const GameAttemptPreviewArgs(_game, attemptId: _unmatched));
      expect(missing.state, GameRecoveryState.uncertain);
      expect(missing.attempt, isNull);
      expect((await read([_dto, _dto])).state, GameRecoveryState.uncertain);
      expect(
        (await read([
          {..._dto, 'currentStepNumber': 5},
        ])).state,
        GameRecoveryState.uncertain,
      );
      final legacyDeadline = await read([
        {..._dto, 'deadlineUtc': '2026-11-28T08:15:00Z'},
      ]);
      expect(legacyDeadline.state, GameRecoveryState.progressAvailable);
      expect(legacyDeadline.attempt?.status, GameAttemptStatus.inProgress);
      expect(
        (await read([
          _dto,
        ], GameAttemptPreviewArgs(_game, gameExpiresAt: _now()))).state,
        GameRecoveryState.expired,
      );
      final closed = await read([
        {..._dto, 'status': 3, 'deadlineUtc': '2026-11-28T08:10:00Z'},
      ]);
      expect(closed.state, GameRecoveryState.recoveryUnavailable);
      expect(closed.attempt?.status, GameAttemptStatus.completed);
      expect(
        (await read([
          {..._dto, 'deadlineUtc': null},
        ])).state,
        GameRecoveryState.recoveryUnavailable,
      );
    },
  );

  test('Account replacement invalidates a pending recovery response', () async {
    final pending = Completer<TransportResponse>();
    final api = adapter(FakeTransport((_) => pending.future));
    final check = expectLater(
      api.readProgress(_reference, now: _now),
      throwsA(
        isA<ApiException>().having(
          (e) => e.kind,
          'kind',
          ApiError.unauthorized,
        ),
      ),
    );
    await session.authenticate(
      const SessionCredential(
        user: UserRef('different-owner'),
        accessToken: 'new-token',
      ),
    );
    pending.complete(_response([_dto]));
    await check;
  });
}
