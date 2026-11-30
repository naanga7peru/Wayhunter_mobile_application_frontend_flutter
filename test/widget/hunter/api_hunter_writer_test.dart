import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:wayhunter_mobile/core/auth/session_controller.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/network/session_api.dart';
import 'package:wayhunter_mobile/core/storage/credential_store.dart';
import 'package:wayhunter_mobile/features/hunter/data/api_hunter_writer.dart';
import 'package:wayhunter_mobile/features/hunter/domain/hunter_draft.dart';
import 'package:wayhunter_mobile/features/hunter/domain/hunter_history.dart';
import 'package:wayhunter_mobile/shared/domain/models/navigation_refs.dart';

import '../../foundation/api_client_test.dart' show FakeTransport;
import '../../foundation/session_and_device_test.dart'
    show MemoryCredentialStore;

const _base = '/api/mobile/hunter/submissions';
const _id = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee';
const _key = 'synthetic-draft-creation';
const _createdAt = '2026-11-26T08:00:00Z';
const _draft = HunterDraftInput(
  placeName: '  Test lookout ',
  claimedDistrict: ' Kandy ',
  latitude: 7.1,
  longitude: 80.2,
  description: ' Synthetic details ',
  gpsAccuracyMeters: 8,
);

TransportResponse _response(
  int status, {
  String id = _id,
  bool pending = false,
}) => TransportResponse(
  status,
  utf8.encode(
    jsonEncode({
      'submissionId': id,
      'placeName': 'Test lookout',
      'district': 'Kandy',
      'status': pending ? 1 : 0,
      'createdAtUtc': _createdAt,
      'submittedAtUtc': pending ? _createdAt : null,
    }),
  ),
);

Matcher _error(ApiError kind) =>
    isA<ApiException>().having((error) => error.kind, 'kind', kind);

