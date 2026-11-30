import 'package:flutter/material.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/theme/wayhunter_tokens.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_controls.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_page.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_states.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_surface.dart';
import 'package:wayhunter_mobile/features/hunter/data/hunter_preview_drafts.dart';
import 'package:wayhunter_mobile/features/hunter/domain/hunter_draft.dart';
import 'package:wayhunter_mobile/shared/presentation/person2_content.dart';

class AddNewPlaceScreen extends StatefulWidget {
  const AddNewPlaceScreen({
    super.key,
    required this.workspace,
    required this.isCurrent,
    this.draft,
  });

  final HunterPreviewDrafts workspace;
  final bool Function() isCurrent;
  final HunterPreviewDraft? draft;

  @override
  State<AddNewPlaceScreen> createState() => _AddNewPlaceScreenState();
}

class _AddNewPlaceScreenState extends State<AddNewPlaceScreen> {
  final _form = GlobalKey<FormState>();
  late HunterPreviewDraft? _saved = widget.draft;
  late final _initial = widget.draft?.input;
  late final _name = TextEditingController(text: _initial?.placeName);
  late final _description = TextEditingController(text: _initial?.description);
  late final _district = TextEditingController(text: _initial?.claimedDistrict);
  late final _latitude = TextEditingController(
    text: _initial?.latitude.toString(),
  );
  late final _longitude = TextEditingController(
    text: _initial?.longitude.toString(),
  );
  HunterDraftInput? _review;
  ApiException? _error;
  bool _busy = false;
  bool _blocked = false;
  bool _intentConfirmed = false;

  bool get _canAct =>
      mounted &&
      widget.isCurrent() &&
      ModalRoute.of(context)?.isCurrent == true;

  @override
  void dispose() {
    for (final field in [
      _name,
      _description,
      _district,
      _latitude,
      _longitude,
    ]) {
      field.dispose();
    }
    super.dispose();
  }

  void _reviewDetails() {
    if (_review != null ||
        !_canAct ||
        !validatePerson2Draft(_form.currentState!)) {
      return;
    }
    FocusScope.of(context).unfocus();
    final description = _description.text.trim();
    setState(() {
      _review = HunterDraftInput(
        placeName: _name.text.trim(),
        claimedDistrict: _district.text.trim(),
        description: description.isEmpty ? null : description,
        latitude: HunterDraftInput.parseCoordinate(_latitude.text, limit: 90)!,
        longitude: HunterDraftInput.parseCoordinate(
          _longitude.text,
          limit: 180,
        )!,
      );
      if (!_blocked) _error = null;
      _intentConfirmed = false;
    });
  }

