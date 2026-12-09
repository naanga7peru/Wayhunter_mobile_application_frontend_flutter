import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/network/api_dto.dart';
import 'package:wayhunter_mobile/core/network/session_api.dart';

import '../domain/games_reader.dart';

class GamesPayloadFormatException implements Exception {
  const GamesPayloadFormatException(this.message);

  final String message;

  @override
  String toString() => message;
}

class ApiGamesReader implements GamesReader {
  const ApiGamesReader(this._api);

  final SessionApi _api;
  static const _invalid = ApiException(ApiError.invalidResponse);

  @override
  Future<List<PublicGame>> readGames({String? district}) async => _list(
    await _get(
      [],
      query: district == null || district.trim().isEmpty
          ? null
          : {'district': district.trim()},
    ),
    (item) => _game(_object(item)),
  );

  @override
  Future<PublicGameDetails?> readGame(String id) async {
    if (!isGameId(id)) throw ArgumentError.value(id, 'id', 'Expected a GUID');
    final Object? response;
    try {
      response = await _get([id]);
    } on ApiException catch (error) {
      if (error.kind == ApiError.notFound) return null;
      rethrow;
    }
    final dto = _object(response);
    final game = _game(dto);
    if (game.id.toLowerCase() != id.toLowerCase()) throw _invalid;
    return (game: game, stageCount: _count(dto, 'stageCount'));
  }

  @override
  Future<List<MyGameAttempt>> readMyAttempts() async =>
      _list(await _get(['me', 'attempts']), _attempt);

  @override
  Future<List<CreatedGameSummary>> readMyGames() async =>
      _list(await _get(['me']), (entry) {
        final dto = _object(entry);
        final id = _field<String>(dto, 'gameId');
        if (!isApiGuid(id)) throw _invalid;
        final title = _field<String?>(dto, 'title');
        final approvalValue = _field<String?>(dto, 'approvedAtUtc');
        final expiryValue = _field<String?>(dto, 'expiresAtUtc');
        final approval = approvalValue == null
            ? null
            : decodeApiUtc(approvalValue);
        final expiry = expiryValue == null ? null : decodeApiUtc(expiryValue);
        if (approval != null && expiry != null && !expiry.isAfter(approval)) {
          throw _invalid;
        }
        final status = switch (_field<int>(dto, 'status')) {
          0 => GameCreationStatus.pending,
          1 => GameCreationStatus.approved,
          2 => GameCreationStatus.rejected,
          3 => GameCreationStatus.archived,
          4 => GameCreationStatus.draft,
          5 => GameCreationStatus.disabled,
          _ => throw _invalid,
        };
        return CreatedGameSummary(
          title == null || title.trim().isEmpty ? 'Untitled game' : title,
          status,
          id: id,
          expiresAt: expiry,
          rejectionReason: _field<String?>(dto, 'rejectionReason'),
        );
      });

  Future<Object?> _get(List<String> path, {Map<String, String>? query}) =>
      _api.request(
        ApiMethod.get,
        ['api', 'mobile', 'games', ...path],
        query: query,
        expectedSuccessStatus: 200,
      );

  static PublicGame _game(Map<String, Object?> dto) {
    final title = _field<String>(dto, 'title');
    final minutes = _count(dto, 'durationMinutes');
    final published = decodeApiUtc(_field<String>(dto, 'publishedAtUtc'));
    final expires = decodeApiUtc(_field<String>(dto, 'expiresAtUtc'));
    if (title.trim().isEmpty || minutes == 0 || !expires.isAfter(published)) {
      throw _invalid;
    }
    return (
      id: _id(dto, 'gameId'),
      title: title,
      description: _field<String?>(dto, 'description'),
      district: _field<String?>(dto, 'district'),
      durationMinutes: minutes,
      publishedAt: published,
      expiresAt: expires,
    );
  }

  static MyGameAttempt _attempt(Object? item) {
    final dto = _object(item);
    final started = decodeApiUtc(_field<String>(dto, 'startedAtUtc'));
    final expiry = _field<String?>(dto, 'deadlineUtc');
    final deadline = expiry == null ? null : decodeApiUtc(expiry);
    if (deadline != null && !deadline.isAfter(started)) throw _invalid;
    final status = switch (_field<int>(dto, 'status')) {
      0 => GameAttemptStatus.notStarted,
      1 => GameAttemptStatus.inProgress,
      2 => GameAttemptStatus.waitingForVerification,
      3 => GameAttemptStatus.completed,
      4 => GameAttemptStatus.rejected,
      _ => throw _invalid,
    };
    final isVerifiedWinner = _field<bool?>(dto, 'isVerifiedWinner') ?? false;

    final rewardCoins = _field<int?>(dto, 'rewardCoins');

    if (isVerifiedWinner && status != GameAttemptStatus.completed) {
      throw _invalid;
    }

    if (rewardCoins != null && (!isVerifiedWinner || rewardCoins <= 0)) {
      throw _invalid;
    }

    return (
      id: _id(dto, 'attemptId'),
      gameId: _id(dto, 'gameId'),
      startedAt: started,
      deadline: deadline,
      status: status,
      isVerifiedWinner: isVerifiedWinner,
      rewardCoins: rewardCoins,
      currentStepNumber: _count(dto, 'currentStepNumber'),
      totalSteps: _count(dto, 'totalSteps'),
    );
  }

  static List<T> _list<T>(Object? value, T Function(Object?) decode) {
    if (value is! List<Object?>) {
      throw GamesPayloadFormatException(
        'Expected a JSON array but received ${value.runtimeType}.',
      );
    }
    return List.unmodifiable(value.map(decode));
  }

  static Map<String, Object?> _object(Object? value) {
    if (value is Map<String, Object?>) return value;
    throw GamesPayloadFormatException(
      'Expected a game JSON object but received ${value.runtimeType}.',
    );
  }

  static T _field<T>(Map<String, Object?> dto, String key) {
    // ASP.NET normally emits camelCase, but some local/dev serializer profiles
    // preserve DTO PascalCase. JSON member names are case-insensitive for these
    // DTOs so either wire representation can be read consistently.
    Object? value;
    var containsKey = false;
    for (final entry in dto.entries) {
      if (entry.key.toLowerCase() == key.toLowerCase()) {
        containsKey = true;
        value = entry.value;
        break;
      }
    }
    // System.Text.Json may omit null DTO members (for example District) from
    // the response. Treat an omitted nullable member the same as JSON null.
    if (!containsKey && null is T) return null as T;
    if (containsKey && value is T) return value;
    final keys = dto.keys.toList()..sort();
    throw GamesPayloadFormatException(
      containsKey
          ? 'Game field "$key" has an unexpected value type.'
          : 'Game response is missing "$key". Fields received: ${keys.join(', ')}.',
    );
  }

  static String _id(Map<String, Object?> dto, String key) {
    final value = _field<String>(dto, key);
    if (!isApiGuid(value)) throw _invalid;
    return value;
  }

  static int _count(Map<String, Object?> dto, String key) {
    final value = _field<int>(dto, key);
    if (value < 0) throw _invalid;
    return value;
  }
}
