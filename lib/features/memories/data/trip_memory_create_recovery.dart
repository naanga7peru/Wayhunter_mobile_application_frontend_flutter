import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/features/memories/data/trip_memories_api.dart';
import 'package:wayhunter_mobile/features/memories/domain/trip_memory.dart';

typedef PendingMemoryCreate = ({
  String operationId,
  String caption,
  String? tripStopId,
});

class MemoryRecoveryStorageException implements Exception {
  const MemoryRecoveryStorageException();
}

abstract interface class MemoryCreateRecoveryStore {
  Future<PendingMemoryCreate?> read(String owner, String trip);
  Future<void> write(String owner, String trip, PendingMemoryCreate? pending);
}

class SecureMemoryCreateRecoveryStore implements MemoryCreateRecoveryStore {
  const SecureMemoryCreateRecoveryStore(this._namespace);

  final String _namespace;
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(resetOnError: false),
  );

  // The key carries the scope. The value only contains the exact replay payload
  // that cannot be reconstructed from the route and the private text contract.
  String _key(String owner, String trip) =>
      'wayhunter.memory-create.v1.$_namespace.$owner.$trip';

  @override
  Future<PendingMemoryCreate?> read(String owner, String trip) => _access(
    () async {
      final value = await _storage.read(key: _key(owner, trip));
      if (value == null) return null;
      final decoded = jsonDecode(value);
      if (decoded case {
        'operationId': final String id,
        'caption': final String caption,
      } when isMemoryGuid(id) && caption.length <= 1000) {
        final stop = decoded['tripStopId'];

        if (stop != null && (stop is! String || !isMemoryGuid(stop))) {
          throw const MemoryRecoveryStorageException();
        }

        return (operationId: id, caption: caption, tripStopId: stop as String?);
      }
      throw const MemoryRecoveryStorageException();
    },
  );

  @override
  Future<void> write(String owner, String trip, PendingMemoryCreate? pending) =>
      _access(() {
        final key = _key(owner, trip);
        return pending == null
            ? _storage.delete(key: key)
            : _storage.write(
                key: key,
                value: jsonEncode({
                  'operationId': pending.operationId,
                  'caption': pending.caption,
                  'tripStopId': pending.tripStopId,
                }),
              );
      });

  Future<T> _access<T>(Future<T> Function() operation) async {
    try {
      return await operation();
    } on PlatformException {
      throw const MemoryRecoveryStorageException();
    } on MissingPluginException {
      throw const MemoryRecoveryStorageException();
    } on FormatException {
      throw const MemoryRecoveryStorageException();
    }
  }
}

class TripMemoryCreateRecovery {
  TripMemoryCreateRecovery(this.api, this._store);

  final TripMemoriesApi api;
  final MemoryCreateRecoveryStore? _store;
  static final _writes = Expando<Set<({String owner, String trip})>>();

  Future<PendingMemoryCreate?> restore(String tripId) async {
    final owner = _requireOwner();
    final pending = await _requireStore().read(owner, tripId.toLowerCase());
    _requireOwner();
    return pending;
  }

  Future<bool> save(
    String tripId, {
    required String caption,
    required PendingMemoryCreate? retry,
    String? tripStopId,
    List<int>? mediaBytes,
    String? mediaContentType,
  }) async {
    final owner = _requireOwner();
    final trip = tripId.toLowerCase();
    if (!isMemoryGuid(trip)) throw const ApiException(ApiError.notFound);
    final store = _requireStore();
    final writes = _writes[store] ??= {};
    final scope = (owner: owner, trip: trip);
    if (!writes.add(scope)) throw const ApiException(ApiError.conflict);
    try {
      final stored = await store.read(owner, trip);
      _requireOwner();
      // A stale form may neither replace another pending operation nor replay
      // one that a different form already confirmed and cleared.
      if (stored != retry) throw const ApiException(ApiError.conflict);
      final pending =
          stored ??
          (
            operationId: _newOperationId(),
            caption: caption,
            tripStopId: tripStopId,
          );

      if (pending.tripStopId != null && !isMemoryGuid(pending.tripStopId!)) {
        throw const ApiException(ApiError.rejected);
      }
      if (stored == null) {
        await store.write(owner, trip, pending);
        _requireOwner();
      }
      final memory = await api.create(
        trip,
        operationId: pending.operationId,
        caption: pending.caption,
        tripStopId: pending.tripStopId,
      );
      _requireOwner();
      if (mediaBytes != null) {
        final contentType = mediaContentType;
        if (contentType == null || mediaBytes.isEmpty) {
          throw const ApiException(ApiError.rejected);
        }
        await api.uploadDirect(
          trip,
          memoryId: memory.id,
          operationId: pending.operationId,
          contentType: contentType,
          bytes: mediaBytes,
        );
        _requireOwner();
      }
      try {
        await store.write(owner, trip, null);
      } on MemoryRecoveryStorageException {
        _requireOwner();
        return false;
      }
      _requireOwner();
      return true;
    } finally {
      writes.remove(scope);
    }
  }

  String _requireOwner() {
    final owner = api.owner;
    if (owner == null || !api.isCurrentAccount) {
      throw const ApiException(ApiError.unauthorized);
    }
    return owner;
  }

  MemoryCreateRecoveryStore _requireStore() =>
      _store ?? (throw const MemoryRecoveryStorageException());
}

String _newOperationId() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes
      .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
      .join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}
