import 'package:flutter/foundation.dart';
import 'package:wayhunter_mobile/core/configuration/release_feature_policy.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/network/api_dto.dart';
import 'package:wayhunter_mobile/core/network/session_api.dart';
import 'package:wayhunter_mobile/features/hunter/data/api_hunter_reader.dart';
import 'package:wayhunter_mobile/features/hunter/domain/hunter_draft.dart';
import 'package:wayhunter_mobile/features/hunter/domain/hunter_history.dart';

const _liveHunterDraftMutationsRequested = bool.fromEnvironment(
  'WAYHUNTER_ENABLE_LIVE_HUNTER_DRAFT_MUTATIONS',
);

bool get enableLiveHunterDraftMutations => releaseFeatureEnabled(
  releaseBuild: kReleaseMode,
  requested: _liveHunterDraftMutationsRequested,
);

/// Server adapter for explicitly enabled integrations. The demo editor
/// uses its own session workspace and has no server mutation dependency.
class ApiHunterWriter {
  ApiHunterWriter(this._api, {bool? enabled})
    : enabled = releaseFeatureEnabled(
        releaseBuild: kReleaseMode,
        requested: enabled ?? _liveHunterDraftMutationsRequested,
      );

  final SessionApi _api;
  final bool enabled;
  static const _base = ['api', 'mobile', 'hunter', 'submissions'];
  static const _invalid = ApiException(ApiError.invalidResponse);

  Future<HuntSummary> create(
    HunterDraftInput input, {
    required String idempotencyKey,
  }) async {
    _requireEnabled();
    _validate(input);
    if (!ApiClient.isValidIdempotencyKey(idempotencyKey)) {
      throw const ApiException(ApiError.rejected);
    }
    final response = await _api.request(
      ApiMethod.post,
      _base,
      body: input.toJson(),
      idempotencyKey: idempotencyKey,
      expectedSuccessStatus: 201,
    );
    return _decode(response, expectedStatus: HuntStatus.draft);
  }

  Future<void> update(String id, HunterDraftInput input) async {
    _requireEnabled();
    _validate(input);
    await _api.request(
      ApiMethod.put,
      [..._base, _id(id)],
      body: input.toJson(),
      expectedSuccessStatus: 204,
    );
  }

  Future<void> delete(String id) async {
    _requireEnabled();
    await _api.request(ApiMethod.delete, [
      ..._base,
      _id(id),
    ], expectedSuccessStatus: 204);
  }

  Future<HuntSummary> submitForReview(String id) async {
    _requireEnabled();
    final response = await _api.request(ApiMethod.post, [
      ..._base,
      _id(id),
      'submit',
    ], expectedSuccessStatus: 200);
    return _decode(
      response,
      expectedId: id,
      expectedStatus: HuntStatus.pending,
    );
  }

  void _requireEnabled() {
    if (!enabled) throw const ApiException(ApiError.unavailable);
  }

  static void _validate(HunterDraftInput input) {
    if (!input.isValid(DateTime.now().toUtc())) {
      throw const ApiException(ApiError.rejected);
    }
  }

  static String _id(String id) {
    if (!isApiGuid(id)) throw const ApiException(ApiError.notFound);
    return id;
  }

  static HuntSummary _decode(
    Object? response, {
    String? expectedId,
    required HuntStatus expectedStatus,
  }) {
    if (response case {'submissionId': final String id} when isApiGuid(id)) {
      if (expectedId != null && expectedId.toLowerCase() != id.toLowerCase()) {
        throw _invalid;
      }
      final summary = ApiHunterReader.decodeSubmission(response, id);
      if (summary.status == expectedStatus) return summary;
    }
    throw _invalid;
  }
}
