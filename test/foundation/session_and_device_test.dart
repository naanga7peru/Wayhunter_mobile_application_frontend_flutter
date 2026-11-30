import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wayhunter_mobile/core/auth/session_controller.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/network/session_api.dart';
import 'package:wayhunter_mobile/core/services/device_interfaces.dart';
import 'package:wayhunter_mobile/core/storage/android_credential_store.dart';
import 'package:wayhunter_mobile/core/storage/credential_store.dart';
import 'package:wayhunter_mobile/shared/domain/models/navigation_refs.dart';

import 'api_client_test.dart' show FakeTransport;

class MemoryCredentialStore implements CredentialStore {
  MemoryCredentialStore([this.saved]);

  SessionCredential? saved;
  Completer<SessionCredential?>? pendingRead;
  Completer<void>? pendingWrite;
  bool failClear = false;
  bool failWrite = false;
  bool persistBeforeWriteFailure = false;
  bool failClearAfterWrite = false;
  int readCount = 0;
  int writeCount = 0;

  @override
  Future<SessionCredential?> read() async {
    readCount++;
    return pendingRead == null ? saved : await pendingRead!.future;
  }

  @override
  Future<void> write(SessionCredential credential) async {
    writeCount++;
    if (pendingWrite case final completion?) await completion.future;
    if (failWrite) {
      if (persistBeforeWriteFailure) saved = credential;
      if (failClearAfterWrite) failClear = true;
      throw const CredentialStorageException();
    }
    saved = credential;
  }

  @override
  Future<void> clear() async {
    if (failClear) throw const CredentialStorageException();
    saved = null;
  }
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const credential = SessionCredential(
    user: UserRef('user-1'),
    accessToken: 'fixture-token',
  );
  const replacement = SessionCredential(
    user: UserRef('user-2'),
    accessToken: 'fixture-replacement-token',
  );

