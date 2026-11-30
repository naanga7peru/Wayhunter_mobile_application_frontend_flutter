import 'package:flutter/material.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/theme/wayhunter_tokens.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_controls.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_page.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_states.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_surface.dart';
import 'package:wayhunter_mobile/features/games/data/game_preview_drafts.dart';
import 'package:wayhunter_mobile/features/games/domain/game_draft.dart';
import 'package:wayhunter_mobile/features/games/presentation/game_navigation.dart';
import 'package:wayhunter_mobile/shared/presentation/person2_content.dart';

enum _CreatorStep { details, stages, review }

class _StageInput {
  _StageInput([this.hint = '']);

  String hint;
}

class CreateGameScreen extends StatefulWidget {
  const CreateGameScreen({
    super.key,
    required this.workspace,
    required this.isCurrent,
    this.draft,
  });

  final GamePreviewDrafts workspace;
  final bool Function() isCurrent;
  final GamePreviewDraft? draft;

  @override
  State<CreateGameScreen> createState() => _CreateGameScreenState();
}

class _CreateGameScreenState extends State<CreateGameScreen> {
  final _form = GlobalKey<FormState>();
  late GamePreviewDraft? _saved = widget.draft;
  late final _initial = widget.draft?.input;
  late final _title = TextEditingController(text: _initial?.title);
  late final _description = TextEditingController(text: _initial?.description);
  late final _duration = TextEditingController(
    text: _initial?.durationMinutes.toString(),
  );
  late final _stages = [
    if (_initial case final initial?)
      for (final stage in initial.stages) _StageInput(stage.textHint ?? '')
    else
      _StageInput(),
  ];

  _CreatorStep _step = _CreatorStep.details;
  GameDraftInput? _reviewed;
  ApiException? _error;
  bool _busy = false;
  bool _blocked = false;