  Future<void> _run<T>(
    Future<T> Function() action,
    void Function(T) complete, {
    bool changesDraft = true,
  }) async {
    if (_busy || _blocked || !_canAct) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await action();
      if (_canAct) setState(() => complete(result));
    } on ApiException catch (error) {
      if (_canAct) {
        setState(() {
          _error = error;
          _blocked = switch (error.kind) {
            ApiError.unauthorized ||
            ApiError.forbidden ||
            ApiError.notFound ||
            ApiError.conflict => true,
            ApiError.network ||
            ApiError.timeout ||
            ApiError.server ||
            ApiError.invalidResponse => changesDraft,
            _ => false,
          };
        });
      }
    } finally {
      if (mounted && widget.isCurrent()) setState(() => _busy = false);
    }
  }

  Future<void> _save(HunterDraftInput input) async {
    if (!identical(_review, input) || identical(_saved?.input, input)) return;
    await _run(
      () => widget.workspace.save(input, current: _saved),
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

  Future<void> _previewSubmit(HunterPreviewDraft draft) async {
    if (_intentConfirmed ||
        !identical(_saved, draft) ||
        !identical(_review, draft.input)) {
      return;
    }
    await _run(
      () async {
        final confirmed = await showWayhunterConfirmation(
          context,
          title: 'Preview submission intent?',
          message:
              'This is a demo. Real submissions require verified live video and photo.',
          confirmLabel: 'Confirm intent',
        );
        if (!confirmed || !_canAct) return false;
        await widget.workspace.previewSubmission(draft);
        return true;
      },
      (confirmed) => _intentConfirmed = confirmed,
      changesDraft: false,
    );
  }

  void _edit() => setState(() {
    _review = null;
    if (!_blocked) _error = null;
  });

  String? _requiredText(String? value, String label, int limit) {
    final length = (value ?? '').trim().length;
    if (length == 0) return 'Enter $label.';
    return length <= limit ? null : 'Use at most $limit characters.';
  }

  Person2DraftField _coordinate(
    String label,
    TextEditingController field,
    int limit,
  ) => Person2DraftField(
    label: label,
    hint: '-$limit to $limit',
    keyboardType: const TextInputType.numberWithOptions(
      decimal: true,
      signed: true,
    ),
    controller: field,
    validator: (value) =>
        HunterDraftInput.parseCoordinate(value ?? '', limit: limit) == null
        ? 'Enter a coordinate between -$limit and $limit.'
        : null,
  );

  Widget _formPage() => Form(
    key: _form,
    child: Person2Content(
      children: [
        WayhunterHeader(
          title: _saved == null ? 'Add New Place' : 'Edit demo draft',
          subtitle: 'Demo drafts are available for this session only.',
        ),
        Person2DraftField(
          label: 'Place name',
          hint: 'Enter the name visitors would look for',
          controller: _name,
          validator: (value) => _requiredText(
            value,
            'a place name',
            HunterDraftInput.placeNameLimit,
          ),
        ),
        Person2DraftField(
          label: 'Description',
          hint: 'Optional details about the place',
          maxLines: 4,
          textInputAction: TextInputAction.newline,
          controller: _description,
          keyboardType: TextInputType.multiline,
          validator: (value) =>
              (value ?? '').trim().length <= HunterDraftInput.descriptionLimit
              ? null
              : 'Use at most 2000 characters.',
        ),
        Person2DraftField(
          label: 'Claimed district',
          hint: 'Enter the district you believe the place is in',
          controller: _district,
          validator: (value) => _requiredText(
            value,
            'a district',
            HunterDraftInput.districtLimit,
          ),
        ),
        _coordinate('Latitude', _latitude, 90),
        _coordinate('Longitude', _longitude, 180),
        const Text('Coordinates entered here are location claims.'),
        WayhunterButton.primary(
          label: 'Review place details',
          onPressed: _reviewDetails,
        ),
      ],
    ),
  );

  Widget _reviewPage(HunterDraftInput input) {
    final saved = _saved;
    final isSaved = saved != null && identical(saved.input, input);
    return Person2Content(
      children: [
        const WayhunterHeader(
          title: 'Review place details',
          subtitle: 'Demo preview for this session.',
        ),
        WayhunterSurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: WayhunterLayout.small,
            children: [
              Text(
                input.placeName,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              if (input.description case final description?) Text(description),
              Text('Claimed district ${input.claimedDistrict}'),
              Text('Latitude ${input.latitude}'),
              Text('Longitude ${input.longitude}'),
            ],
          ),
        ),
        const WayhunterSurfaceCard(
          child: Text(
            'Verified location, guided 360° video and a live photo are required for a real submission. Evidence verification is unavailable.',
          ),
        ),
        if (_error case final error?)
          Semantics(liveRegion: true, child: Text(_errorMessage(error))),
        if (_busy) const WayhunterLoadingView(label: 'Updating demo draft'),
        if (isSaved)
          const WayhunterStatusIndicator(
            label: 'Demo draft saved for this session',
          )
        else
          WayhunterButton.primary(
            label: 'Save demo draft',
            onPressed: _busy || _blocked ? null : () => _save(input),
          ),
        if (_intentConfirmed)
          const Text(
            'Submission preview complete. The demo draft is still editable.',
          )
        else if (isSaved)
          WayhunterButton.primary(
            label: 'Preview submission',
            onPressed: _busy || _blocked ? null : () => _previewSubmit(saved),
          ),
        WayhunterButton.secondary(
          label: 'Edit draft',
          onPressed: _busy ? null : _edit,
        ),
        WayhunterButton.secondary(
          label: 'Discard draft',
          onPressed: _busy || _blocked ? null : _discard,
        ),
      ],
    );
  }

  String _errorMessage(ApiException error) => switch (error.kind) {
    ApiError.unauthorized => 'Your session ended. Sign in again.',
    ApiError.forbidden => 'Your account cannot change this draft.',
    ApiError.notFound =>
      'This demo draft is unavailable. Open Demo drafts again.',
    ApiError.conflict =>
      'This draft changed. Open Demo drafts again before editing.',
    ApiError.rejected => 'Check the place details and try again.',
    _ when _blocked =>
      'The change could not be confirmed. Check Demo drafts before trying again.',
    _ => 'The preview is unavailable. Try again.',
  };

  @override
  Widget build(BuildContext context) => PopScope<void>(
    canPop: !_busy && _review == null,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && !_busy && _review != null) _edit();
    },
    child: switch (_review) {
      final input? => KeyedSubtree(
        key: const ValueKey('review'),
        child: _reviewPage(input),
      ),
      null => _formPage(),
    },
  );
}