void main() {
  late SessionController session;

  setUp(() async {
    session = SessionController(MemoryCredentialStore());
    addTearDown(session.dispose);
    await session.authenticate(
      const SessionCredential(
        user: UserRef('owner'),
        accessToken: 'synthetic-hunter-owner',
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

  test('The default-off write adapter sends zero transport requests', () async {
    expect(enableLiveHunterDraftMutations, isFalse);
    final transport = FakeTransport((_) async => fail('Unexpected write'));
    final writer = ApiHunterWriter(api(transport));
    await expectLater(
      writer.create(_draft, idempotencyKey: _key),
      throwsA(_error(ApiError.unavailable)),
    );
    await expectLater(
      writer.update(_id, _draft),
      throwsA(_error(ApiError.unavailable)),
    );
    await expectLater(
      writer.delete(_id),
      throwsA(_error(ApiError.unavailable)),
    );
    await expectLater(
      writer.submitForReview(_id),
      throwsA(_error(ApiError.unavailable)),
    );
  });

  test(
    'Opt-in adapter matches M4 verbs, paths, body, status and idempotency',
    () async {
      final requests = <TransportRequest>[];
      final transport = FakeTransport((request) async {
        requests.add(request);
        expect(
          request.headers['Authorization'],
          'Bearer synthetic-hunter-owner',
        );
        expect(request.uri.hasQuery, isFalse);
        return switch (request.method) {
          ApiMethod.post when request.uri.path == _base => _response(201),
          ApiMethod.post => _response(200, pending: true),
          ApiMethod.put || ApiMethod.delete => const TransportResponse(204, []),
          _ => fail('Unexpected verb'),
        };
      });
      final writer = ApiHunterWriter(api(transport), enabled: true);
      final captured = HunterDraftInput(
        placeName: _draft.placeName,
        claimedDistrict: _draft.claimedDistrict,
        description: _draft.description,
        latitude: _draft.latitude,
        longitude: _draft.longitude,
        gpsAccuracyMeters: _draft.gpsAccuracyMeters,
        locationCapturedAtUtc: DateTime.utc(2020),
      );
      expect(
        (await writer.create(captured, idempotencyKey: _key)).status,
        HuntStatus.draft,
      );
      await writer.update(_id, _draft);
      await writer.delete(_id);
      expect((await writer.submitForReview(_id)).status, HuntStatus.pending);
      expect(requests.map((r) => (r.method, r.uri.path)), [
        (ApiMethod.post, _base),
        (ApiMethod.put, '$_base/$_id'),
        (ApiMethod.delete, '$_base/$_id'),
        (ApiMethod.post, '$_base/$_id/submit'),
      ]);
      expect(requests.map((r) => r.headers['Idempotency-Key']), [
        _key,
        null,
        null,
        null,
      ]);
      final expected = {
        'placeName': 'Test lookout',
        'claimedDistrict': 'Kandy',
        'description': 'Synthetic details',
        'latitude': 7.1,
        'longitude': 80.2,
        'gpsAccuracyMeters': 8,
      };
      expect(jsonDecode(requests[0].body!), {
        ...expected,
        'locationCapturedAtUtc': '2020-01-01T00:00:00.000Z',
      });
      expect(jsonDecode(requests[1].body!), expected);
      expect(requests[2].body, isNull);
      expect(requests[3].body, isNull);
    },
  );

  test(
    'Writer validates coordinates, GPS metadata, route ID and key locally',
    () async {
      final writer = ApiHunterWriter(
        api(FakeTransport((_) async => fail('Unexpected write'))),
        enabled: true,
      );
      await expectLater(
        writer.create(_draft, idempotencyKey: 'invalid key'),
        throwsA(_error(ApiError.rejected)),
      );
      await expectLater(
        writer.delete('../invalid'),
        throwsA(_error(ApiError.notFound)),
      );
      for (final input in [
        const HunterDraftInput(
          placeName: 'Name',
          claimedDistrict: 'Kandy',
          latitude: 91,
          longitude: 0,
        ),
        const HunterDraftInput(
          placeName: 'Name',
          claimedDistrict: 'Kandy',
          latitude: 0,
          longitude: 0,
          gpsAccuracyMeters: 0,
        ),
        HunterDraftInput(
          placeName: 'Name',
          claimedDistrict: 'Kandy',
          latitude: 0,
          longitude: 0,
          locationCapturedAtUtc: DateTime.now().toUtc().add(
            const Duration(minutes: 6),
          ),
        ),
      ]) {
        await expectLater(
          writer.update(_id, input),
          throwsA(_error(ApiError.rejected)),
        );
      }
    },
  );

  test(
    'Writer exposes failure kinds and never retries uncertain writes',
    () async {
      for (final (status, kind) in [
        (401, ApiError.unauthorized),
        (403, ApiError.forbidden),
        (404, ApiError.notFound),
        (409, ApiError.conflict),
        (503, ApiError.server),
      ]) {
        var calls = 0;
        final writer = ApiHunterWriter(
          api(
            FakeTransport((_) async {
              calls++;
              return TransportResponse(status, []);
            }),
          ),
          enabled: true,
        );
        await expectLater(writer.update(_id, _draft), throwsA(_error(kind)));
        expect(calls, 1);
      }
      final writer = ApiHunterWriter(
        api(FakeTransport((_) async => throw const TransportFailure())),
        enabled: true,
      );
      await expectLater(writer.delete(_id), throwsA(_error(ApiError.network)));
    },
  );

  test('Writer rejects a stale response after account switching', () async {
    final pending = Completer<TransportResponse>();
    var count = 0;
    final writer = ApiHunterWriter(
      api(
        FakeTransport((_) {
          count++;
          return pending.future;
        }),
      ),
      enabled: true,
    );
    final request = writer.create(_draft, idempotencyKey: _key);
    final expectation = expectLater(
      request,
      throwsA(_error(ApiError.unauthorized)),
    );
    await session.authenticate(
      const SessionCredential(
        user: UserRef('replacement'),
        accessToken: 'synthetic-replacement',
      ),
    );
    pending.complete(_response(201));
    await expectation;
    await expectLater(
      writer.submitForReview(_id),
      throwsA(_error(ApiError.unauthorized)),
    );
    expect(count, 1);
  });
}
