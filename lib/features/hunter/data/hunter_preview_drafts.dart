import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/features/hunter/domain/hunter_draft.dart';

class HunterPreviewDraft {
  const HunterPreviewDraft._(this.id, this.input);

  final Object id;
  final HunterDraftInput input;
}

/// In-memory workspace for one app/account session. Keys are never server IDs.
class HunterPreviewDrafts {
  final _drafts = <Object, HunterPreviewDraft>{};

  List<HunterPreviewDraft> get drafts =>
      List.unmodifiable(_drafts.values.toList().reversed);

  HunterPreviewDraft? find(Object id) => _drafts[id];

  Future<HunterPreviewDraft> save(
    HunterDraftInput input, {
    HunterPreviewDraft? current,
  }) async {
    if (!input.isValid(DateTime.now().toUtc())) {
      throw const ApiException(ApiError.rejected);
    }
    if (current != null) _requireCurrent(current);
    final id = current?.id ?? Object();
    return _drafts[id] = HunterPreviewDraft._(id, input);
  }

  Future<void> discard(HunterPreviewDraft draft) async {
    _requireCurrent(draft);
    _drafts.remove(draft.id);
  }

  Future<void> previewSubmission(HunterPreviewDraft draft) async {
    _requireCurrent(draft);
  }

  void _requireCurrent(HunterPreviewDraft draft) {
    if (!_drafts.containsKey(draft.id)) {
      throw const ApiException(ApiError.notFound);
    }
    if (!identical(_drafts[draft.id], draft)) {
      throw const ApiException(ApiError.conflict);
    }
  }
}
