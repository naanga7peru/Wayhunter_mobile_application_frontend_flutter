import 'dart:math';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:wayhunter_mobile/features/hunter/presentation/hunter_live_camera_screen.dart';
import 'package:wayhunter_mobile/features/auth/presentation/auth_visuals.dart';
import 'package:wayhunter_mobile/app/router/app_routes.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/features/games/data/api_game_drafts.dart';
import 'package:wayhunter_mobile/features/games/data/game_preview_drafts.dart';
import 'package:wayhunter_mobile/features/games/domain/game_draft.dart';
import 'package:wayhunter_mobile/features/games/presentation/game_location_picker.dart';
import 'package:wayhunter_mobile/shared/presentation/person2_content.dart';

const _creatorNavy = Color(0xFF102343);
const _creatorBlue = Color(0xFF06469C);
const _creatorSapphire = Color(0xFF438CD5);
const _creatorGold = Color(0xFFB8860B);

const _creatorRadius = BorderRadius.only(
  topLeft: Radius.circular(9),
  topRight: Radius.circular(28),
  bottomLeft: Radius.circular(28),
  bottomRight: Radius.circular(9),
);

bool _creatorMotion(BuildContext context) =>
    !const bool.fromEnvironment('WAYHUNTER_STATIC_DECORATIONS') &&
    !MediaQuery.of(context).disableAnimations;

const _sriLankanDistricts = <String>[
  'Ampara',
  'Anuradhapura',
  'Badulla',
  'Batticaloa',
  'Colombo',
  'Galle',
  'Gampaha',
  'Hambantota',
  'Jaffna',
  'Kalutara',
  'Kandy',
  'Kegalle',
  'Kilinochchi',
  'Kurunegala',
  'Mannar',
  'Matale',
  'Matara',
  'Monaragala',
  'Mullaitivu',
  'Nuwara Eliya',
  'Polonnaruwa',
  'Puttalam',
  'Ratnapura',
  'Trincomalee',
  'Vavuniya',
];

ThemeData _creatorTheme(ThemeData parent) {
  const border = OutlineInputBorder(
    borderRadius: BorderRadius.all(Radius.circular(14)),
    borderSide: BorderSide(color: Color(0xFFBDD5EF)),
  );

  return parent.copyWith(
    colorScheme: parent.colorScheme.copyWith(
      primary: _creatorBlue,
      secondary: _creatorGold,
      surface: Colors.white,
      onSurface: _creatorNavy,
    ),
    scaffoldBackgroundColor: Colors.transparent,
    textTheme: parent.textTheme.apply(
      bodyColor: _creatorNavy,
      displayColor: _creatorNavy,
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: EdgeInsets.symmetric(horizontal: 15, vertical: 15),
      labelStyle: TextStyle(color: _creatorBlue, fontWeight: FontWeight.w600),
      hintStyle: TextStyle(color: Color(0xFF70839B), fontSize: 13),
      border: border,
      enabledBorder: border,
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(14)),
        borderSide: BorderSide(color: _creatorSapphire, width: 1.8),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(14)),
        borderSide: BorderSide(color: Color(0xFFB42318)),
      ),
    ),
  );
}

class _StageInput {
  String hint = '';
}

class CreateGameScreen extends StatefulWidget {
  const CreateGameScreen({
    super.key,
    this.gameDrafts,
    required this.isCurrent,
    this.workspace,
  });

  final ApiGameDrafts? gameDrafts;
  final bool Function() isCurrent;
  @Deprecated('Creator drafts are submitted directly to the backend.')
  final GamePreviewDrafts? workspace;

  @override
  State<CreateGameScreen> createState() => _CreateGameScreenState();
}

