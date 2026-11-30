import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/features/games/domain/game_draft.dart';

class GamePreviewDraft {
  const GamePreviewDraft._(this.id, this.input);

  final Object id;
  final GameDraftInput input;
}

/// Holds local drafts for one account session.
class GamePreviewDrafts {
  final _drafts = <Object, GamePreviewDraft>{};

  List<GamePreviewDraft> get drafts =>
      List.unmodifiable(_drafts.values.toList().reversed);

  GamePreviewDraft? find(Object id) => _drafts[id];

  Future<GamePreviewDraft> save(
    GameDraftInput input, {
    GamePreviewDraft? current,
  }) async {
    if (!input.isValid) throw const ApiException(ApiError.rejected);
    if (current != null) _requireCurrent(current);
    final id = current?.id ?? Object();
    return _drafts[id] = GamePreviewDraft._(id, input);
  }

  Future<void> discard(GamePreviewDraft draft) async {
    _requireCurrent(draft);
    _drafts.remove(draft.id);
  }

  void _requireCurrent(GamePreviewDraft draft) {
    final current = _drafts[draft.id];
    if (current == null) throw const ApiException(ApiError.notFound);
    if (!identical(current, draft)) throw const ApiException(ApiError.conflict);
  }
}
