import 'package:wayhunter_mobile/features/games/presentation/game_imperial_ui.dart';

import 'package:flutter/material.dart';
import 'package:wayhunter_mobile/app/bootstrap/foundation_services.dart';
import 'package:wayhunter_mobile/app/router/app_routes.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/network/session_api.dart';
import 'package:wayhunter_mobile/core/services/device_interfaces.dart';

import 'package:wayhunter_mobile/core/widgets/wayhunter_controls.dart';

import 'package:wayhunter_mobile/core/widgets/wayhunter_states.dart';
import 'package:wayhunter_mobile/features/auth/presentation/auth_visuals.dart';
import 'package:wayhunter_mobile/features/hunter/data/hunter_preview_drafts.dart';
import 'package:wayhunter_mobile/features/hunter/data/api_hunter_writer.dart';
import 'package:wayhunter_mobile/features/hunter/domain/hunter_draft.dart';
import 'package:wayhunter_mobile/features/hunter/domain/hunter_history.dart';
import 'package:wayhunter_mobile/features/hunter/presentation/hunter_screens.dart';
import 'package:wayhunter_mobile/features/hunter/presentation/hunter_live_camera_screen.dart';

class AddNewPlaceScreen extends StatefulWidget {
  const AddNewPlaceScreen({
    super.key,
    required this.workspace,
    required this.isCurrent,
    this.draft,
    this.submission,
  });

  final HunterPreviewDrafts workspace;
  final bool Function() isCurrent;
  final HunterPreviewDraft? draft;
  final HuntSummary? submission;

  @override
  State<AddNewPlaceScreen> createState() => _AddNewPlaceScreenState();
}

class _AddNewPlaceScreenState extends State<AddNewPlaceScreen> {
  final _form = GlobalKey<FormState>();
  late final HunterPreviewDraft? _saved = widget.draft;
  late final _initial = widget.draft?.input ?? widget.submission?.editableDraft;
  late final _name = TextEditingController(
    text: _initial?.placeName ?? widget.submission?.name,
  );
  late final _description = TextEditingController(text: _initial?.description);
  late final _district = TextEditingController(
    text: _initial?.claimedDistrict ?? widget.submission?.district,
  );
  HunterDraftInput? _review;
  bool _busy = false;
  bool _editing = false;
  bool _submitting = false;
  String _category = 'Nature';
  String? _videoEvidencePath;
  bool _videoUploaded = false;
  LocationSample? _locationSample;
  String? _submissionId;
  bool _submittedForReview = false;
  final _idempotencyKey =
      'hunter-${DateTime.now().toUtc().microsecondsSinceEpoch}';
  String? _deviceMessage;

  @override
  void initState() {
    super.initState();
    _editing = widget.submission != null || widget.draft != null;
    _submissionId = widget.submission?.id;
    _videoUploaded = widget.submission?.hasVerifiedVideo ?? false;
  }

  bool get _canAct =>
      mounted &&
      widget.isCurrent() &&
      ModalRoute.of(context)?.isCurrent == true;

  // Camera capture is an on-device flow and must remain usable when the API
  // session is unavailable. Keep backend writes guarded by _canAct separately.
  bool get _cameraRouteActive =>
      mounted && ModalRoute.of(context)?.isCurrent == true;

  @override
  void dispose() {
    for (final field in [_name, _description, _district]) {
      field.dispose();
    }
    super.dispose();
  }

  HunterDraftInput? _validatedInput() {
    final form = _form.currentState;
    if (form == null || !form.validate()) return null;
    final location = _locationSample;
    final savedLocation = _initial;
    if (location == null && savedLocation == null) {
      setState(() => _deviceMessage = 'Use GPS location before continuing.');
      return null;
    }
    FocusScope.of(context).unfocus();
    final description = _description.text.trim();
    return HunterDraftInput(
      placeName: _name.text.trim(),
      claimedDistrict: _district.text.trim(),
      description: description.isEmpty ? null : description,
      latitude: location?.latitude ?? savedLocation!.latitude,
      longitude: location?.longitude ?? savedLocation!.longitude,
      gpsAccuracyMeters:
          location?.accuracyMeters ?? savedLocation?.gpsAccuracyMeters,
      locationCapturedAtUtc:
          location?.capturedAt.toUtc() ?? savedLocation?.locationCapturedAtUtc,
    );
  }

  Future<bool> _persistServerDraft(HunterDraftInput input) async {
    if (!_canAct) return false;
    setState(() {
      _busy = true;
      _deviceMessage = null;
    });
    try {
      final services = FoundationServices.of(context);
      final api = SessionApi(services.api, services.session);
      final writer = ApiHunterWriter(api);
      if (_submissionId == null) {
        final draft = await writer.create(
          input,
          idempotencyKey: _idempotencyKey,
        );
        _submissionId = draft.id;
      } else {
        await writer.update(_submissionId!, input);
      }
      if (_canAct) {
        setState(() => _deviceMessage = 'Draft and GPS saved to the backend.');
      }
      return true;
    } on ApiException catch (error) {
      if (_canAct) setState(() => _deviceMessage = _hunterApiMessage(error));
      return false;
    } finally {
      if (mounted && widget.isCurrent()) setState(() => _busy = false);
    }
  }