  bool get _canAct =>
      mounted &&
      widget.isCurrent() &&
      ModalRoute.of(context)?.isCurrent == true;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _duration.dispose();
    super.dispose();
  }

  void _openStages() {
    if (_step == _CreatorStep.details &&
        _canAct &&
        validatePerson2Draft(_form.currentState!)) {
      _show(_CreatorStep.stages);
    }
  }

  void _review() {
    if (_step != _CreatorStep.stages ||
        !_canAct ||
        !validatePerson2Draft(_form.currentState!)) {
      return;
    }
    final description = _description.text.trim();
    final snapshot = GameDraftInput(
      title: _title.text.trim(),
      description: description.isEmpty ? null : description,
      durationMinutes: GameDraftInput.parseDuration(_duration.text)!,
      stages: [
        for (final (index, stage) in _stages.indexed)
          GameDraftStage(index + 1, textHint: stage.hint.trim()),
      ],
    );
    FocusScope.of(context).unfocus();
    setState(() {
      _reviewed = snapshot;
      _step = _CreatorStep.review;
      if (!_blocked) _error = null;
    });
  }

  void _show(_CreatorStep step) {
    FocusScope.of(context).unfocus();
    setState(() => _step = step);
  }

  void _moveStage(int from, int to) {
    FocusScope.of(context).unfocus();
    setState(() => _stages.insert(to, _stages.removeAt(from)));
  }

  Future<void> _run<T>(
    Future<T> Function() action,
    void Function(T) onSuccess,
  ) async {
    if (_busy || _blocked || !_canAct) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await action();
      if (_canAct) setState(() => onSuccess(result));
    } on ApiException catch (error) {
      if (_canAct) {
        setState(() {
          _error = error;
          _blocked = switch (error.kind) {
            ApiError.rejected || ApiError.unavailable => false,
            _ => true,
          };
        });
      }
    } finally {
      if (mounted && widget.isCurrent()) setState(() => _busy = false);
    }
  }

  Future<void> _save(GameDraftInput data) async {
    if (_step != _CreatorStep.review ||
        !identical(_reviewed, data) ||
        identical(_saved?.input, data)) {
      return;
    }
    await _run(
      () => widget.workspace.save(data, current: _saved),
      (draft) => _saved = draft,
    );
  }

  Future<void> _discard() => _run(
    () async {
      final confirmed = await showWayhunterConfirmation(
        context,
        title: 'Discard demo draft?',
        message: 'This removes the draft from this session.',
        confirmLabel: 'Discard draft',
        destructive: true,
      );
      if (!confirmed || !_canAct) return false;
      if (_saved case final saved?) await widget.workspace.discard(saved);
      return true;
    },
    (discarded) {
      if (discarded) Navigator.of(context).pop();
    },
  );

  Widget _detailsPage() => Form(
    key: _form,
    child: GameContent(
      children: [
        WayhunterHeader(
          title: _saved == null ? 'Create Game' : 'Edit demo game draft',
          subtitle: 'Demo drafts are available for this session only.',
        ),
        Person2DraftField(
          label: 'Game title',
          hint: 'Give players a short, memorable title',
          controller: _title,
          validator: (value) => _validateText(
            value,
            GameDraftInput.titleLimit,
            requiredMessage: 'Enter a game title.',
          ),
        ),
        Person2DraftField(
          label: 'Description',
          hint: 'Optional details about the challenge',
          maxLines: 5,
          textInputAction: TextInputAction.newline,
          keyboardType: TextInputType.multiline,
          controller: _description,
          validator: (value) =>
              _validateText(value, GameDraftInput.descriptionLimit),
        ),
        Person2DraftField(
          label: 'Play duration (minutes)',
          hint: 'For example, 30',
          textInputAction: TextInputAction.done,
          keyboardType: TextInputType.number,
          controller: _duration,
          validator: (value) {
            final text = (value ?? '').trim();
            if (GameDraftInput.parseDuration(text) != null) return null;
            final integer = int.tryParse(text);
            return integer != null && integer > GameDraftInput.maxInt32
                ? 'Use at most 2147483647 minutes.'
                : 'Enter a positive whole number of minutes.';
          },
        ),
        const WayhunterUnavailableView(
          title: 'Cover image unavailable',
          message: 'The game draft service has no cover image field.',
        ),
        WayhunterButton.primary(
          label: 'Stages and Hints',
          onPressed: _openStages,
        ),
      ],
    ),
  );

  Widget _stagesPage() => Form(
    key: _form,
    child: GameContent(
      children: [
        const WayhunterHeader(
          title: 'Stages and Hints',
          subtitle:
              'Add a text clue for each stage in the order players will see it.',
        ),
        for (final (index, stage) in _stages.indexed)
          _StageEditor(
            key: ObjectKey(stage),
            stage: stage,
            number: index + 1,
            onMoveUp: index > 0 ? () => _moveStage(index, index - 1) : null,
            onMoveDown: index < _stages.length - 1
                ? () => _moveStage(index, index + 1)
                : null,
            onRemove: _stages.length > 1
                ? () => setState(() => _stages.removeAt(index))
                : null,
          ),
        const WayhunterUnavailableView(
          title: 'Clue images unavailable',
          message: 'Creator gallery clues require verified media references.',
        ),
        WayhunterButton.secondary(
          label: 'Add stage',
          onPressed: () => setState(() => _stages.add(_StageInput())),
        ),
        WayhunterButton.primary(label: 'Review Game', onPressed: _review),
      ],
    ),
  );

  Widget _reviewPage(GameDraftInput draft) => GameContent(
    children: [
      const WayhunterHeader(
        title: 'Review Game',
        subtitle:
            'Demo draft for this session. Check the details and clue order.',
      ),
      WayhunterSurfaceCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: WayhunterLayout.small,
          children: [
            Text(draft.title, style: Theme.of(context).textTheme.titleLarge),
            if (draft.description case final description?) Text(description),
            Text('Play duration ${draft.durationMinutes} minutes'),
          ],
        ),
      ),
      for (final stage in draft.stages)
        WayhunterSurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: WayhunterLayout.small,
            children: [
              Text(
                'Stage ${stage.stepNumber}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Text(stage.textHint!),
            ],
          ),
        ),
      if (_error case final error?)
        Semantics(liveRegion: true, child: Text(_draftError(error))),
      if (_busy) const WayhunterLoadingView(label: 'Updating demo game draft'),
      if (identical(_saved?.input, draft))
        const WayhunterStatusIndicator(
          label: 'Demo game draft saved for this session',
        )
      else
        WayhunterButton.primary(
          label: 'Save demo draft',
          onPressed: _busy || _blocked ? null : () => _save(draft),
        ),
      WayhunterButton.secondary(
        label: 'Edit game details',
        onPressed: _busy ? null : () => _show(_CreatorStep.details),
      ),
      WayhunterButton.secondary(
        label: 'Edit stages and hints',
        onPressed: _busy ? null : () => _show(_CreatorStep.stages),
      ),
      WayhunterButton.secondary(
        label: 'Discard demo draft',
        onPressed: _busy || _blocked ? null : _discard,
      ),
      const WayhunterUnavailableView(
        title: 'Admin submission unavailable in the demo',
      ),
      const WayhunterButton.primary(
        label: 'Submit for Admin review',
        onPressed: null,
      ),
    ],
  );

  String _draftError(ApiException error) => switch (error.kind) {
    ApiError.unauthorized => 'Your session ended. Sign in again.',
    ApiError.forbidden => 'Your account cannot change this draft.',
    ApiError.notFound =>
      'This demo draft is unavailable. Open Demo drafts again.',
    ApiError.conflict =>
      'This draft changed. Open Demo drafts again before editing.',
    ApiError.rejected =>
      'Check the game details and clues before trying again.',
    ApiError.unavailable => 'The draft workspace is unavailable. Try again.',
    _ =>
      'The change could not be confirmed. Check Demo drafts before trying again.',
  };

  @override
  Widget build(BuildContext context) => PopScope<void>(
    canPop: !_busy && _step == _CreatorStep.details,
    onPopInvokedWithResult: (didPop, _) {
      if (didPop || _busy) return;
      switch (_step) {
        case _CreatorStep.details:
          break;
        case _CreatorStep.stages:
          _show(_CreatorStep.details);
        case _CreatorStep.review:
          _show(_CreatorStep.stages);
      }
    },
    child: KeyedSubtree(
      key: ValueKey(_step),
      child: switch (_step) {
        _CreatorStep.details => _detailsPage(),
        _CreatorStep.stages => _stagesPage(),
        _CreatorStep.review => _reviewPage(_reviewed!),
      },
    ),
  );
}