class _CreateGameScreenState extends State<CreateGameScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion;

  // Keep submission locked until both clues and hunt coordinates have
  // server-side persistence and verification contracts.
  String? _pictureReservationId;
  String? _uploadedMediaId;
  bool _pictureNeedsUpload = false;

  String? _savedPhotoId(int stepNumber) {
    final draft = _serverDraft;
    if (draft == null) return null;

    for (final stage in draft.stages) {
      if (stage.stepNumber == stepNumber) {
        return stage.photoMediaId;
      }
    }
    return null;
  }

  bool get _requiredCluesReady =>
      widget.gameDrafts?.mutationsEnabled == true &&
      !_choosingPicture &&
      !_pictureNeedsUpload &&
      _serverDraft != null &&
      _huntLocation != null &&
      _savedLocation == _huntLocation &&
      (_savedPhotoId(1)?.isNotEmpty ?? false);
  GameLocation? _huntLocation;
  GameLocation? _savedLocation;
  Uint8List? _pictureBytes;
  bool _choosingPicture = false;
  String? _pictureSelectionError;

  Future<void> _selectHuntLocation() async {
    final selected = await Navigator.of(context).push<GameLocation>(
      MaterialPageRoute(
        builder: (_) => GameLocationPicker(initial: _huntLocation),
      ),
    );
    if (mounted && selected != null && widget.isCurrent()) {
      setState(() => _huntLocation = selected);
    }
  }

  @override
  void initState() {
    super.initState();
    _motion = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (_creatorMotion(context)) {
      if (!_motion.isAnimating) {
        _motion.repeat();
      }
    } else {
      _motion.stop();
      _motion.value = 0;
    }
  }

  Widget _entrance(Widget child, int milliseconds) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: _creatorMotion(context)
          ? Duration(milliseconds: milliseconds)
          : Duration.zero,
      curve: Curves.easeOutCubic,
      builder: (context, value, content) {
        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, 12 * (1 - value)),
            child: content,
          ),
        );
      },
      child: child,
    );
  }

  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _stages = [_StageInput()];
  final _idempotencyKey = _newIdempotencyKey();
  String? _district;

  ApiException? _error;
  ServerGameDraft? _serverDraft;
  GameReviewReceipt? _receipt;
  bool _busy = false;

  Future<void> _saveLocation() async {
    if (_busy || !_canAct || _huntLocation == null) return;
    if (widget.gameDrafts == null) {
      setState(() => _error = const ApiException(ApiError.unavailable));
      return;
    }
    if (!_form.currentState!.validate()) return;
    final location = _huntLocation!;
    final description = _description.text.trim();
    final input = GameDraftInput(
      title: _title.text.trim(),
      description: description.isEmpty ? null : description,
      district: _district!,
      durationMinutes: 43200,
      latitude: location.latitude,
      longitude: location.longitude,
      stages: [
        for (final (index, stage) in _stages.indexed)
          GameDraftStage(
            index + 1,
            textHint: stage.hint.trim(),
            photoMediaId: _savedPhotoId(index + 1),
          ),
      ],
    );
    if (!input.isValid) {
      setState(() => _error = const ApiException(ApiError.rejected));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final api = widget.gameDrafts!;
      final old = _serverDraft;
      final draft = old == null
          ? await api.create(input, idempotencyKey: _idempotencyKey)
          : await api.update(old.id, input, revision: old.revision);
      if (!_canAct) return;
      setState(() {
        _serverDraft = draft;
        _savedLocation = draft.latitude != null && draft.longitude != null
            ? (latitude: draft.latitude!, longitude: draft.longitude!)
            : null;
        if (_savedLocation != location) {
          _error = const ApiException(ApiError.invalidResponse);
        }
      });
    } on ApiException catch (error) {
      if (_canAct) setState(() => _error = error);
    } finally {
      if (mounted && widget.isCurrent()) setState(() => _busy = false);
    }
  }

  Future<void> _recoverDraft() async {
    if (_busy || !_canAct || widget.gameDrafts == null) return;
    final controller = TextEditingController();
    final id = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Open saved draft'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(labelText: 'Draft reference'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('Open'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (id == null || id.isEmpty || !_canAct) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final draft = await widget.gameDrafts!.read(id);
      if (!_canAct) return;
      setState(() {
        _serverDraft = draft;
        _title.text = draft.title ?? '';
        _description.text = draft.description ?? '';
        _district = draft.district;
        _stages.clear();
        _stages.addAll(
          draft.stages.map(
            (stage) => _StageInput()..hint = stage.textHint ?? '',
          ),
        );
        if (_stages.isEmpty) _stages.add(_StageInput());
        _huntLocation = draft.latitude != null && draft.longitude != null
            ? (latitude: draft.latitude!, longitude: draft.longitude!)
            : null;
        _savedLocation = _huntLocation;
        _pictureBytes = null;
        _pictureReservationId = null;
        _uploadedMediaId = null;
        _pictureNeedsUpload = false;
        _pictureSelectionError = null;
      });
    } on ApiException catch (error) {
      if (_canAct) setState(() => _error = error);
    } finally {
      if (mounted && widget.isCurrent()) setState(() => _busy = false);
    }
  }

  bool get _canAct =>
      mounted &&
      widget.isCurrent() &&
      ModalRoute.of(context)?.isCurrent == true;

  @override
  void dispose() {
    _motion.dispose();
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_canAct || _receipt != null) return;
    if (!_requiredCluesReady) return;
    if (widget.gameDrafts == null) {
      setState(() => _error = const ApiException(ApiError.unavailable));
      return;
    }
    if (!_form.currentState!.validate()) return;

    final description = _description.text.trim();
    final input = GameDraftInput(
      title: _title.text.trim(),
      description: description.isEmpty ? null : description,
      district: _district!,
      latitude: _huntLocation?.latitude,
      longitude: _huntLocation?.longitude,
      // Backend DTO currently requires duration; creator does not enter it.
      // Backend still requires this field; attempt duration is one month.
      durationMinutes: 43200,
      stages: [
        for (final (index, stage) in _stages.indexed)
          GameDraftStage(
            index + 1,
            textHint: stage.hint.trim(),
            photoMediaId: _savedPhotoId(index + 1),
          ),
      ],
    );

    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final repository = widget.gameDrafts!;
      var draft = _serverDraft;
      if (draft == null) {
        draft = await repository.create(input, idempotencyKey: _idempotencyKey);
        _serverDraft = draft;
      } else {
        draft = await repository.update(
          draft.id,
          input,
          revision: draft.revision,
        );
        _serverDraft = draft;
      }
      final receipt = await repository.submitForReview(
        draft.id,
        revision: draft.revision,
      );
      if (_canAct) setState(() => _receipt = receipt);
    } on ApiException catch (error) {
      if (_canAct) setState(() => _error = error);
    } finally {
      if (mounted && widget.isCurrent()) setState(() => _busy = false);
    }
  }

  Widget _header() {
    return Column(
      children: [
        SizedBox(
          height: 115,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 54),
                  child: Image.asset(
                    'assets/images/branding/wayhunter_logo.png',
                    width: 150,
                    height: 115,
                    fit: BoxFit.contain,
                    semanticLabel: 'WAYHUNTER',
                  ),
                ),
              ),
              Positioned(
                left: 0,
                child: IconButton(
                  tooltip: 'Back',
                  onPressed: _busy
                      ? null
                      : () => Navigator.of(context).maybePop(),
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: _creatorBlue,
                    fixedSize: const Size(46, 46),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: const BorderSide(color: _creatorSapphire),
                    ),
                  ),
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
              ),
            ],
          ),
        ),
        const Text(
          'REAL WORLD. REAL ADVENTURES.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 10,
            letterSpacing: 1.6,
            fontWeight: FontWeight.w800,
            color: _creatorGold,
          ),
        ),
        const SizedBox(height: 22),
      ],
    );
  }

  Widget _heading(IconData icon, String title, String subtitle) {
    return Row(
      children: [
        Container(
          width: 45,
          height: 45,
          decoration: BoxDecoration(
            color: const Color(0xFFEAF3FF),
            borderRadius: BorderRadius.circular(13),
          ),
          child: Icon(icon, size: 24, color: _creatorBlue),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: _creatorNavy,
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: const TextStyle(
                  color: Color(0xFF526B88),
                  fontSize: 12,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _card({
    required IconData icon,
    required String title,
    required String subtitle,
    required List<Widget> children,
  }) {
    return CustomPaint(
      foregroundPainter: _CreatorEnergyBorder(
        animation: _motion,
        radius: _creatorRadius,
        width: 1.2,
      ),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: _creatorRadius,
          boxShadow: [
            BoxShadow(
              color: Color(0x2006469C),
              blurRadius: 16,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _heading(icon, title, subtitle),
            const SizedBox(height: 18),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _informationCard() {
    return _card(
      icon: Icons.sports_esports_outlined,
      title: 'Game information',
      subtitle: 'Give your adventure an identity',
      children: [
        Person2DraftField(
          label: 'Game title',
          hint: 'Enter your adventure title',
          controller: _title,
          validator: (value) => _validateText(
            value,
            GameDraftInput.titleLimit,
            requiredMessage: 'Enter a game title.',
          ),
        ),
        const SizedBox(height: 14),
        Person2DraftField(
          label: 'Description',
          hint: 'Describe your adventure...',
          maxLines: 4,
          textInputAction: TextInputAction.newline,
          keyboardType: TextInputType.multiline,
          controller: _description,
          validator: (value) => _validateText(
            value,
            GameDraftInput.descriptionLimit,
            requiredMessage: 'Enter a game description.',
          ),
        ),
        const SizedBox(height: 14),
        DropdownButtonFormField<String>(
          initialValue: _district,
          isExpanded: true,
          dropdownColor: Colors.white,
          decoration: const InputDecoration(
            labelText: 'District',
            hintText: 'Choose one of 25 districts',
            prefixIcon: Icon(Icons.location_on_outlined, color: _creatorBlue),
          ),
          items: [
            for (final district in _sriLankanDistricts)
              DropdownMenuItem(value: district, child: Text(district)),
          ],
          onChanged: _busy
              ? null
              : (value) => setState(() => _district = value),
          validator: (value) =>
              value == null ? 'Choose the game district.' : null,
        ),
      ],
    );
  }

  Widget _locationCard() {
    return _card(
      icon: Icons.my_location_rounded,
      title: 'Hunt location',
      subtitle: 'Choose your real-world destination',
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(15),
          child: Container(
            height: 145,
            decoration: BoxDecoration(
              color: const Color(0xFFEDF6FF),
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: const Color(0xFFB4D3F0)),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(
                  child: IgnorePointer(
                    child: RepaintBoundary(
                      child: CustomPaint(painter: _CreatorMapPainter(_motion)),
                    ),
                  ),
                ),
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.my_location_rounded,
                      size: 30,
                      color: _creatorBlue,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      _huntLocation == null
                          ? 'Select location on map'
                          : '${_huntLocation!.latitude.toStringAsFixed(6)}, ${_huntLocation!.longitude.toStringAsFixed(6)}',
                      style: TextStyle(
                        color: _creatorBlue,
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      _savedLocation != null && _savedLocation == _huntLocation
                          ? 'Location saved'
                          : 'Selected location is stored in this form only.',
                      style: const TextStyle(
                        color: Color(0xFF526B88),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: _busy ? null : _selectHuntLocation,
          icon: const Icon(Icons.map_outlined),
          label: Text(
            _huntLocation == null
                ? 'Select location on map'
                : 'Change location',
          ),
        ),
        OutlinedButton(
          onPressed: _busy || _huntLocation == null ? null : _saveLocation,
          child: const Text('Save location to draft'),
        ),
        OutlinedButton(
          onPressed: _busy ? null : _recoverDraft,
          child: const Text('Open saved draft'),
        ),
        if (_serverDraft != null)
          SelectableText('Draft reference: ${_serverDraft!.id}'),
        const Text(
          'Choose a safe, publicly accessible location.',
          style: TextStyle(color: Color(0xFF526B88), fontSize: 12, height: 1.5),
        ),
      ],
    );
  }

  Future<void> _uploadPicture() async {
    if (_busy || !_canAct || !_pictureNeedsUpload) return;

    final bytes = _pictureBytes;
    final api = widget.gameDrafts;
    final draft = _serverDraft;

    if (bytes == null || api == null) return;

    if (draft == null ||
        _huntLocation == null ||
        _savedLocation != _huntLocation) {
      setState(() {
        _pictureSelectionError =
            'Save your hunt location and draft before uploading.';
      });
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
      _pictureSelectionError = null;
    });

    try {
      if (_uploadedMediaId == null) {
        final reservation =
            _pictureReservationId ??
            await api.reserveCreatorPicture(draft.id, 1);

        if (!_canAct) return;

        _pictureReservationId = reservation;

        final mediaId = await api.uploadCreatorPicture(
          draft.id,
          1,
          reservation,
          bytes,
        );

        if (!_canAct) return;

        _uploadedMediaId = mediaId;
      }

      final mediaId = _uploadedMediaId!;

      final latest = await api.read(draft.id);

      if (!_canAct) return;

      if (latest.title == null ||
          latest.district == null ||
          latest.durationMinutes == null ||
          latest.latitude == null ||
          latest.longitude == null ||
          !latest.stages.any((stage) => stage.stepNumber == 1)) {
        throw const ApiException(ApiError.invalidResponse);
      }

      final input = GameDraftInput(
        title: latest.title!,
        description: latest.description,
        district: latest.district!,
        durationMinutes: latest.durationMinutes!,
        latitude: latest.latitude,
        longitude: latest.longitude,
        stages: [
          for (final stage in latest.stages)
            GameDraftStage(
              stage.stepNumber,
              textHint: stage.textHint,
              photoMediaId: stage.stepNumber == 1
                  ? mediaId
                  : stage.photoMediaId,
            ),
        ],
      );

      if (!input.isValid) {
        throw const ApiException(ApiError.rejected);
      }

      final updated = await api.update(
        latest.id,
        input,
        revision: latest.revision,
      );

      if (!_canAct) return;

      final confirmed = updated.stages.any(
        (stage) =>
            stage.stepNumber == 1 &&
            stage.photoMediaId?.toLowerCase() == mediaId.toLowerCase(),
      );

      if (!confirmed) {
        throw const ApiException(ApiError.invalidResponse);
      }

      setState(() {
        _serverDraft = updated;
        _savedLocation = updated.latitude != null && updated.longitude != null
            ? (latitude: updated.latitude!, longitude: updated.longitude!)
            : null;
        _pictureNeedsUpload = false;
        _pictureSelectionError = null;
        _pictureReservationId = null;
        _uploadedMediaId = null;
      });
    } on ApiException catch (error) {
      if (_canAct) {
        setState(() {
          _pictureSelectionError =
              'Picture upload or save failed (${error.kind.name}). Retry upload.';
        });
      }
    } on Exception {
      if (_canAct) {
        setState(() {
          _pictureSelectionError = 'Picture upload failed. Please retry.';
        });
      }
    } finally {
      if (mounted && widget.isCurrent()) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _selectPicture() async {
    if (_busy || _choosingPicture || !_canAct) return;

    setState(() {
      _choosingPicture = true;
      _pictureSelectionError = null;
    });
    try {
      final selected = await Navigator.of(context).push<String>(
        MaterialPageRoute(
          builder: (_) => const HunterLiveCameraScreen(
            videoMode: false,
            screenLabel: 'GAME CREATOR',
          ),
        ),
      );
      if (selected == null) return;

      final bytes = await File(selected).readAsBytes();
      if (bytes.isEmpty) {
        if (mounted && widget.isCurrent()) {
          setState(() {
            _pictureSelectionError =
                'The captured picture is empty. Capture it again.';
          });
        }
        return;
      }
      if (mounted && widget.isCurrent()) {
        setState(() {
          _pictureBytes = bytes;
          _pictureSelectionError = null;
          _pictureReservationId = null;
          _uploadedMediaId = null;
          _pictureNeedsUpload = true;
        });
      }
    } on Exception {
      if (mounted && widget.isCurrent()) {
        setState(() {
          _pictureSelectionError =
              'The picture could not be captured. Check camera permission and retry.';
        });
      }
    } finally {
      if (mounted && widget.isCurrent()) {
        setState(() => _choosingPicture = false);
      }
    }

    if (_canAct && _pictureNeedsUpload) {
      await _uploadPicture();
    }
  }

  Widget _pictureClueCard() {
    final picture = _pictureBytes;
    return CustomPaint(
      foregroundPainter: _CreatorEnergyBorder(
        animation: _motion,
        radius: BorderRadius.circular(14),
        width: 1.2,
      ),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFFF4F9FF),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.add_a_photo_outlined, color: _creatorBlue),
                const SizedBox(width: 9),
                const Expanded(
                  child: Text(
                    'Picture clue *',
                    style: TextStyle(
                      color: _creatorNavy,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (picture != null)
                  IconButton(
                    tooltip: 'Replace picture clue',
                    onPressed: _busy || _choosingPicture
                        ? null
                        : _selectPicture,
                    icon: const Icon(Icons.refresh_rounded),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              !_pictureNeedsUpload && _savedPhotoId(1) != null
                  ? 'Picture saved and confirmed by server.'
                  : picture == null
                  ? 'Capture a live picture of the hunt location.'
                  : 'Live picture captured. Upload verification required.',
              style: const TextStyle(
                color: Color(0xFF526B88),
                fontSize: 12,
                height: 1.5,
              ),
            ),
            if (picture != null) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.memory(
                  picture,
                  height: 190,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) => const SizedBox(
                    height: 100,
                    child: Center(
                      child: Text('Picture preview is unavailable.'),
                    ),
                  ),
                ),
              ),
            ],
            if (_pictureSelectionError case final error?) ...[
              const SizedBox(height: 8),
              Text(
                error,
                style: const TextStyle(
                  color: Color(0xFFB42318),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _busy || _choosingPicture ? null : _selectPicture,
              icon: Icon(
                picture == null
                    ? Icons.add_photo_alternate_outlined
                    : Icons.change_circle_outlined,
              ),
              label: Text(
                _choosingPicture
                    ? 'Opening camera...'
                    : picture == null
                    ? 'Capture Picture'
                    : 'Retake Picture',
              ),
            ),
            const SizedBox(height: 8),
            if (_pictureNeedsUpload)
              FilledButton.icon(
                onPressed: _busy || _choosingPicture ? null : _uploadPicture,
                icon: const Icon(Icons.cloud_upload_outlined),
                label: Text(
                  _busy ? 'Uploading picture...' : 'Upload / Retry Picture',
                ),
              ),
            if (!_pictureNeedsUpload && _savedPhotoId(1) != null)
              const Text(
                'Server picture saved',
                style: TextStyle(
                  color: Color(0xFF18764B),
                  fontWeight: FontWeight.w700,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _cluesCard() {
    return _card(
      icon: Icons.lightbulb_outline_rounded,
      title: 'Stage 01 - Hunt clues',
      subtitle: 'Help players discover the hidden place',
      children: [
        if (_stages.isNotEmpty)
          _StageEditor(
            key: ObjectKey(_stages.first),
            stage: _stages.first,
            number: 1,
          ),
        const SizedBox(height: 18),
        _pictureClueCard(),
      ],
    );
  }

  Widget _approvalCard() {
    return _card(
      icon: Icons.verified_user_outlined,
      title: 'Admin approval',
      subtitle: 'Every adventure requires verification',
      children: [
        const Text(
          'Your game will be sent for Admin review before '
          'it becomes available to players.',
          style: TextStyle(fontSize: 13, color: Color(0xFF526B88), height: 1.6),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF6DC),
            borderRadius: BorderRadius.circular(13),
          ),
          child: const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline, color: _creatorGold, size: 21),
              SizedBox(width: 9),
              Expanded(
                child: Text(
                  'Save the hunt location and upload a verified picture clue before submitting for Admin approval.',
                  style: TextStyle(
                    color: Color(0xFF79570D),
                    fontSize: 12,
                    height: 1.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _goldButton({
    required String label,
    required IconData icon,
    required VoidCallback? onPressed,
  }) {
    final radius = BorderRadius.circular(15);

    return Semantics(
      button: true,
      enabled: onPressed != null,
      child: CustomPaint(
        foregroundPainter: _CreatorEnergyBorder(
          animation: _motion,
          radius: radius,
          width: 2.2,
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: Ink(
            decoration: BoxDecoration(
              borderRadius: radius,
              gradient: const LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  Color(0xFF071E49),
                  Color(0xFF06469C),
                  Color(0xFF1163B7),
                ],
              ),
            ),
            child: InkWell(
              onTap: onPressed,
              splashFactory: NoSplash.splashFactory,
              highlightColor: Colors.white12,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 18,
                ),
                child: Row(
                  children: [
                    Icon(icon, color: const Color(0xFFFFE5A0), size: 22),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Icon(
                      onPressed == null
                          ? Icons.lock_outline
                          : Icons.arrow_forward_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _detailsPage() => Theme(
    data: _creatorTheme(Theme.of(context)),
    child: AuthBlueBackground(
      child: SizedBox.expand(
        child: Form(
          key: _form,
          child: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 22),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 560),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _entrance(_header(), 300),

                            const Text(
                              'GAME ARENA / CREATOR',
                              style: TextStyle(
                                color: _creatorGold,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.5,
                              ),
                            ),
                            const SizedBox(height: 8),
                            const Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(
                                    text: 'Create ',
                                    style: TextStyle(color: _creatorNavy),
                                  ),
                                  TextSpan(
                                    text: 'Game',
                                    style: TextStyle(color: _creatorGold),
                                  ),
                                ],
                              ),
                              style: TextStyle(
                                fontSize: 36,
                                fontWeight: FontWeight.w900,
                                letterSpacing: -1.2,
                              ),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'Turn a real place into an adventure.',
                              style: TextStyle(
                                color: Color(0xFF526B88),
                                fontSize: 13,
                                height: 1.5,
                              ),
                            ),
                            const SizedBox(height: 20),

                            _entrance(_informationCard(), 400),
                            const SizedBox(height: 16),

                            _entrance(_locationCard(), 500),
                            const SizedBox(height: 16),

                            _entrance(_cluesCard(), 600),
                            const SizedBox(height: 16),

                            _entrance(_approvalCard(), 700),

                            if (_error case final error?) ...[
                              const SizedBox(height: 12),
                              Text(
                                _draftError(error),
                                style: const TextStyle(
                                  color: Color(0xFFB42318),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_busy) ...[
                        const LinearProgressIndicator(color: _creatorBlue),
                        const SizedBox(height: 8),
                      ],
                      _goldButton(
                        label: _busy
                            ? 'Processing request...'
                            : 'Submit for Admin approval',
                        icon: Icons.send_outlined,
                        onPressed: _busy || !_requiredCluesReady
                            ? null
                            : _submit,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _submittedPage() => Theme(
    data: _creatorTheme(Theme.of(context)),
    child: AuthBlueBackground(
      child: SizedBox.expand(
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _header(),

                    _entrance(
                      SizedBox(
                        height: 150,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            AnimatedBuilder(
                              animation: _motion,
                              builder: (context, child) {
                                return Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    for (var i = 0; i < 16; i++)
                                      Transform.translate(
                                        offset: Offset(
                                          cos(
                                                i * pi / 8 +
                                                    _motion.value * 2 * pi,
                                              ) *
                                              (55 + (i % 3) * 13),
                                          sin(
                                                i * pi / 8 +
                                                    _motion.value * 2 * pi,
                                              ) *
                                              (55 + (i % 3) * 13),
                                        ),
                                        child: Icon(
                                          i.isEven
                                              ? Icons.auto_awesome
                                              : Icons.circle,
                                          size: i.isEven ? 13 : 5,
                                          color: const Color(
                                            0xFFD4AF37,
                                          ).withValues(alpha: 0.7),
                                        ),
                                      ),
                                  ],
                                );
                              },
                            ),
                            Container(
                              width: 142,
                              height: 142,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: const Color(
                                    0xFFD4AF37,
                                  ).withValues(alpha: 0.25),
                                ),
                              ),
                            ),
                            Container(
                              width: 112,
                              height: 112,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: const Color(
                                    0xFFD4AF37,
                                  ).withValues(alpha: 0.4),
                                ),
                              ),
                            ),
                            TweenAnimationBuilder<double>(
                              tween: Tween(begin: 0.6, end: 1),
                              duration: _creatorMotion(context)
                                  ? const Duration(milliseconds: 850)
                                  : Duration.zero,
                              curve: Curves.easeOutBack,
                              builder: (context, value, child) =>
                                  Transform.scale(scale: value, child: child),
                              child: Container(
                                width: 86,
                                height: 86,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: const LinearGradient(
                                    colors: [
                                      Color(0xFFE7FFF2),
                                      Color(0xFFC4ECDC),
                                    ],
                                  ),
                                  border: Border.all(
                                    color: const Color(0xFF83C9A8),
                                  ),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Color(0x3018764B),
                                      blurRadius: 22,
                                      spreadRadius: 2,
                                    ),
                                  ],
                                ),
                                child: const Icon(
                                  Icons.check_rounded,
                                  color: Color(0xFF18764B),
                                  size: 52,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      300,
                    ),

                    const SizedBox(height: 12),

                    const Text(
                      'Game Submitted!',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w900,
                        color: _creatorNavy,
                        letterSpacing: -0.8,
                      ),
                    ),

                    const SizedBox(height: 8),

                    const Text(
                      'Your adventure is one step closer to going live.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Color(0xFF526B88),
                        fontSize: 13,
                        height: 1.6,
                      ),
                    ),

                    const SizedBox(height: 26),

                    _entrance(
                      _card(
                        icon: Icons.sports_esports_outlined,
                        title: 'Your Adventure',
                        subtitle: 'Submission successfully received',
                        children: [
                          Text(
                            _receipt!.gameTitle,
                            style: const TextStyle(
                              color: _creatorNavy,
                              fontSize: 25,
                              fontWeight: FontWeight.w900,
                            ),
                          ),

                          const SizedBox(height: 14),

                          Align(
                            alignment: Alignment.centerLeft,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFF4D8),
                                borderRadius: BorderRadius.circular(30),
                                border: Border.all(
                                  color: const Color(0xFFE7CC86),
                                ),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.schedule_rounded,
                                    color: _creatorGold,
                                    size: 17,
                                  ),
                                  SizedBox(width: 7),
                                  Text(
                                    'Pending Admin Review',
                                    style: TextStyle(
                                      color: Color(0xFF92620E),
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),

                          const SizedBox(height: 20),
                          const Divider(color: Color(0xFFDFE8F2)),
                          const SizedBox(height: 12),

                          const Text(
                            'SUBMISSION PROGRESS',
                            style: TextStyle(
                              fontSize: 11,
                              letterSpacing: 1.2,
                              color: _creatorBlue,
                              fontWeight: FontWeight.w800,
                            ),
                          ),

                          const SizedBox(height: 16),

                          for (final item in const [
                            'Game details saved',
                            'Picture verified',
                            'Game submitted',
                            'Admin approval',
                          ])
                            Padding(
                              padding: const EdgeInsets.only(bottom: 15),
                              child: Row(
                                children: [
                                  Icon(
                                    item == 'Admin approval'
                                        ? Icons.schedule_rounded
                                        : Icons.check_circle_rounded,
                                    color: item == 'Admin approval'
                                        ? _creatorGold
                                        : const Color(0xFF18764B),
                                    size: 23,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      item,
                                      style: const TextStyle(
                                        color: _creatorNavy,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    item == 'Admin approval'
                                        ? 'Pending'
                                        : 'Done',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: item == 'Admin approval'
                                          ? _creatorGold
                                          : const Color(0xFF18764B),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                      450,
                    ),

                    const SizedBox(height: 18),

                    _entrance(
                      Container(
                        padding: const EdgeInsets.all(17),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFFFFFDF6), Color(0xFFFFEBC0)],
                          ),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: const Color(0xFFD9B65B)),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 54,
                              height: 54,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: const LinearGradient(
                                  colors: [
                                    Color(0xFFFFE7A1),
                                    Color(0xFFD4AF37),
                                  ],
                                ),
                                border: Border.all(
                                  color: _creatorGold,
                                  width: 2,
                                ),
                              ),
                              child: const Text(
                                'W',
                                style: TextStyle(
                                  fontSize: 27,
                                  fontWeight: FontWeight.w900,
                                  color: Color(0xFF92620E),
                                ),
                              ),
                            ),

                            const SizedBox(width: 14),

                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '+100 Coins',
                                    style: TextStyle(
                                      fontSize: 21,
                                      color: Color(0xFF92620E),
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                  SizedBox(height: 5),
                                  Text(
                                    'Reward credited only after Admin approval.',
                                    style: TextStyle(
                                      fontSize: 11,
                                      height: 1.5,
                                      color: Color(0xFF79570D),
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            const Icon(
                              Icons.lock_outline_rounded,
                              color: _creatorGold,
                              size: 21,
                            ),
                          ],
                        ),
                      ),
                      600,
                    ),

                    const SizedBox(height: 24),

                    _entrance(
                      _goldButton(
                        label: 'View My Games',
                        icon: Icons.sports_esports_outlined,
                        onPressed: () => Navigator.of(
                          context,
                        ).pushReplacementNamed(AppRoutes.myGames),
                      ),
                      750,
                    ),

                    const SizedBox(height: 15),

                    const Text(
                      'Thank you for being a WAYHUNTER creator.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Color(0xFF526B88), fontSize: 11),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  String _draftError(ApiException error) => switch (error.kind) {
    ApiError.unauthorized => 'Your session ended. Sign in again.',
    ApiError.forbidden => 'Your account is not allowed to submit games.',
    ApiError.notFound => 'The game draft could not be found. Retry submission.',
    ApiError.conflict => 'This draft changed. Return and submit it again.',
    ApiError.rejected =>
      error.statusCode == 400
          ? 'Backend rejected this draft (HTTP 400). Check every required game field and stage hint.'
          : 'Backend rejected the game draft (HTTP ${error.statusCode ?? 'unknown'}).',
    ApiError.unavailable => 'Game submission is not enabled on this backend.',
    ApiError.timeout || ApiError.network =>
      'Could not reach the backend. Retry; the same draft request is protected.',
    _ => 'The game could not be submitted. Retry in a moment.',
  };

  @override
  Widget build(BuildContext context) => PopScope<void>(
    canPop: !_busy,
    child: KeyedSubtree(
      key: ValueKey(_receipt == null),
      child: _receipt == null ? _detailsPage() : _submittedPage(),
    ),
  );
}

class _StageEditor extends StatefulWidget {
  const _StageEditor({super.key, required this.stage, required this.number});

  final _StageInput stage;
  final int number;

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
  Widget build(BuildContext context) => Person2DraftField(
    label: 'Stage ${widget.number} hint',
    hint: 'Enter the first clue',
    maxLines: 2,
    textInputAction: TextInputAction.done,
    controller: _hint,
    keyboardType: TextInputType.multiline,
    onChanged: (value) => widget.stage.hint = value,
    validator: (value) => _validateText(
      value,
      GameDraftStage.textLimit,
      requiredMessage: 'Enter a hint for this stage.',
    ),
  );
}

String _newIdempotencyKey() {
  final random = Random.secure();
  return List.generate(32, (_) => random.nextInt(16).toRadixString(16)).join();
}

String? _validateText(String? value, int max, {String? requiredMessage}) {
  final length = (value ?? '').trim().length;
  if (length == 0) return requiredMessage;
  return length > max ? 'Use at most $max characters.' : null;
}

class _CreatorEnergyBorder extends CustomPainter {
  _CreatorEnergyBorder({
    required this.animation,
    required this.radius,
    required this.width,
  }) : super(repaint: animation);

  final Animation<double> animation;
  final BorderRadius radius;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= width || size.height <= width) {
      return;
    }

    final rect = (Offset.zero & size).deflate(width / 2);

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..isAntiAlias = true
      ..shader = SweepGradient(
        colors: const [
          Color(0xFF438CD5),
          Color(0xFF438CD5),
          Color(0xFF008CFF),
          Color(0xFF7DE3FF),
          Color(0xFFE1F9FF),
          Color(0xFF008CFF),
          Color(0xFF438CD5),
          Color(0xFF438CD5),
        ],
        stops: const [0, 0.15, 0.24, 0.30, 0.34, 0.40, 0.49, 1],
        transform: GradientRotation(animation.value * pi * 4),
      ).createShader(rect);

    canvas.drawRRect(radius.toRRect(rect), paint);
  }

  @override
  bool shouldRepaint(covariant _CreatorEnergyBorder oldDelegate) =>
      oldDelegate.animation != animation ||
      oldDelegate.radius != radius ||
      oldDelegate.width != width;
}

// Decorative radar. Does not represent real GPS.

class _CreatorMapPainter extends CustomPainter {
  _CreatorMapPainter(this.animation) : super(repaint: animation);

  final Animation<double> animation;

  @override
  void paint(Canvas canvas, Size size) {
    final linePaint = Paint()
      ..color = const Color(0x33438CD5)
      ..strokeWidth = 1.5;

    final movement = animation.value * 45;

    for (double x = -size.height - 45; x < size.width + 45; x += 45) {
      canvas.drawLine(
        Offset(x + movement, 0),
        Offset(x + size.height + movement, size.height),
        linePaint,
      );
    }

    final center = Offset(size.width / 2, size.height * 0.32);

    for (var i = 0; i < 2; i++) {
      final progress = (animation.value * 2 + i * 0.5) % 1;

      final radius = 13 + progress * 28;

      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = const Color(
            0xFF438CD5,
          ).withValues(alpha: (1 - progress) * 0.65),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CreatorMapPainter oldDelegate) =>
      oldDelegate.animation != animation;
}