  Future<void> _reviewDetails() async {
    // Navigation to the local review screen must not depend on the backend
    // session. The draft save below is best-effort and reports its own error.
    if (_review != null || !_cameraRouteActive) return;
    final input = _validatedInput();
    if (input == null) return;
    setState(() {
      _review = input;
    });
    // The review preview is useful even while the server/DB is unavailable.
    // Keep the failure visible, then let the explicit submit action retry.
    await _persistServerDraft(input);
  }

  Future<void> _submitForReview() async {
    final input = _review;
    if (input == null || _busy || !_canAct) return;
    if (!_videoUploaded) {
      setState(
        () => _deviceMessage =
            'Upload and verify the live 360° video before submitting.',
      );
      return;
    }
    final services = FoundationServices.of(context);
    final api = SessionApi(services.api, services.session);
    if (_submissionId == null && !await _persistServerDraft(input)) return;
    if (_submissionId == null || !_canAct) return;

    setState(() {
      _busy = true;
      _submitting = true;
      _deviceMessage = null;
    });
    try {
      await ApiHunterWriter(api).submitForReview(_submissionId!);
      if (_canAct) {
        setState(() {
          _submittedForReview = true;
          _deviceMessage =
              'Submitted to the Hunter admin review queue. Check My Hunts for status updates.';
        });
      }
    } on ApiException catch (error) {
      if (_canAct) setState(() => _deviceMessage = _submitErrorMessage(error));
    } finally {
      if (mounted && widget.isCurrent()) {
        setState(() {
          _busy = false;
          _submitting = false;
        });
      }
    }
  }

  String _submitErrorMessage(ApiException error) =>
      error.apiCode == 'hunter_evidence_incomplete'
      ? 'A verified live 360° video is required before submission.'
      : switch (error.kind) {
          ApiError.unauthorized =>
            'Sign in again before submitting this place.',
          ApiError.forbidden => 'Your account cannot submit Hunter places.',
          ApiError.network || ApiError.timeout =>
            'Cannot reach the backend. The submission was not confirmed.',
          ApiError.server || ApiError.unavailable =>
            'The backend could not queue this place for admin review. Check the connection and try again.',
          ApiError.conflict =>
            'This place changed on the server. Refresh it and try again.',
          _ => 'The backend could not confirm this submission.',
        };

  String _hunterApiMessage(ApiException error) =>
      error.apiCode == 'hunter_evidence_conflict'
      ? 'Evidence was not accepted. Capture it again and retry with a new capture session.'
      : switch (error.kind) {
          ApiError.unauthorized => 'Sign in again to save this Hunter draft.',
          ApiError.forbidden => 'Your account cannot create a Hunter draft.',
          ApiError.network || ApiError.timeout =>
            'Cannot reach the backend. Save was not confirmed.',
          ApiError.server || ApiError.unavailable =>
            'Hunter database or media service is unavailable.',
          ApiError.conflict =>
            'The draft changed on the server. Reload Hunter and retry.',
          _ => 'The backend could not confirm this Hunter draft.',
        };

