import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:wayhunter_mobile/core/auth/session_controller.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/network/session_api.dart';
import 'package:wayhunter_mobile/core/storage/credential_store.dart';
import 'package:wayhunter_mobile/features/games/data/api_game_drafts.dart';
import 'package:wayhunter_mobile/features/games/domain/game_draft.dart';
import 'package:wayhunter_mobile/shared/domain/models/navigation_refs.dart';

import '../../foundation/api_client_test.dart' show FakeTransport;
import '../../foundation/session_and_device_test.dart'
    show MemoryCredentialStore;

const _base = '/api/mobile/games/drafts';
const _id = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee';
const _owner = '11111111-2222-3333-4444-555555555555';
const _revision = 'AAAAAAAAAAE=';
const _nextRevision = 'AAAAAAAAAAI=';
const _key = 'synthetic-game-create';
const _stamp = '2026-11-26T08:00:00Z';
final _draft = GameDraftInput(
  title: '  Sample trail ',
  district: 'Jaffna',
  durationMinutes: 30,
  stages: const [
    GameDraftStage(1, photoMediaId: 'synthetic-media-reference'),
    GameDraftStage(3, textHint: ' Clue two '),
  ],
);

const _server = {
  'gameId': _id,
  'title': 'Sample trail',
  'description': null,
  'durationMinutes': 30,
  'status': 'Draft',
  'revision': _revision,
  'stages': [
    {
      'stepNumber': 1,
      'textHint': null,
      'photoMediaId': 'synthetic-media-reference',
    },
    {'stepNumber': 3, 'textHint': 'Clue two', 'photoMediaId': null},
  ],
};

TransportResponse _response(int status, Object data) =>
    TransportResponse(status, utf8.encode(jsonEncode(data)));

Matcher _error(ApiError kind) =>
    isA<ApiException>().having((error) => error.kind, 'kind', kind);

