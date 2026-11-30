import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wayhunter_mobile/app/bootstrap/foundation_services.dart';
import 'package:wayhunter_mobile/app/router/app_router.dart';
import 'package:wayhunter_mobile/core/auth/session_controller.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/services/device_interfaces.dart';
import 'package:wayhunter_mobile/core/storage/credential_store.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_states.dart';
import 'package:wayhunter_mobile/features/memories/data/trip_memories_api.dart';
import 'package:wayhunter_mobile/features/memories/data/trip_memory_create_recovery.dart';
import 'package:wayhunter_mobile/features/memories/domain/trip_memory.dart';
import 'package:wayhunter_mobile/features/memories/presentation/memories_screens.dart';
import 'package:wayhunter_mobile/features/safety/data/trip_hazards_api.dart';
import 'package:wayhunter_mobile/features/safety/domain/hazard_warning.dart';
import 'package:wayhunter_mobile/features/safety/presentation/safety_screens.dart';
import 'package:wayhunter_mobile/shared/domain/models/navigation_refs.dart';

const _owner = '51000000-0000-0000-0000-000000000001';
const _other = '51000000-0000-0000-0000-000000000002';
const _plan = '51000000-0000-0000-0000-000000000003';
const _hazard = '51000000-0000-0000-0000-000000000004';
const _memory = '51000000-0000-0000-0000-000000000005';
const _operation = '51000000-0000-0000-0000-000000000006';

TransportResponse _json(Object value, [int status = 200]) =>
    TransportResponse(status, utf8.encode(jsonEncode(value)));

Map<String, Object?> _warning({int status = 2}) => {
  'hazardId': _hazard,
  'status': status,
  'isVerified': status == 2,
  'latitude': 6.9271,
  'longitude': 79.8612,
  'description': 'Synthetic road hazard',
  'hasPhotoEvidence': true,
  'photoCapturedAtUtc': '2026-11-22T10:00:00Z',
  'reportedAtUtc': '2026-11-22T10:05:00Z',
  'expiresAtUtc': '2026-11-23T10:05:00Z',
  'verifiedAtUtc': status == 2 ? '2026-11-22T11:00:00Z' : null,
  'resolvedAtUtc': status == 3 ? '2026-11-22T12:00:00Z' : null,
};

Map<String, Object?> _memoryDto() => {
  'memoryId': _memory,
  'tripPlanId': _plan,
  'tripStopId': null,
  'caption': 'Synthetic memory',
  'visibility': 0,
  'createdAtUtc': '2026-11-22T10:00:00Z',
  'updatedAtUtc': '2026-11-22T10:00:00Z',
  'media': null,
};

class _Store implements CredentialStore {
  SessionCredential? value;
  @override
  Future<SessionCredential?> read() async => value;
  @override
  Future<void> write(SessionCredential credential) async => value = credential;
  @override
  Future<void> clear() async => value = null;
}

class _Transport implements HttpTransport {
  final requests = <TransportRequest>[];
  late Future<TransportResponse> Function(TransportRequest) respond;
  @override
  Future<TransportResponse> send(TransportRequest request) {
    requests.add(request);
    return respond(request);
  }
}

class _MemoryRecoveryStore implements MemoryCreateRecoveryStore {
  final records = <(String, String), PendingMemoryCreate>{};
  bool failRead = false;
  bool failSave = false;
  bool failClear = false;

  @override
  Future<PendingMemoryCreate?> read(String owner, String trip) async {
    if (failRead) throw const MemoryRecoveryStorageException();
    return records[(owner, trip)];
  }

  @override
  Future<void> write(
    String owner,
    String trip,
    PendingMemoryCreate? pending,
  ) async {
    if (pending == null) {
      if (failClear) throw const MemoryRecoveryStorageException();
      records.remove((owner, trip));
    } else {
      if (failSave) throw const MemoryRecoveryStorageException();
      records[(owner, trip)] = pending;
    }
  }
}

class _Harness {
  _Harness({
    MemoryCreateRecoveryStore? memoryStore,
    this.timeout = const Duration(seconds: 15),
  }) : memoryStore = memoryStore ?? _MemoryRecoveryStore();