  Future<void> _captureEvidence({required bool video}) async {
    if (_busy || !_cameraRouteActive) return;
    if (!(_form.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    try {
      if (!mounted || !_cameraRouteActive) return;
      final services = FoundationServices.of(context);
      var permission = await services.permissions.check(
        DevicePermission.camera,
      );
      if (permission != DevicePermissionStatus.granted) {
        permission = await services.permissions.request(
          DevicePermission.camera,
        );
      }
      if (!mounted || !_cameraRouteActive) return;
      if (permission == DevicePermissionStatus.denied ||
          permission == DevicePermissionStatus.permanentlyDenied) {
        if (mounted) {
          setState(
            () => _deviceMessage = 'Allow camera access, then try again.',
          );
        }
        return;
      }
      final capture = await Navigator.of(context).push<String>(
        MaterialPageRoute(
          builder: (_) => HunterLiveCameraScreen(videoMode: video),
        ),
      );
      if (!_cameraRouteActive || capture == null) return;
      setState(() {
        _busy = false;
        if (video) {
          _videoEvidencePath = capture;
          _videoUploaded = false;
          _deviceMessage = 'Video captured on this device.';
        }
      });

      // Capture should open even when GPS, database, or media storage is not
      // ready. Once GPS exists, sync the captured file through the verified API.
      if (_locationSample != null || _initial != null) {
        final input = _validatedInput();
        if (input != null && await _persistServerDraft(input)) {
          final id = _submissionId;
          if (id != null && mounted && _cameraRouteActive) {
            setState(() => _busy = true);
            try {
              final services = FoundationServices.of(context);
              final writer = ApiHunterCaptureSessionWriter(
                SessionApi(services.api, services.session),
              );
              final captureSessionId = await writer.start(id);
              await writer.uploadEvidence(
                submissionId: id,
                captureSessionId: captureSessionId,
                filePath: capture,
                video: video,
              );
              if (!_cameraRouteActive) return;
              setState(() {
                if (video) {
                  _videoUploaded = true;
                  _deviceMessage = 'Private video upload verified.';
                }
              });
            } on ApiException catch (error) {
              if (_cameraRouteActive) {
                setState(
                  () => _deviceMessage =
                      'Captured on this device; server upload failed: ${_hunterApiMessage(error)}',
                );
              }
            } finally {
              if (mounted && widget.isCurrent()) setState(() => _busy = false);
            }
          }
        }
      } else if (mounted) {
        setState(
          () => _deviceMessage =
              'Evidence captured on this device. Use GPS location before saving the draft.',
        );
      }
    } on ApiException catch (error) {
      if (_cameraRouteActive) {
        setState(() {
          _busy = false;
          _deviceMessage = _hunterApiMessage(error);
        });
      }
    } on Exception {
      if (_cameraRouteActive) {
        setState(() {
          _busy = false;
          _deviceMessage =
              'Camera or private media upload failed. Check permission and connection, then retry.';
        });
      }
    }
  }

  void _edit() => setState(() {
    _review = null;
    _editing = true;
    _deviceMessage = null;
  });

  Future<void> _useGpsLocation() async {
    setState(() => _deviceMessage = null);
    try {
      final services = FoundationServices.of(context);
      final permission = await services.permissions.check(
        DevicePermission.location,
      );
      if (permission != DevicePermissionStatus.granted) {
        await services.permissions.request(DevicePermission.location);
      }
      final location = await services.location.read();
      if (!_canAct) return;
      setState(() {
        _locationSample = location;
        _deviceMessage =
            'GPS location captured: ${location.latitude.toStringAsFixed(5)}, ${location.longitude.toStringAsFixed(5)}.';
      });
    } on Exception {
      if (_canAct) {
        setState(
          () => _deviceMessage =
              'Location is unavailable. Allow location access and try again.',
        );
      }
    }
  }

  String? _requiredText(String? value, String label, int limit) {
    final length = (value ?? '').trim().length;
    if (length == 0) return 'Enter $label.';
    return length <= limit ? null : 'Use at most $limit characters.';
  }

  static const _premiumNavy = Color(0xFF09274F);
  static const _premiumBlue = Color(0xFF0755A5);
  static const _premiumGold = Color(0xFFB8860B);
  static const _premiumMuted = Color(0xFF526D8B);
  static const _premiumGreen = Color(0xFF16865C);

  Widget _premiumSection({
    required String number,
    required String title,
    required String subtitle,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        borderRadius: GameImperial.radius,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF071C3E), Color(0xFF104781), Color(0xFF0875B5)],
        ),
        border: Border.all(color: const Color(0xFFD8B45E)),
      ),
      child: Row(
        children: [
          Icon(icon, color: const Color(0xFFFFD77D), size: 29),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: Color(0xFFD0E6FF),
                    fontSize: 11,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          Text(
            number,
            style: const TextStyle(
              color: Color(0xFFFFD77D),
              fontSize: 20,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }

  Widget _premiumHeader() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Back',
              onPressed: _busy ? null : () => Navigator.of(context).maybePop(),
              style: IconButton.styleFrom(
                foregroundColor: _premiumBlue,
                backgroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(13),
                  side: const BorderSide(color: Color(0xFF9CCBFA)),
                ),
              ),
              icon: const Icon(Icons.arrow_back_rounded),
            ),
            Expanded(
              child: Center(
                child: Image.asset(
                  'assets/images/branding/wayhunter_logo.png',
                  width: 150,
                  height: 95,
                  fit: BoxFit.contain,
                ),
              ),
            ),
            const SizedBox(width: 48),
          ],
        ),
        const Text(
          'REAL WORLD. REAL ADVENTURES.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: _premiumGold,
            fontSize: 9,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.5,
          ),
        ),
        const SizedBox(height: 15),
        Text(
          _editing || _saved != null ? 'Edit Place' : 'Add a New Place',
          style: const TextStyle(
            color: _premiumNavy,
            fontSize: 29,
            fontWeight: FontWeight.w900,
            letterSpacing: -.7,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          widget.submission != null
              ? 'Saved description and GPS are restored. Record a live video before submitting.'
              : 'Discover hidden destinations and share them with the WayHunter community.',
          style: const TextStyle(
            color: _premiumMuted,
            fontSize: 12,
            height: 1.5,
          ),
        ),
      ],
    );
  }

  InputDecoration _premiumInput(
    String label,
    String hint,
    IconData icon, {
    String? helper,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      helperText: helper,
      helperMaxLines: 3,
      prefixIcon: Icon(icon, color: _premiumBlue, size: 21),
      filled: true,
      fillColor: const Color(0xFFF5F9FF),
      contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 15),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFA5C6EA)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFA5C6EA)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFF087BFF), width: 1.7),
      ),
    );
  }

  Widget _premiumInformation() {
    return GameImperialCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          _premiumSection(
            number: '01',
            title: 'Place Information',
            subtitle: 'Tell us about your discovery',
            icon: Icons.layers_outlined,
          ),

          TextFormField(
            controller: _name,
            enabled: !_busy,
            textCapitalization: TextCapitalization.words,
            decoration: _premiumInput(
              'Place name *',
              'Enter the place name',
              Icons.place_outlined,
            ),
            validator: (value) => _requiredText(
              value,
              'a place name',
              HunterDraftInput.placeNameLimit,
            ),
          ),

          DropdownButtonFormField<String>(
            initialValue: _category,
            isExpanded: true,
            decoration: _premiumInput(
              'Category',
              'Select category',
              Icons.category_outlined,
            ),
            items:
                const [
                      'Nature',
                      'Heritage',
                      'Beach',
                      'Food',
                      'Viewpoint',
                      'Other',
                    ]
                    .map(
                      (value) => DropdownMenuItem<String>(
                        value: value,
                        child: Text(value),
                      ),
                    )
                    .toList(),
            onChanged: _busy
                ? null
                : (value) => setState(() => _category = value ?? _category),
          ),

          TextFormField(
            controller: _description,
            enabled: !_busy,
            minLines: 4,
            maxLines: 7,
            maxLength: HunterDraftInput.descriptionLimit,
            textCapitalization: TextCapitalization.sentences,
            decoration: _premiumInput(
              'About this place',
              'Describe the place, history, nearby landmark and how to reach it.',
              Icons.edit_note_rounded,
              helper:
                  'Include the nearest landmark, address and useful visiting information.',
            ),
            validator: (value) =>
                (value ?? '').trim().length <= HunterDraftInput.descriptionLimit
                ? null
                : 'Use at most 2000 characters.',
          ),

          TextFormField(
            controller: _district,
            enabled: !_busy,
            decoration: _premiumInput(
              'District *',
              'Enter the district',
              Icons.map_outlined,
              helper: 'Must match the actual GPS location.',
            ),
            validator: (value) => _requiredText(
              value,
              'a district',
              HunterDraftInput.districtLimit,
            ),
          ),
        ],
      ),
    );
  }

  Widget _premiumGps() {
    final captured = _locationSample != null;
    final latitude = _locationSample?.latitude ?? _initial?.latitude;
    final longitude = _locationSample?.longitude ?? _initial?.longitude;

    return GameImperialCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 13,
        children: [
          _premiumSection(
            number: '02',
            title: 'Location Verification',
            subtitle: 'Capture your actual discovery location',
            icon: Icons.my_location_rounded,
          ),

          Container(
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: const Color(0xFFF0F7FF),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFB4D6F9)),
            ),
            child: Row(
              children: [
                SizedBox.square(
                  dimension: 74,
                  child: GameImperialMotion(
                    builder: (animation) => AnimatedBuilder(
                      animation: animation,
                      builder: (context, child) => Stack(
                        alignment: Alignment.center,
                        children: [
                          Container(
                            width: 72,
                            height: 72,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: const Color(0xFF80BFFF),
                              ),
                            ),
                          ),

                          Transform.scale(
                            scale: .65 + animation.value * .35,
                            child: Container(
                              width: 65,
                              height: 65,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: const Color(0x22087BFF),
                                border: Border.all(
                                  color: const Color(0xFF087BFF),
                                ),
                              ),
                            ),
                          ),

                          Container(
                            width: 42,
                            height: 42,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: _premiumBlue,
                            ),
                            child: const Icon(
                              Icons.my_location_rounded,
                              color: Colors.white,
                              size: 24,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                const SizedBox(width: 12),

                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'GPS STATUS',
                        style: TextStyle(
                          color: _premiumMuted,
                          fontSize: 10,
                          letterSpacing: 1,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        captured
                            ? 'Location captured'
                            : _initial != null
                            ? 'Saved location'
                            : 'Location required',
                        style: TextStyle(
                          color: captured ? _premiumGreen : _premiumGold,
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 6),
                      if (latitude != null && longitude != null)
                        Text(
                          'Lat: ${latitude.toStringAsFixed(5)}\n'
                          'Lng: ${longitude.toStringAsFixed(5)}',
                          style: const TextStyle(
                            color: _premiumNavy,
                            fontSize: 11,
                            height: 1.5,
                          ),
                        )
                      else
                        const Text(
                          'Stand at the discovered place and capture your GPS.',
                          style: TextStyle(
                            color: _premiumMuted,
                            fontSize: 11,
                            height: 1.4,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          GameImperialButton(
            label: captured || _initial != null
                ? 'Refresh GPS Location'
                : 'Use GPS Location',
            icon: const Icon(Icons.my_location_rounded),
            onPressed: _busy ? null : _useGpsLocation,
          ),

          const Text(
            'Captured coordinates will be checked during the existing review process.',
            style: TextStyle(color: _premiumMuted, fontSize: 11, height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _premiumCaptureCard({required bool video, required bool captured}) {
    final color = captured ? _premiumGreen : _premiumBlue;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: captured ? const Color(0xFFF0FBF5) : const Color(0xFFF0F7FF),
        borderRadius: GameImperial.radius,
        border: Border.all(
          color: captured ? const Color(0xFFB5DFC8) : const Color(0xFFB0D5FF),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 9,
        children: [
          Row(
            children: [
              GameImperialMotion(
                builder: (animation) => AnimatedBuilder(
                  animation: animation,
                  builder: (context, child) => Transform.translate(
                    offset: Offset(0, -animation.value * 3),
                    child: child,
                  ),
                  child: Container(
                    width: 43,
                    height: 43,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(
                      video
                          ? Icons.videocam_outlined
                          : Icons.camera_alt_outlined,
                      color: color,
                      size: 26,
                    ),
                  ),
                ),
              ),

              const SizedBox(width: 11),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      video ? 'Live Place Video' : 'Live Place Photo',
                      style: const TextStyle(
                        color: _premiumNavy,
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      captured
                          ? 'Evidence captured locally'
                          : 'Not captured yet',
                      style: TextStyle(
                        color: color,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),

              Icon(
                captured ? Icons.check_circle_outline : Icons.camera_outlined,
                color: color,
              ),
            ],
          ),

          OutlinedButton.icon(
            onPressed: _busy ? null : () => _captureEvidence(video: video),
            icon: Icon(
              captured
                  ? Icons.refresh_rounded
                  : video
                  ? Icons.videocam_outlined
                  : Icons.camera_alt_outlined,
            ),
            label: Text(
              captured
                  ? video
                        ? 'Retake Video'
                        : 'Retake Photo'
                  : video
                  ? 'Open Live Video Camera'
                  : 'Open Photo Camera',
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: _premiumBlue,
              minimumSize: const Size.fromHeight(46),
              side: const BorderSide(color: Color(0xFF438CD5)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(13),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _premiumEvidence() {
    return GameImperialCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          _premiumSection(
            number: '03',
            title: 'Camera Evidence',
            subtitle: 'Capture your real-world discovery',
            icon: Icons.camera_alt_outlined,
          ),

          const Text(
            'Live camera only. Gallery evidence is disabled.',
            style: TextStyle(color: _premiumMuted, fontSize: 11, height: 1.5),
          ),

          _premiumCaptureCard(
            video: true,
            captured: _videoEvidencePath != null,
          ),
        ],
      ),
    );
  }

  Widget _premiumTips() {
    const tips = [
      'Capture clear, well-lit evidence.',
      'Discover publicly accessible places.',
      'Make sure the district matches your GPS.',
      'Provide accurate and useful place information.',
      'Your submission is subject to Admin review.',
    ];

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8E7),
        borderRadius: GameImperial.radius,
        border: Border.all(color: const Color(0xFFD9BC73)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          const Row(
            children: [
              Icon(
                Icons.tips_and_updates_outlined,
                color: _premiumGold,
                size: 23,
              ),
              SizedBox(width: 9),
              Text(
                'Submission Tips',
                style: TextStyle(
                  color: _premiumNavy,
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),

          for (final tip in tips)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.check_circle_outline,
                  color: _premiumGold,
                  size: 15,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    tip,
                    style: const TextStyle(
                      color: _premiumMuted,
                      fontSize: 11,
                      height: 1.5,
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _formPage() => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Form(
              key: _form,
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 14,
                  children: [
                    _premiumHeader(),

                    const GameImperialHero(
                      eyebrow: 'HUNTER DISCOVERY',
                      title: 'Explore. Discover. Share.',
                      subtitle: 'Every new place begins with a real adventure.',
                      icon: Icons.explore_outlined,
                    ),

                    _premiumInformation(),

                    _premiumGps(),

                    _premiumEvidence(),

                    _premiumTips(),

                    if (_deviceMessage != null)
                      GameImperialCard(
                        child: Text(
                          _deviceMessage!,
                          style: const TextStyle(
                            color: _premiumNavy,
                            fontSize: 12,
                            height: 1.5,
                          ),
                        ),
                      ),

                    if (_busy)
                      const LinearProgressIndicator(color: _premiumBlue),

                    const SizedBox(height: 5),
                  ],
                ),
              ),
            ),
          ),

          const SizedBox(height: 10),

          WayhunterButton.primary(
            label: _editing
                ? 'Save changes - Review discovery'
                : 'Check location - Review details',
            onPressed: _busy ? null : _reviewDetails,
          ),
        ],
      ),
    ),
  );

  // ==========================================
  // PREMIUM REVIEW DISCOVERY UI
  // ==========================================

  static const _reviewNavy = Color(0xFF09274F);
  static const _reviewBlue = Color(0xFF0755A5);
  static const _reviewGold = Color(0xFFB8860B);
  static const _reviewGreen = Color(0xFF16865C);
  static const _reviewMuted = Color(0xFF526D8B);

  // ==========================================
  // OFFICIAL WAYHUNTER LOGO
  // ==========================================

  Widget _reviewPremiumHeader() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Image.asset(
            'assets/images/branding/wayhunter_logo.png',
            width: 155,
            height: 85,
            fit: BoxFit.contain,
          ),
        ),

        const Text(
          'REAL WORLD. REAL ADVENTURES.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: _reviewGold,
            fontSize: 9,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.5,
          ),
        ),

        const SizedBox(height: 15),

        const Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: 'Review ',
                style: TextStyle(color: _reviewNavy),
              ),
              TextSpan(
                text: 'Discovery',
                style: TextStyle(color: _reviewGold),
              ),
            ],
          ),
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w900,
            letterSpacing: -.6,
          ),
        ),

        const SizedBox(height: 6),

        const Text(
          'Confirm your discovery before submission.',
          style: TextStyle(color: _reviewMuted, fontSize: 12, height: 1.5),
        ),
      ],
    );
  }

  // ==========================================
  // ANIMATED BLUE AND GOLD HERO
  // ==========================================

  Widget _reviewPremiumHero() {
    return GameImperialMotion(
      builder: (animation) => AnimatedBuilder(
        animation: animation,
        builder: (context, child) => Container(
          padding: const EdgeInsets.all(1.5),
          decoration: BoxDecoration(
            borderRadius: GameImperial.radius,
            gradient: SweepGradient(
              transform: GradientRotation(animation.value * 6.283185),
              colors: const [
                Color(0xFF0755A5),
                Color(0xFF7BD3FF),
                Color(0xFFFFD77D),
                Color(0xFF0755A5),
              ],
            ),
          ),
          child: child,
        ),

        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: GameImperial.radius,
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF071C3E), Color(0xFF103F77), Color(0xFF0866AA)],
            ),
          ),
          child: Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'DISCOVERY REVIEW',
                      style: TextStyle(
                        color: Color(0xFFFFD77D),
                        fontSize: 9,
                        letterSpacing: 1.2,
                        fontWeight: FontWeight.w900,
                      ),
                    ),

                    SizedBox(height: 9),

                    Text(
                      'Your discovery.\nYour adventure.',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        height: 1.15,
                        fontWeight: FontWeight.w900,
                      ),
                    ),

                    SizedBox(height: 8),

                    Text(
                      'Review your details and evidence before sending them to Admin.',
                      style: TextStyle(
                        color: Color(0xFFD0E6FF),
                        fontSize: 11,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(width: 10),

              GameImperialMotion(
                builder: (motion) => AnimatedBuilder(
                  animation: motion,
                  builder: (context, child) => Transform.translate(
                    offset: Offset(0, -motion.value * 4),
                    child: child,
                  ),
                  child: Container(
                    width: 62,
                    height: 62,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Color(0xFFFFE8A5),
                          Color(0xFFD5A33C),
                          Color(0xFF996719),
                        ],
                      ),
                      border: Border.all(
                        color: const Color(0xFFFFE6A0),
                        width: 2,
                      ),
                    ),
                    child: const Icon(
                      Icons.assignment_turned_in_outlined,
                      color: Colors.white,
                      size: 31,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================
  // PROFESSIONAL SECTION TITLE
  // ==========================================

  Widget _reviewSectionTitle(String title, IconData icon, String number) {
    return Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: const Color(0xFFE9F3FF),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: _reviewBlue, size: 22),
        ),

        const SizedBox(width: 10),

        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              color: _reviewNavy,
              fontSize: 16,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),

        Text(
          number,
          style: const TextStyle(
            color: _reviewGold,
            fontSize: 18,
            fontWeight: FontWeight.w900,
          ),
        ),
      ],
    );
  }

  // ==========================================
  // PLACE INFORMATION ROW
  // ==========================================

  Widget _reviewInformationRow(IconData icon, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: _reviewBlue, size: 19),

        const SizedBox(width: 10),

        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  color: _reviewMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),

              const SizedBox(height: 4),

              SelectableText(
                value,
                style: const TextStyle(
                  color: _reviewNavy,
                  fontSize: 14,
                  height: 1.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ==========================================
  // ACTUAL PLACE INFORMATION
  // ==========================================

  Widget _reviewPlaceCard(HunterDraftInput input) {
    return GameImperialCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 13,
        children: [
          _reviewSectionTitle('Place Information', Icons.place_outlined, '01'),

          const Divider(height: 1, color: Color(0xFFD7E7F8)),

          Row(
            children: [
              Expanded(
                child: Text(
                  input.placeName,
                  style: const TextStyle(
                    color: _reviewNavy,
                    fontSize: 21,
                    height: 1.3,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),

              TextButton.icon(
                onPressed: _busy || _submittedForReview ? null : _edit,
                icon: const Icon(Icons.edit_outlined, size: 17),
                label: const Text('Edit'),
                style: TextButton.styleFrom(foregroundColor: _reviewBlue),
              ),
            ],
          ),

          _reviewInformationRow(Icons.category_outlined, 'Category', _category),

          _reviewInformationRow(
            Icons.map_outlined,
            'Claimed district',
            input.claimedDistrict,
          ),

          if (input.description case final description?)
            if (description.trim().isNotEmpty)
              _reviewInformationRow(
                Icons.description_outlined,
                'About this place',
                description,
              ),
        ],
      ),
    );
  }

  // ==========================================
  // GPS LOCATION CARD
  // ==========================================

  Widget _reviewGpsCard(HunterDraftInput input) {
    return GameImperialCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          _reviewSectionTitle('GPS Location', Icons.my_location_rounded, '02'),

          Container(
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: const Color(0xFFF0F7FF),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFB4D6F9)),
            ),
            child: Row(
              children: [
                SizedBox.square(
                  dimension: 67,
                  child: GameImperialMotion(
                    builder: (animation) => AnimatedBuilder(
                      animation: animation,
                      builder: (context, child) => Stack(
                        alignment: Alignment.center,
                        children: [
                          Container(
                            width: 65,
                            height: 65,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: const Color(0xFF8CC9FF),
                              ),
                            ),
                          ),

                          Transform.scale(
                            scale: .65 + animation.value * .35,
                            child: Container(
                              width: 58,
                              height: 58,
                              decoration: BoxDecoration(
                                color: const Color(0x22087BFF),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: const Color(0xFF087BFF),
                                ),
                              ),
                            ),
                          ),

                          Container(
                            width: 40,
                            height: 40,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: _reviewBlue,
                            ),
                            child: const Icon(
                              Icons.location_on_rounded,
                              color: Colors.white,
                              size: 24,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                const SizedBox(width: 13),

                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Location coordinates',
                        style: TextStyle(
                          color: _reviewBlue,
                          fontSize: 14,
                          fontWeight: FontWeight.w900,
                        ),
                      ),

                      const SizedBox(height: 8),

                      SelectableText(
                        'Latitude: ${input.latitude.toStringAsFixed(6)}\n'
                        'Longitude: ${input.longitude.toStringAsFixed(6)}',
                        style: const TextStyle(
                          color: _reviewNavy,
                          fontSize: 12,
                          height: 1.6,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const Text(
            'The location and claimed district are subject to verification.',
            style: TextStyle(color: _reviewMuted, fontSize: 11, height: 1.5),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // ACTUAL EVIDENCE UPLOAD STATUS
  // ==========================================

  Widget _reviewEvidenceRow(IconData icon, String title, bool uploaded) {
    final color = uploaded ? _reviewGreen : _reviewGold;

    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: uploaded ? const Color(0xFFF0FBF5) : const Color(0xFFFFFAEF),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: uploaded ? const Color(0xFFB5DFC8) : const Color(0xFFE5D2A0),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, color: _reviewBlue, size: 24),
          ),

          const SizedBox(width: 11),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: _reviewNavy,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),

                const SizedBox(height: 5),

                Text(
                  uploaded ? 'Private upload verified' : 'Not uploaded',
                  style: TextStyle(
                    color: color,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),

          Icon(
            uploaded ? Icons.verified_rounded : Icons.info_outline_rounded,
            color: color,
            size: 22,
          ),
        ],
      ),
    );
  }

  // ==========================================
  // CAMERA EVIDENCE CARD
  // ==========================================

  Widget _reviewEvidenceCard() {
    return GameImperialCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          _reviewSectionTitle(
            'Camera Evidence',
            Icons.camera_alt_outlined,
            '03',
          ),

          const Divider(height: 1, color: Color(0xFFD7E7F8)),

          _reviewEvidenceRow(
            Icons.videocam_outlined,
            '360° Live Video',
            _videoUploaded,
          ),

          const Text(
            'A verified live 360° video is required.',
            style: TextStyle(color: _reviewMuted, fontSize: 11, height: 1.5),
          ),

          if (!_submittedForReview)
            OutlinedButton.icon(
              onPressed: _busy ? null : _edit,
              icon: const Icon(Icons.videocam_outlined),
              label: Text(
                _videoEvidencePath == null
                    ? 'Record Video'
                    : 'Retry Video Upload',
              ),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(44),
                foregroundColor: _reviewBlue,
                side: const BorderSide(color: Color(0xFF438CD5)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(13),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ==========================================
  // ADMIN REVIEW INFORMATION
  // ==========================================

  Widget _reviewAdminCard() {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8E7),
        borderRadius: GameImperial.radius,
        border: Border.all(color: const Color(0xFFD9BC73)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.admin_panel_settings_outlined,
            color: _reviewGold,
            size: 30,
          ),

          const SizedBox(width: 12),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Admin Verification',
                  style: TextStyle(
                    color: _reviewNavy,
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                  ),
                ),

                const SizedBox(height: 7),

                Text(
                  _submittedForReview
                      ? 'Pending admin approval confirmed by backend.'
                      : 'Your discovery will be reviewed before it becomes publicly visible.',
                  style: const TextStyle(
                    color: _reviewMuted,
                    fontSize: 12,
                    height: 1.5,
                  ),
                ),

                if (_deviceMessage != null) ...[
                  const SizedBox(height: 10),

                  Text(
                    _deviceMessage!,
                    style: const TextStyle(
                      color: _reviewNavy,
                      fontSize: 11,
                      height: 1.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // COMPLETE REVIEW DISCOVERY SCREEN
  // ==========================================

  Widget _submissionReviewPage(HunterDraftInput input) => SafeArea(
    child: SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          _reviewPremiumHeader(),

          _reviewPremiumHero(),

          _reviewPlaceCard(input),

          _reviewGpsCard(input),

          _reviewEvidenceCard(),

          _reviewAdminCard(),

          if (_busy)
            const WayhunterLoadingView(label: 'Submitting for admin review'),

          const SizedBox(height: 5),
          const SizedBox(height: 10),

          WayhunterButton.primary(
            label: _submittedForReview
                ? 'Pending admin approval'
                : 'Submit for admin approval',
            onPressed: _busy || _submittedForReview || !_videoUploaded
                ? null
                : _submitForReview,
          ),

          const SizedBox(height: 8),

          WayhunterButton.secondary(
            label: 'Back to details',
            onPressed: _busy || _submittedForReview ? null : _edit,
          ),
        ],
      ),
    ),
  );

  Widget _submissionLoadingPage() => const SafeArea(
    child: Center(
      child: Padding(
        padding: EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: AuthBlue.blue),
            SizedBox(height: 20),
            Text(
              'Sending for admin review',
              style: TextStyle(
                color: AuthBlue.navy,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            SizedBox(height: 8),
            Text(
              'Please wait while the server verifies your place and evidence.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AuthBlue.navy),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _pendingReviewPage() => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Back to Hunter',
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.arrow_back_rounded),
                style: IconButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: const Color(0xFF0755A5),
                ),
              ),

              Expanded(
                child: Center(
                  child: Image.asset(
                    'assets/images/branding/wayhunter_logo.png',
                    width: 155,
                    height: 80,
                    fit: BoxFit.contain,
                  ),
                ),
              ),

              IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.close_rounded),
                style: IconButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: const Color(0xFF0755A5),
                ),
              ),
            ],
          ),

          const SizedBox(height: 8),

          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 15,
                children: [
                  const Text(
                    'DISCOVERY JOURNAL',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Color(0xFFB8860B),
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.6,
                    ),
                  ),

                  GameImperialMotion(
                    builder: (animation) => AnimatedBuilder(
                      animation: animation,
                      builder: (context, child) => Container(
                        padding: const EdgeInsets.all(1.6),
                        decoration: BoxDecoration(
                          borderRadius: GameImperial.radius,
                          gradient: SweepGradient(
                            transform: GradientRotation(
                              animation.value * 6.283185,
                            ),
                            colors: const [
                              Color(0xFF0755A5),
                              Color(0xFF7BD3FF),
                              Color(0xFFFFD77D),
                              Color(0xFF0755A5),
                            ],
                          ),
                        ),
                        child: child,
                      ),

                      child: Container(
                        padding: const EdgeInsets.all(23),
                        decoration: BoxDecoration(
                          borderRadius: GameImperial.radius,
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              Color(0xFF071C3E),
                              Color(0xFF103F77),
                              Color(0xFF0866AA),
                            ],
                          ),
                        ),
                        child: Column(
                          children: [
                            const SizedBox(height: 6),

                            SizedBox.square(
                              dimension: 105,
                              child: GameImperialMotion(
                                builder: (motion) => AnimatedBuilder(
                                  animation: motion,
                                  builder: (context, child) => Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      Transform.scale(
                                        scale: .8 + motion.value * .2,
                                        child: Container(
                                          width: 100,
                                          height: 100,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: const Color(0xFFFFD77D),
                                            ),
                                          ),
                                        ),
                                      ),

                                      Container(
                                        width: 78,
                                        height: 78,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          gradient: const LinearGradient(
                                            colors: [
                                              Color(0xFFFFE8A5),
                                              Color(0xFFD5A33C),
                                              Color(0xFF996719),
                                            ],
                                          ),
                                          border: Border.all(
                                            color: const Color(0xFFFFE6A0),
                                            width: 2,
                                          ),
                                        ),
                                        child: const Icon(
                                          Icons.schedule_rounded,
                                          color: Colors.white,
                                          size: 43,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),

                            const SizedBox(height: 17),

                            const Text(
                              'Discovery Submitted!',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 24,
                                fontWeight: FontWeight.w900,
                                height: 1.2,
                              ),
                            ),

                            const SizedBox(height: 12),

                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0x22FFD77D),
                                borderRadius: BorderRadius.circular(30),
                                border: Border.all(
                                  color: const Color(0xFFFFD77D),
                                ),
                              ),
                              child: const Text(
                                'PENDING ADMIN REVIEW',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Color(0xFFFFD77D),
                                  fontSize: 10,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: .7,
                                ),
                              ),
                            ),

                            const SizedBox(height: 15),

                            const Text(
                              'The server accepted your discovery. Its status will update after an Admin reviews it.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Color(0xFFD0E6FF),
                                fontSize: 12,
                                height: 1.6,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  GameImperialCard(
                    padding: const EdgeInsets.all(17),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 17,
                      children: [
                        const Text(
                          'Submission Progress',
                          style: TextStyle(
                            color: Color(0xFF09274F),
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                          ),
                        ),

                        _pendingProgressRow(
                          icon: Icons.check_circle_outline,
                          title: 'Discovery submitted',
                          subtitle: 'Accepted by the server',
                          color: const Color(0xFF16865C),
                        ),

                        _pendingProgressRow(
                          icon: Icons.schedule_rounded,
                          title: 'Awaiting Admin review',
                          subtitle: 'Your discovery is pending',
                          color: const Color(0xFFB8860B),
                        ),

                        _pendingProgressRow(
                          icon: Icons.radio_button_unchecked,
                          title: 'Admin decision',
                          subtitle: 'Not available yet',
                          color: const Color(0xFF8295AD),
                        ),
                      ],
                    ),
                  ),

                  Container(
                    padding: const EdgeInsets.all(13),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF8E7),
                      borderRadius: GameImperial.radius,
                      border: Border.all(color: const Color(0xFFD9BC73)),
                    ),
                    child: const Row(
                      children: [
                        Icon(
                          Icons.info_outline_rounded,
                          color: Color(0xFFB8860B),
                        ),

                        SizedBox(width: 10),

                        Expanded(
                          child: Text(
                            'You can follow your submission status in My Hunts.',
                            style: TextStyle(
                              color: Color(0xFF526D8B),
                              fontSize: 12,
                              height: 1.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),

          WayhunterButton.primary(
            label: 'View My Discoveries',
            onPressed: () =>
                Navigator.of(context).pushNamed<void>(AppRoutes.myHunts),
          ),

          const SizedBox(height: 9),

          WayhunterButton.secondary(
            label: 'Back to Hunter',
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ],
      ),
    ),
  );

  Widget _pendingProgressRow({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
  }) {
    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: color.withValues(alpha: .1),
            borderRadius: BorderRadius.circular(13),
          ),
          child: Icon(icon, color: color, size: 24),
        ),

        const SizedBox(width: 12),

        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: Color(0xFF09274F),
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                ),
              ),

              const SizedBox(height: 5),

              Text(
                subtitle,
                style: TextStyle(
                  color: color,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => HunterBluePage(
    child: PopScope<void>(
      canPop: !_busy && _review == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_busy && _review != null) _edit();
      },
      child: _submittedForReview
          ? _pendingReviewPage()
          : _submitting
          ? _submissionLoadingPage()
          : switch (_review) {
              final input? => KeyedSubtree(
                key: const ValueKey('submission-review'),
                child: _submissionReviewPage(input),
              ),
              null => _formPage(),
            },
    ),
  );
}