void main() {
  test('Location serializes valid pairs and rejects invalid pairs', () {
    GameDraftInput input(double? lat, double? lon) => GameDraftInput(
      title: 'Test',
      district: 'Jaffna',
      durationMinutes: 30,
      stages: const [GameDraftStage(1, textHint: 'hint')],
      latitude: lat,
      longitude: lon,
    );
    expect(input(9.5, 80.1).toJson()['latitude'], 9.5);
    expect(input(9.5, 80.1).toJson()['longitude'], 80.1);
    expect(input(9, null).isValid, isFalse);
    expect(input(double.nan, 80).isValid, isFalse);
    expect(input(91, 80).isValid, isFalse);
  });
  late SessionController session;

  setUp(() async {
    session = SessionController(MemoryCredentialStore());
    addTearDown(session.dispose);
    await session.authenticate(
      const SessionCredential(
        user: UserRef(_owner),
        accessToken: 'synthetic-game-session',
      ),
    );
  });

  SessionApi api(FakeTransport transport) => SessionApi(
    ApiClient(
      baseUrl: Uri.https('example.invalid'),
      tokens: session,
      transport: transport,
    ),
    session,
  );

  test('Read restores server coordinates and district', () async {
    final adapter = ApiGameDrafts(
      api(
        FakeTransport(
          (_) async => _response(200, {
            ..._server,
            'district': 'Jaffna',
            'latitude': 9.5,
            'longitude': 80.1,
          }),
        ),
      ),
    );
    final result = await adapter.read(_id);
    expect(result.latitude, 9.5);
    expect(result.longitude, 80.1);
    expect(result.district, 'Jaffna');
  });

  test(
    'Default-off mutations block every write while the draft GET stays available',
    () async {
      expect(enableLiveGameDraftMutations, isFalse);
      var requests = 0;
      final adapter = ApiGameDrafts(
        api(
          FakeTransport((request) async {
            requests++;
            expect(request.method, ApiMethod.get);
            expect(request.uri.path, '$_base/$_id');
            return _response(200, _server);
          }),
        ),
      );
      await expectLater(
        adapter.create(_draft, idempotencyKey: _key),
        throwsA(_error(ApiError.unavailable)),
      );
      await expectLater(
        adapter.update(_id, _draft, revision: _revision),
        throwsA(_error(ApiError.unavailable)),
      );
      await expectLater(
        adapter.delete(_id),
        throwsA(_error(ApiError.unavailable)),
      );
      await expectLater(
        adapter.submitForReview(_id),
        throwsA(_error(ApiError.unavailable)),
      );
      expect(requests, 0);
      expect((await adapter.read(_id)).revision, _revision);
      expect(requests, 1);
    },
  );

  test(
    'Draft adapter matches M5 paths, DTOs, idempotency and revision',
    () async {
      final requests = <TransportRequest>[];
      final adapter = ApiGameDrafts(
        api(
          FakeTransport((request) async {
            requests.add(request);
            expect(
              request.headers['Authorization'],
              'Bearer synthetic-game-session',
            );
            expect(request.uri.hasQuery, isFalse);
            return switch (request.method) {
              ApiMethod.post when request.uri.path == _base => _response(
                201,
                _server,
              ),
              ApiMethod.post => _response(200, {
                'gameId': _id,
                'creatorUserId': _owner,
                'creatorNameSnapshot': 'Synthetic creator',
                'gameTitle': 'Sample trail',
                'submittedAtUtc': _stamp,
              }),
              ApiMethod.put => _response(200, {
                ..._server,
                'revision': _nextRevision,
              }),
              ApiMethod.get => _response(200, _server),
              ApiMethod.delete => const TransportResponse(204, []),
            };
          }),
        ),
        mutationsEnabled: true,
      );
      final created = await adapter.create(_draft, idempotencyKey: _key);
      expect(created.id, _id);
      expect(created.stages.first.photoMediaId, 'synthetic-media-reference');
      expect(created.stages.last.stepNumber, 3);
      expect((await adapter.read(_id)).revision, _revision);
      expect(
        (await adapter.update(
          _id,
          _draft,
          revision: created.revision,
        )).revision,
        _nextRevision,
      );
      expect(
        (await adapter.submitForReview(_id)).submittedAt,
        DateTime.parse(_stamp),
      );
      await adapter.delete(_id);
      expect(requests.map((r) => (r.method, r.uri.path)), [
        (ApiMethod.post, _base),
        (ApiMethod.get, '$_base/$_id'),
        (ApiMethod.put, '$_base/$_id'),
        (ApiMethod.post, '$_base/$_id/submit'),
        (ApiMethod.delete, '$_base/$_id'),
      ]);
      expect(requests.first.headers['Idempotency-Key'], _key);
      expect(requests[2].headers['If-Match'], '"$_revision"');
      final payload = {
        'title': 'Sample trail',
        'district': 'Jaffna',
        'durationMinutes': 30,
        'stages': [
          {'stepNumber': 1, 'photoMediaId': 'synthetic-media-reference'},
          {'stepNumber': 3, 'textHint': 'Clue two'},
        ],
      };
      expect(jsonDecode(requests[0].body!), payload);
      expect(jsonDecode(requests[2].body!), payload);
      for (final index in [1, 3, 4]) {
        expect(requests[index].body, isNull);
      }
    },
  );

  test(
    'Invalid stages, identifiers and revisions are rejected locally',
    () async {
      final adapter = ApiGameDrafts(
        api(
          FakeTransport(
            (_) async => fail('The transport should not be called.'),
          ),
        ),
        mutationsEnabled: true,
      );
      for (final stages in <List<GameDraftStage>>[
        [],
        [const GameDraftStage(0, textHint: 'Clue')],
        [
          const GameDraftStage(1, textHint: 'Clue'),
          const GameDraftStage(1, textHint: 'Duplicate'),
        ],
        [const GameDraftStage(1, textHint: ' ')],
        [GameDraftStage(1, textHint: 'x' * 2001)],
      ]) {
        final input = GameDraftInput(
          title: 'Draft',
          district: 'Jaffna',
          durationMinutes: 15,
          stages: stages,
        );
        await expectLater(
          adapter.create(input, idempotencyKey: _key),
          throwsA(_error(ApiError.rejected)),
        );
      }
      await expectLater(
        adapter.read('../invalid'),
        throwsA(_error(ApiError.notFound)),
      );
      await expectLater(
        adapter.update(_id, _draft, revision: 'W/"unsafe"'),
        throwsA(_error(ApiError.rejected)),
      );
    },
  );

  test(
    'M5 HTTP and transport failures are exposed without automatic mutation retries',
    () async {
      for (final (status, kind) in [
        (400, ApiError.rejected),
        (401, ApiError.unauthorized),
        (403, ApiError.forbidden),
        (404, ApiError.notFound),
        (409, ApiError.conflict),
        (503, ApiError.server),
      ]) {
        var requests = 0;
        final adapter = ApiGameDrafts(
          api(
            FakeTransport((_) async {
              requests++;
              return TransportResponse(status, []);
            }),
          ),
          mutationsEnabled: true,
        );
        await expectLater(
          adapter.update(_id, _draft, revision: _revision),
          throwsA(_error(kind)),
        );
        expect(requests, 1);
      }
      final adapter = ApiGameDrafts(
        api(FakeTransport((_) async => throw const TransportFailure())),
        mutationsEnabled: true,
      );
      await expectLater(adapter.delete(_id), throwsA(_error(ApiError.network)));
    },
  );

  test('Malformed or foreign draft responses fail closed', () async {
    for (final body in [
      {..._server, 'gameId': '22222222-2222-3333-4444-555555555555'},
      {..._server, 'status': 'Published'},
      {..._server, 'revision': 'not-base64'},
      {
        ..._server,
        'stages': [
          {'stepNumber': 2, 'textHint': 'First', 'photoMediaId': null},
          {'stepNumber': 1, 'textHint': 'Second', 'photoMediaId': null},
        ],
      },
    ]) {
      final adapter = ApiGameDrafts(
        api(FakeTransport((_) async => _response(200, body))),
      );
      await expectLater(
        adapter.read(_id),
        throwsA(_error(ApiError.invalidResponse)),
      );
    }
  });

  test('Pending draft data cannot be used after account replacement', () async {
    final pending = Completer<TransportResponse>();
    var requests = 0;
    final adapter = ApiGameDrafts(
      api(
        FakeTransport((_) {
          requests++;
          return pending.future;
        }),
      ),
      mutationsEnabled: true,
    );
    final read = expectLater(
      adapter.read(_id),
      throwsA(_error(ApiError.unauthorized)),
    );
    await session.authenticate(
      const SessionCredential(
        user: UserRef('replacement'),
        accessToken: 'synthetic-replacement',
      ),
    );
    pending.complete(_response(200, _server));
    await read;
    await expectLater(
      adapter.submitForReview(_id),
      throwsA(_error(ApiError.unauthorized)),
    );
    expect(requests, 1);
  });
}