  group('session-bound transport', () {
    const path = ['test-resource'];
    late SessionController session;
    late Completer<TransportResponse> response;
    late FakeTransport transport;
    late ApiClient client;
    late SessionApi api;
    late List<int> statuses;
    final unauthorized = throwsA(
      isA<ApiException>().having(
        (error) => error.kind,
        'kind',
        ApiError.unauthorized,
      ),
    );

    setUp(() async {
      session = SessionController(MemoryCredentialStore(credential));
      addTearDown(session.dispose);
      await session.restore();
      response = Completer<TransportResponse>();
      transport = FakeTransport((_) => response.future);
      client = ApiClient(
        baseUrl: Uri.parse('https://example.test'),
        transport: transport,
        tokens: session,
        captureUnauthorizedHandler: session.captureUnauthorizedHandler,
      );
      api = SessionApi(client, session);
      statuses = [];
    });

    test(
      'current session receives one callback and forwards headers',
      () async {
        final result = api.request(
          ApiMethod.post,
          path,
          idempotencyKey: 'fixture-operation',
          ifMatch: '"fixture-revision"',
          expectedSuccessStatus: 201,
          onSuccessStatus: statuses.add,
        );
        expect(
          transport.requests.single.headers,
          containsPair('Idempotency-Key', 'fixture-operation'),
        );
        expect(
          transport.requests.single.headers,
          containsPair('If-Match', '"fixture-revision"'),
        );
        response.complete(const TransportResponse(201, [123, 125]));
        expect(await result, isEmpty);
        expect(statuses, [201]);
      },
    );

    for (final status in [200, 204]) {
      test('current session receives one callback for empty $status', () async {
        final result = api.request(
          ApiMethod.get,
          path,
          onSuccessStatus: statuses.add,
        );
        response.complete(TransportResponse(status, []));
        expect(await result, isNull);
        expect(statuses, [status]);
      });
    }

    for (final status in [200, 401]) {
      test('late $status cannot affect the replacement account', () async {
        final rejected = expectLater(
          api.request(ApiMethod.get, path, onSuccessStatus: statuses.add),
          unauthorized,
        );
        expect(transport.requests, hasLength(1));
        await session.authenticate(
          SessionCredential(
            user: replacement.user,
            accessToken: credential.accessToken,
          ),
        );
        response.complete(TransportResponse(status, [123, 125]));
        await rejected;
        expect(statuses, isEmpty);
        expect(session.state.status, SessionStatus.authenticated);
        expect(session.state.user?.id, replacement.user.id);
        expect(session.currentSessionRejected, isFalse);
      });
    }

    test('late success cannot invoke the callback after logout', () async {
      final rejected = expectLater(
        api.request(ApiMethod.get, path, onSuccessStatus: statuses.add),
        unauthorized,
      );
      expect(transport.requests, hasLength(1));
      final logout = session.clear();
      response.complete(const TransportResponse(204, []));
      await rejected;
      await logout;
      expect(statuses, isEmpty);
      expect(session.state.status, SessionStatus.signedOut);
    });

    test(
      'a rejected session cannot receive a pending success callback',
      () async {
        final rejected = expectLater(
          api.request(ApiMethod.get, path, onSuccessStatus: statuses.add),
          unauthorized,
        );
        session.captureUnauthorizedHandler()();
        expect(session.currentSessionRejected, isTrue);
        response.complete(const TransportResponse(200, [123, 125]));
        await rejected;
        expect(statuses, isEmpty);
      },
    );

    test('malformed JSON still fires the direct API status callback', () async {
      final rejected = expectLater(
        client.request(ApiMethod.get, path, onSuccessStatus: statuses.add),
        throwsA(
          isA<ApiException>()
              .having((error) => error.kind, 'kind', ApiError.invalidResponse)
              .having((error) => error.statusCode, 'status', 200),
        ),
      );
      expect(
        transport.requests.single.headers,
        isNot(contains('Authorization')),
      );
      response.complete(const TransportResponse(200, [123]));
      await rejected;
      expect(statuses, [200]);
    });

    test('unexpected 2xx status does not fire the callback', () async {
      final rejected = expectLater(
        api.request(
          ApiMethod.get,
          path,
          expectedSuccessStatus: 200,
          onSuccessStatus: statuses.add,
        ),
        throwsA(
          isA<ApiException>()
              .having((error) => error.kind, 'kind', ApiError.invalidResponse)
              .having((error) => error.statusCode, 'status', 201),
        ),
      );
      response.complete(const TransportResponse(201, [123, 125]));
      await rejected;
      expect(statuses, isEmpty);
    });

    test('per-call timeout overrides default and skips the callback', () async {
      await expectLater(
        api.request(
          ApiMethod.get,
          path,
          timeout: Duration.zero,
          onSuccessStatus: statuses.add,
        ),
        throwsA(
          isA<ApiException>().having(
            (error) => error.kind,
            'kind',
            ApiError.timeout,
          ),
        ),
      ).timeout(const Duration(seconds: 2));
      response.complete(const TransportResponse(200, [123, 125]));
      await Future<void>.delayed(Duration.zero);
      expect(statuses, isEmpty);
    });
  });

  test(
    'session restores, expires, and can authenticate and clear again',
    () async {
      final storage = MemoryCredentialStore(credential);
      final session = SessionController(storage);
      addTearDown(session.dispose);
      expect(session.state.status, SessionStatus.signedOut);

      final restoration = session.restore();
      expect(session.state.status, SessionStatus.restoring);
      expect(session.accessToken, isNull);
      await restoration;
      expect(session.state.status, SessionStatus.authenticated);
      expect(session.state.user?.id, credential.user.id);
      expect(session.accessToken, credential.accessToken);

      final expiry = session.expire();
      expect(session.state.status, SessionStatus.expired);
      expect(session.accessToken, isNull);
      await expiry;
      expect(storage.saved, isNull);

      await session.authenticate(credential);
      expect(storage.saved, same(credential));
      expect(session.state.status, SessionStatus.authenticated);
      await session.clear();
      expect(session.state.status, SessionStatus.signedOut);
      expect(session.state.user, isNull);
      expect(session.accessToken, isNull);
      expect(storage.saved, isNull);
    },
  );