class _StageEditor extends StatefulWidget {
  const _StageEditor({
    super.key,
    required this.stage,
    required this.number,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onRemove,
  });

  final _StageInput stage;
  final int number;
  final VoidCallback? onMoveUp;
  final VoidCallback? onMoveDown;
  final VoidCallback? onRemove;

  @override
  State<_StageEditor> createState() => _StageEditorState();
}

class _StageEditorState extends State<_StageEditor> {
  late final _hint = TextEditingController(text: widget.stage.hint);

  @override
  void dispose() {
    _hint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => WayhunterSurfaceCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Stage ${widget.number}',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        Wrap(
          children: [
            IconButton(
              tooltip: 'Move stage ${widget.number} up',
              onPressed: widget.onMoveUp,
              icon: const Icon(Icons.arrow_upward),
            ),
            IconButton(
              tooltip: 'Move stage ${widget.number} down',
              onPressed: widget.onMoveDown,
              icon: const Icon(Icons.arrow_downward),
            ),
            IconButton(
              tooltip: 'Remove stage ${widget.number}',
              onPressed: widget.onRemove,
              icon: const Icon(Icons.delete_outline),
            ),
          ],
        ),
        Person2DraftField(
          label: 'Stage ${widget.number} hint',
          hint: 'Give players a clue for this stage',
          maxLines: 4,
          textInputAction: TextInputAction.newline,
          controller: _hint,
          keyboardType: TextInputType.multiline,
          onChanged: (value) => widget.stage.hint = value,
          validator: (value) => _validateText(
            value,
            GameDraftStage.textLimit,
            requiredMessage: 'Enter a hint for this stage.',
          ),
        ),
      ],
    ),
  );
}

String? _validateText(String? value, int max, {String? requiredMessage}) {
  final length = (value ?? '').trim().length;
  if (length == 0) return requiredMessage;
  return length > max ? 'Use at most $max characters.' : null;
}