  final MemoryCreateRecoveryStore memoryStore;
  final Duration timeout;
  final store = _Store();
  final transport = _Transport();
  late final session = SessionController(store);
  late final client = ApiClient(
    baseUrl: Uri.https('example.invalid'),
    transport: transport,
    tokens: session,
    timeout: timeout,
    captureUnauthorizedHandler: session.captureUnauthorizedHandler,
  );

  TripMemoryCreateRecovery recovery() =>
      TripMemoryCreateRecovery(TripMemoriesApi(client, session), memoryStore);

  Future<void> signIn([
    String owner = _owner,
    String token = 'synthetic-owner',
  ]) => session.authenticate(
    SessionCredential(user: UserRef(owner), accessToken: token),
  );
}

Future<void> _openTripMemories(WidgetTester tester, _Harness h) async {
  await h.signIn();
  await tester.pumpWidget(
    FoundationServices(
      api: h.client,
      session: h.session,
      memoryRecovery: h.memoryStore,
      child: MaterialApp(
        onGenerateRoute: AppRouter((_) {}).onGenerateRoute,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).pushNamed<void>(
                tripMemoriesRoute,
                arguments: const TripPlanRef(_plan),
              ),
              child: const Text('Open trip memories'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open trip memories'));
  await tester.pumpAndSettle();
}

class _DeviceProbe
    implements DevicePermissions, CurrentLocation, LiveMediaCapture {
  int permissionChecks = 0;
  int permissionRequests = 0;
  int locationReads = 0;
  int cameraCaptures = 0;

  @override
  Future<DevicePermissionStatus> check(DevicePermission permission) async {
    permissionChecks++;
    return DevicePermissionStatus.unavailable;
  }

  @override
  Future<DevicePermissionStatus> request(DevicePermission permission) async {
    permissionRequests++;
    return DevicePermissionStatus.unavailable;
  }

  @override
  Future<LocationSample> read() async {
    locationReads++;
    throw const DeviceUnavailableException();
  }

  @override
  Future<LiveCapture> takePhoto() async {
    cameraCaptures++;
    throw const DeviceUnavailableException();
  }

  @override
  Future<LiveCapture> recordVideo() async =>
      throw const DeviceUnavailableException();
}

void main() {
  testWidgets('Write a memory opens the form and back keeps the list', (
    tester,
  ) async {
    final h = _Harness();
    h.transport.respond = (_) async => _json([]);
    await _openTripMemories(tester, h);

    await tester.tap(find.text('Write a memory'));
    await tester.pumpAndSettle();
    final create = find.byType(TripMemoryCreateScreen);
    expect(create, findsOneWidget);
    final result = ModalRoute.of<bool>(tester.element(create))!.popped;

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(create, findsNothing);
    expect(await result, isNull);
    expect(find.text('No saved memories'), findsOneWidget);
    expect(h.transport.requests.map((request) => request.method), [
      ApiMethod.get,
    ]);
  });

  testWidgets('saving returns true and refreshes trip memories', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final h = _Harness();
    Map<String, Object?>? saved;
    h.transport.respond = (request) async {
      switch (request.method) {
        case ApiMethod.get:
          return _json([?saved]);
        case ApiMethod.post:
          saved = _memoryDto()
            ..['caption'] = jsonDecode(request.body!)['caption'];
          return _json(saved!, 201);
        default:
          fail('Unexpected request');
      }
    };
    await _openTripMemories(tester, h);
    expect(find.text('No saved memories'), findsOneWidget);

    await tester.tap(find.text('Write a memory'));
    await tester.pumpAndSettle();
    final create = find.byType(TripMemoryCreateScreen);
    final result = ModalRoute.of<bool>(tester.element(create))!.popped;
    const caption = 'A quiet stop';
    await tester.enterText(find.byType(TextFormField), caption);
    final save = find.text('Save private memory');
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(create, findsNothing);
    expect(await result, isTrue);
    expect(find.text(caption), findsOneWidget);
    expect(h.transport.requests.map((request) => request.method), [
      ApiMethod.get,
      ApiMethod.post,
      ApiMethod.get,
    ]);
  });

  testWidgets('memory details returns true after deletion and refreshes list', (
    tester,
  ) async {
    final h = _Harness();
    var deleted = false;
    h.transport.respond = (request) async {
      switch (request.method) {
        case ApiMethod.get when request.uri.path.endsWith('/memories'):
          return _json([if (!deleted) _memoryDto()]);
        case ApiMethod.get:
          return _json(_memoryDto());
        case ApiMethod.delete:
          deleted = true;
          return const TransportResponse(204, []);
        default:
          fail('Unexpected request');
      }
    };
    await _openTripMemories(tester, h);

    await tester.tap(find.text('Synthetic memory'));
    await tester.pumpAndSettle();
    final details = find.byType(TripMemoryDetailsScreen);
    expect(details, findsOneWidget);
    final result = ModalRoute.of<bool>(tester.element(details))!.popped;
    await tester.tap(find.text('Delete memory'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(details, findsNothing);
    expect(await result, isTrue);
    expect(find.text('No saved memories'), findsOneWidget);
    expect(h.transport.requests.map((request) => request.method), [
      ApiMethod.get,
      ApiMethod.get,
      ApiMethod.delete,
      ApiMethod.get,
    ]);
  });

  testWidgets('lost save survives restart and retries only on user action', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    FlutterSecureStorage.setMockInitialValues({});
    const storage = SecureMemoryCreateRecoveryStore('synthetic-staging');
    final h = _Harness(memoryStore: storage);
    TransportRequest? committed;
    final memory = _memoryDto()..['caption'] = 'A quiet stop';
    h.transport.respond = (request) async {
      if (request.method == ApiMethod.get) return _json([]);
      committed = request;
      throw const TransportFailure();
    };
    await _openTripMemories(tester, h);
    await tester.tap(find.text('Write a memory'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'A quiet stop');
    final save = find.text('Save private memory');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('Memory was not confirmed'), findsOneWidget);
    final pending = await storage.read(_owner, _plan);
    expect(pending?.operationId, jsonDecode(committed!.body!)['operationId']);

    await tester.pumpWidget(const SizedBox.shrink());
    final restarted = _Harness(
      memoryStore: SecureMemoryCreateRecoveryStore('synthetic-staging'),
    );
    restarted.transport.respond = (request) async {
      if (request.method == ApiMethod.get) return _json([memory]);
      expect(request.body, committed!.body);
      return _json(memory, 200);
    };
    await _openTripMemories(tester, restarted);
    await tester.tap(find.text('Write a memory'));
    await tester.pumpAndSettle();
    final caption = find.byType(TextFormField);
    expect(find.text('Memory save pending'), findsOneWidget);
    expect(restarted.transport.requests.single.method, ApiMethod.get);
    expect(
      tester.widget<TextFormField>(caption).controller!.text,
      'A quiet stop',
    );
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).readOnly,
      isTrue,
    );
    final retry = find.text('Retry');
    await tester.ensureVisible(retry);
    await tester.pumpAndSettle();
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(restarted.transport.requests.map((request) => request.method), [
      ApiMethod.get,
      ApiMethod.post,
      ApiMethod.get,
    ]);
    expect(await storage.read(_owner, _plan), isNull);
    expect(find.text('A quiet stop'), findsOneWidget);
  });

  test(
    'pending operations are isolated by owner, trip and environment',
    () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      FlutterSecureStorage.setMockInitialValues({});
      const staging = SecureMemoryCreateRecoveryStore('staging-backend-a');
      const otherOrigin = SecureMemoryCreateRecoveryStore('staging-backend-b');
      const production = SecureMemoryCreateRecoveryStore(
        'production-backend-a',
      );
      const pending = (operationId: _operation, caption: 'Private test note');
      await staging.write(_owner, _plan, pending);
      expect(await staging.read(_owner, _plan), pending);
      expect(await staging.read(_other, _plan), isNull);
      expect(await staging.read(_owner, _hazard), isNull);
      expect(await otherOrigin.read(_owner, _plan), isNull);
      expect(await production.read(_owner, _plan), isNull);
    },
  );

  for (final logout in [true, false]) {
    testWidgets(
      'in-flight save is isolated on ${logout ? 'logout' : 'account switch'}',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1000));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final h = _Harness();
        final reply = Completer<TransportResponse>();
        h.transport.respond = (request) async =>
            request.method == ApiMethod.post ? reply.future : _json([]);
        await _openTripMemories(tester, h);
        await tester.tap(find.text('Write a memory'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byType(TextFormField),
          'Owner private note',
        );
        await tester.tap(find.text('Save private memory'));
        await tester.pumpAndSettle();
        final pending = await h.memoryStore.read(_owner, _plan);
        expect(pending?.caption, 'Owner private note');
        if (logout) {
          await h.session.clear();
        } else {
          await h.signIn(_other, 'other-token');
        }
        await tester.pumpAndSettle();
        reply.complete(
          _json(_memoryDto()..['caption'] = pending!.caption, 201),
        );
        await tester.pumpAndSettle();
        expect(find.text('Owner private note'), findsNothing);
        if (logout) {
          expect(find.text('Session expired'), findsOneWidget);
        } else {
          expect(find.byType(TripMemoryCreateScreen), findsOneWidget);
          expect(await h.recovery().restore(_plan), isNull);
        }
        expect(await h.memoryStore.read(_owner, _plan), pending);
        expect(
          h.transport.requests.where((r) => r.method == ApiMethod.post),
          hasLength(1),
        );
      },
    );
  }

  test('concurrent saves and stale retries do not send another POST', () async {
    final h = _Harness();
    await h.signIn();
    final started = Completer<void>();
    final reply = Completer<TransportResponse>();
    h.transport.respond = (_) {
      started.complete();
      return reply.future;
    };
    final write = h.recovery().save(
      _plan,
      caption: 'Synthetic memory',
      retry: null,
    );
    await started.future;
    final pending = await h.recovery().restore(_plan);
    expect(pending, isNotNull);
    final conflict = isA<ApiException>().having(
      (e) => e.kind,
      'kind',
      ApiError.conflict,
    );
    await expectLater(
      h.recovery().save(_plan, caption: 'Another note', retry: null),
      throwsA(conflict),
    );
    reply.complete(_json(_memoryDto(), 201));
    expect(await write, isTrue);
    expect(await h.recovery().restore(_plan), isNull);
    await expectLater(
      h.recovery().save(_plan, caption: '', retry: pending),
      throwsA(conflict),
    );
    expect(h.transport.requests, hasLength(1));
  });

  test('storage read and write failures prevent unsafe submission', () async {
    final store = _MemoryRecoveryStore()..failRead = true;
    final h = _Harness(memoryStore: store);
    await h.signIn();
    final recovery = h.recovery();
    final storageError = throwsA(isA<MemoryRecoveryStorageException>());
    await expectLater(recovery.restore(_plan), storageError);
    await expectLater(
      recovery.save(_plan, caption: 'Synthetic memory', retry: null),
      storageError,
    );
    store
      ..failRead = false
      ..failSave = true;
    await expectLater(
      recovery.save(_plan, caption: 'Synthetic memory', retry: null),
      storageError,
    );
    expect(h.transport.requests, isEmpty);

    store
      ..failSave = false
      ..failClear = true;
    h.transport.respond = (_) async => _json(_memoryDto(), 201);
    expect(
      await recovery.save(_plan, caption: 'Synthetic memory', retry: null),
      isFalse,
    );
    final pending = await recovery.restore(_plan);
    expect(pending, isNotNull);
    store.failClear = false;
    h.transport.respond = (_) async => _json(_memoryDto());
    expect(await recovery.save(_plan, caption: '', retry: pending), isTrue);
    expect(await recovery.restore(_plan), isNull);
    expect(h.transport.requests.last.body, h.transport.requests.first.body);
  });

  test(
    'timed out create keeps the exact operation for explicit retry',
    () async {
      final h = _Harness(timeout: Duration.zero);
      await h.signIn();
      final delayed = Completer<TransportResponse>();
      h.transport.respond = (_) => delayed.future;
      final recovery = h.recovery();
      await expectLater(
        recovery.save(_plan, caption: 'Synthetic memory', retry: null),
        throwsA(
          isA<ApiException>().having((e) => e.kind, 'kind', ApiError.timeout),
        ),
      );
      final pending = await recovery.restore(_plan);
      expect(pending, isNotNull);
      expect(h.transport.requests, hasLength(1));
      delayed.complete(_json(_memoryDto(), 201));
      h.transport.respond = (_) async => _json(_memoryDto());
      expect(await recovery.save(_plan, caption: '', retry: pending), isTrue);
      expect(h.transport.requests.last.body, h.transport.requests.first.body);
      expect(await recovery.restore(_plan), isNull);
    },
  );

  final unsuccessfulCreates = [
    (TransportResponse(401, []), ApiError.unauthorized),
    (TransportResponse(403, []), ApiError.forbidden),
    (TransportResponse(404, []), ApiError.notFound),
    (TransportResponse(409, []), ApiError.conflict),
    (TransportResponse(503, []), ApiError.server),
    (TransportResponse(201, [123]), ApiError.invalidResponse),
    (_json(_memoryDto(), 202), ApiError.invalidResponse),
    (
      _json(_memoryDto()..['tripPlanId'] = _hazard, 201),
      ApiError.invalidResponse,
    ),
    (
      _json(_memoryDto()..['caption'] = 'Different note', 200),
      ApiError.invalidResponse,
    ),
  ];
  for (final (response, kind) in unsuccessfulCreates) {
    test(
      'unconfirmed memory ${response.statusCode} ${kind.name} retains its operation',
      () async {
        final h = _Harness();
        await h.signIn();
        h.transport.respond = (_) async => response;
        await expectLater(
          h.recovery().save(_plan, caption: 'Synthetic memory', retry: null),
          throwsA(isA<ApiException>().having((e) => e.kind, 'kind', kind)),
        );
        final pending = await h.memoryStore.read(_owner, _plan);
        expect(
          pending?.operationId,
          jsonDecode(h.transport.requests.single.body!)['operationId'],
        );
      },
    );
  }

  test(
    'hazard adapter maps authenticated route-scoped response and states',
    () async {
      final h = _Harness();
      await h.signIn();
      h.transport.respond = (_) async =>
          _json([_warning(), _warning(status: 1)]);

      final warnings = await TripHazardsApi(
        h.client,
        h.session,
      ).listForTrip(_plan);

      expect(warnings.map((warning) => warning.status), [
        HazardStatus.verified,
        HazardStatus.reported,
      ]);
      expect(warnings.first.photoCapturedAtUtc.isUtc, isTrue);
      expect(
        warnings.first.reportedAtUtc.toIso8601String(),
        '2026-11-22T10:05:00.000Z',
      );
      expect(h.transport.requests.single.method, ApiMethod.get);
      expect(
        h.transport.requests.single.uri.path,
        '/api/mobile/trips/$_plan/hazards',
      );
      expect(
        h.transport.requests.single.headers['Authorization'],
        'Bearer synthetic-owner',
      );
    },
  );

  test(
    'hazard malformed DTO, invalid trip ID and switched account fail closed',
    () async {
      final h = _Harness();
      await h.signIn();
      h.transport.respond = (_) async => _json([
        {'hazardId': 'bad'},
      ]);
      await expectLater(
        TripHazardsApi(h.client, h.session).listForTrip(_plan),
        throwsA(
          isA<ApiException>().having(
            (e) => e.kind,
            'kind',
            ApiError.invalidResponse,
          ),
        ),
      );
      await expectLater(
        TripHazardsApi(h.client, h.session).listForTrip('bad'),
        throwsA(
          isA<ApiException>().having((e) => e.kind, 'kind', ApiError.notFound),
        ),
      );
      final scoped = TripHazardsApi(h.client, h.session);
      await h.signIn(_other, 'synthetic-other');
      await expectLater(
        scoped.listForTrip(_plan),
        throwsA(
          isA<ApiException>().having(
            (e) => e.kind,
            'kind',
            ApiError.unauthorized,
          ),
        ),
      );
      expect(h.transport.requests, hasLength(1));
    },
  );

  test(
    'memory adapter sends source-defined private create body and maps CRUD DTOs',
    () async {
      final h = _Harness();
      await h.signIn();
      h.transport.respond = (request) async => switch (request.method) {
        ApiMethod.get when request.uri.path.endsWith('/memories') => _json([
          _memoryDto(),
        ]),
        ApiMethod.get => _json(_memoryDto()),
        ApiMethod.post => _json(_memoryDto(), 201),
        ApiMethod.delete => const TransportResponse(204, []),
        _ => fail('Unexpected request'),
      };
      final api = TripMemoriesApi(h.client, h.session);

      final listed = await api.list(_plan);
      final fetched = await api.get(_plan, _memory);
      final created = await api.create(
        _plan,
        operationId: _operation,
        caption: 'Synthetic memory',
      );
      await api.delete(_plan, _memory);

      expect(listed.single.visibility, TripMemoryVisibility.private);
      expect(fetched.id, _memory);
      expect(created.tripPlanId, _plan);
      final createRequest = h.transport.requests[2];
      expect(createRequest.method, ApiMethod.post);
      expect(createRequest.uri.path, '/api/mobile/trips/$_plan/memories');
      expect(jsonDecode(createRequest.body!), {
        'operationId': _operation,
        'tripStopId': null,
        'caption': 'Synthetic memory',
        'visibility': 0,
      });
      expect(h.transport.requests.last.method, ApiMethod.delete);
      expect(
        h.transport.requests.last.uri.path,
        '/api/mobile/trips/$_plan/memories/$_memory',
      );
    },
  );

  test(
    'memory unavailable, malformed DTO and account switch do not expose data',
    () async {
      final h = _Harness();
      await h.signIn();
      h.transport.respond = (_) async => const TransportResponse(503, []);
      final api = TripMemoriesApi(h.client, h.session);
      await expectLater(
        api.list(_plan),
        throwsA(
          isA<ApiException>().having((e) => e.kind, 'kind', ApiError.server),
        ),
      );
      h.transport.respond = (_) async => _json([
        {'memoryId': _memory},
      ]);
      await expectLater(
        api.list(_plan),
        throwsA(
          isA<ApiException>().having(
            (e) => e.kind,
            'kind',
            ApiError.invalidResponse,
          ),
        ),
      );
      final scoped = TripMemoriesApi(h.client, h.session);
      await h.signIn(_other, 'synthetic-other');
      await expectLater(
        scoped.list(_plan),
        throwsA(
          isA<ApiException>().having(
            (e) => e.kind,
            'kind',
            ApiError.unauthorized,
          ),
        ),
      );
    },
  );

  testWidgets(
    'empty hazards are not claimed safe and no device consent is requested',
    (tester) async {
      final h = _Harness();
      await h.signIn();
      h.transport.respond = (_) async => _json([]);
      final device = _DeviceProbe();
      await tester.pumpWidget(
        FoundationServices(
          api: h.client,
          session: h.session,
          permissions: device,
          location: device,
          capture: device,
          child: MaterialApp(
            home: TripSafetyScreen(
              plan: const TripPlanRef(_plan),
              api: TripHazardsApi(h.client, h.session),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView).first, const Offset(0, -600));
      await tester.pumpAndSettle();

      expect(find.text('Route warnings cannot be confirmed'), findsOneWidget);
      expect(
        find.textContaining('not confirmation that the route has no hazards'),
        findsOneWidget,
      );
      expect(device.permissionChecks, 0);
      expect(device.permissionRequests, 0);
      expect(device.locationReads, 0);
      expect(device.cameraCaptures, 0);
    },
  );

  testWidgets('memories screen surfaces backend storage unavailable state', (
    tester,
  ) async {
    final h = _Harness();
    await h.signIn();
    h.transport.respond = (_) async => const TransportResponse(503, []);
    await tester.pumpWidget(
      MaterialApp(
        home: TripMemoriesScreen(
          plan: const TripPlanRef(_plan),
          api: TripMemoriesApi(h.client, h.session),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).first, const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(find.text('Memories unavailable'), findsOneWidget);
    expect(
      find.textContaining('private trip memory store is unavailable'),
      findsOneWidget,
    );
    expect(find.byType(WayhunterUnavailableView), findsOneWidget);
  });
}