  test(
    'clear prevents an in-flight restore from reviving the session',
    () async {
      final storage = MemoryCredentialStore()..pendingRead = Completer();
      final session = SessionController(storage);
      addTearDown(session.dispose);
      final restoration = session.restore();
      await Future<void>.delayed(Duration.zero);
      final clearing = session.clear();
      storage.pendingRead!.complete(credential);

      await restoration;
      await clearing;
      expect(session.state.status, SessionStatus.signedOut);
      expect(session.accessToken, isNull);
      expect(storage.saved, isNull);
    },
  );

  test(
    'storage failures leave the session unusable and surface to callers',
    () async {
      final storage = MemoryCredentialStore();
      final session = SessionController(storage);
      addTearDown(session.dispose);
      await session.authenticate(credential);
      storage.failClear = true;
      await expectLater(
        session.clear(),
        throwsA(isA<CredentialStorageException>()),
      );
      expect(session.accessToken, isNull);
      expect(session.state.status, SessionStatus.signedOut);
      await session.restore();
      expect(session.accessToken, isNull);
      storage.failClear = false;
      await session.clear();
      expect(storage.saved, isNull);
    },
  );

  test('concurrent restore callers await the same storage read', () async {
    final storage = MemoryCredentialStore()..pendingRead = Completer();
    final session = SessionController(storage);
    addTearDown(session.dispose);

    final first = session.restore();
    final second = session.restore();
    expect(second, same(first));
    expect(session.state.status, SessionStatus.restoring);
    storage.pendingRead!.complete(credential);

    await Future.wait([first, second]);
    expect(storage.readCount, 1);
    expect(session.state.user?.id, credential.user.id);
  });

  test('failed User B replacement cannot restore User A on restart', () async {
    final storage = MemoryCredentialStore(credential);
    final session = SessionController(storage);
    addTearDown(session.dispose);
    await session.restore();
    expect(session.state.user?.id, credential.user.id);

    storage.failWrite = true;
    await expectLater(
      session.authenticate(replacement),
      throwsA(isA<CredentialStorageException>()),
    );
    expect(session.state.status, SessionStatus.signedOut);
    expect(session.accessToken, isNull);
    expect(storage.saved, isNull);

    final restarted = SessionController(storage);
    addTearDown(restarted.dispose);
    await restarted.restore();
    expect(restarted.state.status, SessionStatus.signedOut);
    expect(restarted.state.user, isNull);
    expect(restarted.accessToken, isNull);
  });

  test('replacement clear failure is surfaced before any write', () async {
    final storage = MemoryCredentialStore(credential)..failClear = true;
    final session = SessionController(storage);
    addTearDown(session.dispose);
    await session.restore();

    await expectLater(
      session.authenticate(replacement),
      throwsA(isA<CredentialStorageException>()),
    );
    expect(storage.writeCount, 0);
    expect(storage.saved, same(credential));
    expect(session.state.status, SessionStatus.signedOut);
    expect(session.accessToken, isNull);
    await session.restore();
    expect(session.state.user, isNull);

    storage.failClear = false;
    await session.clear();
    final restarted = SessionController(storage);
    addTearDown(restarted.dispose);
    await restarted.restore();
    expect(restarted.accessToken, isNull);
  });

  test('failed writes clean up a partially persisted replacement', () async {
    final storage = MemoryCredentialStore(credential)
      ..failWrite = true
      ..persistBeforeWriteFailure = true;
    final session = SessionController(storage);
    addTearDown(session.dispose);
    await session.restore();

    await expectLater(
      session.authenticate(replacement),
      throwsA(isA<CredentialStorageException>()),
    );
    expect(storage.saved, isNull);
    expect(session.accessToken, isNull);
  });

  test('failed write and cleanup both surface to the caller', () async {
    final storage = MemoryCredentialStore(credential)
      ..failWrite = true
      ..persistBeforeWriteFailure = true
      ..failClearAfterWrite = true;
    final session = SessionController(storage);
    addTearDown(session.dispose);
    await session.restore();

    await expectLater(
      session.authenticate(replacement),
      throwsA(
        isA<CredentialReplacementCleanupException>()
            .having(
              (error) => error.writeError,
              'write error',
              isA<CredentialStorageException>(),
            )
            .having(
              (error) => error.clearError,
              'clear error',
              isA<CredentialStorageException>(),
            ),
      ),
    );
    expect(session.state.status, SessionStatus.signedOut);
    expect(session.accessToken, isNull);
  });

  test('clear supersedes an authentication queued behind restore', () async {
    final storage = MemoryCredentialStore(credential)
      ..pendingRead = Completer();
    final session = SessionController(storage);
    addTearDown(session.dispose);
    final restoration = session.restore();
    await Future<void>.delayed(Duration.zero);

    final authentication = expectLater(
      session.authenticate(replacement),
      throwsA(isA<SessionOperationSupersededException>()),
    );
    final clearing = session.clear();
    storage.pendingRead!.complete(credential);

    await Future.wait([restoration, authentication, clearing]);
    expect(storage.writeCount, 0);
    expect(storage.saved, isNull);
    expect(session.state.status, SessionStatus.signedOut);
    expect(session.accessToken, isNull);
  });

  test(
    'clear during a write prevents publication and removes the saved token',
    () async {
      final storage = MemoryCredentialStore(credential)
        ..pendingWrite = Completer();
      final session = SessionController(storage);
      addTearDown(session.dispose);
      await session.restore();

      final authentication = expectLater(
        session.authenticate(replacement),
        throwsA(isA<SessionOperationSupersededException>()),
      );
      await Future<void>.delayed(Duration.zero);
      expect(storage.writeCount, 1);
      expect(storage.saved, isNull);
      expect(session.accessToken, isNull);

      final clearing = session.clear();
      storage.pendingWrite!.complete();
      await Future.wait([authentication, clearing]);
      expect(storage.saved, isNull);
      expect(session.state.status, SessionStatus.signedOut);
      expect(session.accessToken, isNull);
    },
  );

  test('unavailable storage never persists a credential', () async {
    final session = SessionController(const UnavailableCredentialStore());
    addTearDown(session.dispose);
    await expectLater(
      session.restore(),
      throwsA(isA<CredentialStorageException>()),
    );
    await expectLater(
      session.authenticate(credential),
      throwsA(isA<CredentialStorageException>()),
    );
    expect(session.state.status, SessionStatus.signedOut);
    expect(session.accessToken, isNull);
  });

  test(
    'Android storage delegates to secure platform channel and scopes keys',
    () async {
      const channel = MethodChannel(
        'plugins.it_nomads.com/flutter_secure_storage',
      );
      final values = <String, String>{};
      final messenger = binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (message) async {
        final key = message.arguments['key'] as String;
        return switch (message.method) {
          'read' => values[key],
          'write' => values[key] = message.arguments['value'] as String,
          'delete' => values.remove(key),
          _ => throw MissingPluginException(),
        };
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final staging = AndroidCredentialStore(namespace: 'staging');
      final production = AndroidCredentialStore(namespace: 'production');
      await staging.write(credential);
      expect(values.keys, ['wayhunter.session.staging']);
      expect((await staging.read())?.accessToken, credential.accessToken);
      expect(await production.read(), isNull);
      values['wayhunter.session.staging'] = 'bad data';
      await expectLater(
        staging.read(),
        throwsA(isA<CredentialStorageException>()),
      );
      await staging.clear();
      expect(await staging.read(), isNull);
    },
  );

  test(
    'unavailable device adapter produces explicit states and no sample data',
    () async {
      const device = UnavailableDeviceServices();
      expect(
        await device.check(DevicePermission.location),
        DevicePermissionStatus.unavailable,
      );
      expect(
        await device.request(DevicePermission.camera),
        DevicePermissionStatus.unavailable,
      );
      expect(await device.availability(), MapProviderStatus.unavailable);
      expect(
        await device.status('test-operation'),
        MediaUploadStatus.unavailable,
      );
      await expectLater(
        device.read(),
        throwsA(isA<DeviceUnavailableException>()),
      );
      await expectLater(
        device.takePhoto(),
        throwsA(isA<DeviceUnavailableException>()),
      );
      await expectLater(
        device.recordVideo(),
        throwsA(isA<DeviceUnavailableException>()),
      );
    },
  );
}
