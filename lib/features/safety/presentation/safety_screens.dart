import 'dart:io';

import 'package:flutter/material.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_royal_gold.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:wayhunter_mobile/app/bootstrap/foundation_services.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/services/device_interfaces.dart';
import 'package:wayhunter_mobile/features/auth/presentation/auth_visuals.dart';
import 'package:wayhunter_mobile/features/safety/data/trip_hazards_api.dart';
import 'package:wayhunter_mobile/features/safety/domain/hazard_warning.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/trip_plan_widgets.dart';
import 'package:wayhunter_mobile/shared/domain/models/navigation_refs.dart';

const tripSafetyRoute = 'traveller.activeTrip.safety';
const tripHazardDetailsRoute = 'traveller.activeTrip.safety.details';

class HazardDetailsArgs {
  const HazardDetailsArgs({required this.plan, required this.warning});
  final TripPlanRef plan;
  final HazardWarning warning;
}

class TripSafetyScreen extends StatefulWidget {
  const TripSafetyScreen({super.key, required this.plan, required this.api});

  final TripPlanRef plan;
  final TripHazardsApi api;

  @override
  State<TripSafetyScreen> createState() => _TripSafetyScreenState();
}

class _TripSafetyScreenState extends State<TripSafetyScreen> {
  static const _hazardTypes = [
    'Road blocked',
    'Accident',
    'Flooding',
    'Landslide',
    'Other hazard',
  ];

  final _description = TextEditingController();
  final _picker = ImagePicker();
  FoundationServices? _services;
  String _hazardType = _hazardTypes.first;
  LocationSample? _location;
  XFile? _photo;
  DateTime? _photoCapturedAt;
  String? _message;
  bool _locationBusy = false;
  bool _cameraBusy = false;
  bool _submitting = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _services ??= FoundationServices.of(context);
  }

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  Future<void> _readLocation() async {
    if (_locationBusy) return;
    final services = _services!;
    setState(() {
      _locationBusy = true;
      _message = null;
    });
    try {
      var permission = await services.permissions.check(
        DevicePermission.location,
      );
      if (permission != DevicePermissionStatus.granted) {
        permission = await services.permissions.request(
          DevicePermission.location,
        );
      }
      if (permission != DevicePermissionStatus.granted) {
        throw const LocationReadException(LocationFailure.permissionDenied);
      }
      final location = await services.location.read();
      if (mounted) setState(() => _location = location);
    } on LocationReadException catch (error) {
      if (mounted) {
        setState(() {
          _message = switch (error.reason) {
            LocationFailure.serviceDisabled =>
              'Turn on location services and try again.',
            LocationFailure.permissionDenied =>
              'Allow location access to attach the hazard location.',
            LocationFailure.timedOut => 'Location took too long. Try again.',
            LocationFailure.unavailable =>
              'Current location is unavailable on this device.',
          };
        });
      }
    } on DeviceUnavailableException {
      if (mounted) {
        setState(() => _message = 'Current location is unavailable.');
      }
    } finally {
      if (mounted) setState(() => _locationBusy = false);
    }
  }

  Future<void> _capturePhoto() async {
    if (_cameraBusy) return;
    setState(() {
      _cameraBusy = true;
      _message = null;
    });
    try {
      final photo = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 85,
        maxWidth: 1920,
      );
      if (photo != null && mounted) {
        setState(() {
          _photo = photo;
          _photoCapturedAt = DateTime.now().toUtc();
        });
      }
    } on PlatformException catch (error) {
      if (mounted) {
        setState(() {
          _message = error.code == 'camera_access_denied'
              ? 'Camera permission is denied. Allow Camera access in Android settings.'
              : 'Camera could not open on this device.';
        });
      }
    } catch (_) {
      if (mounted) setState(() => _message = 'Camera could not open.');
    } finally {
      if (mounted) setState(() => _cameraBusy = false);
    }
  }

  Future<void> _submit() async {
    final location = _location;
    final photo = _photo;
    final details = _description.text.trim();
    if (_submitting || location == null || photo == null || details.isEmpty) {
      setState(
        () => _message =
            'Add the hazard details, location and a live camera photo.',
      );
      return;
    }
    setState(() {
      _submitting = true;
      _message = null;
    });
    try {
      final bytes = await photo.readAsBytes();
      final warning = await widget.api.reportWithPhoto(
        tripPlanId: widget.plan.id,
        latitude: location.latitude,
        longitude: location.longitude,
        description: '$_hazardType: $details',
        jpegBytes: bytes,
      );
      if (!mounted) return;
      Navigator.of(context).pop(warning);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _message = switch (error.kind) {
          ApiError.unauthorized =>
            'Sign in again before submitting this report.',
          ApiError.forbidden => 'You no longer have access to this trip.',
          ApiError.notFound => 'This trip could not be found.',
          ApiError.conflict =>
            error.apiMessage ??
                'This report conflicts with the current trip or hazard status. Refresh and try again.',
          ApiError.unavailable || ApiError.server =>
            'Private photo upload or report storage is unavailable. Nothing was submitted; try again later.',
          ApiError.network || ApiError.timeout =>
            'Could not reach the report service. Check your connection and retry.',
          ApiError.rejected =>
            error.apiMessage ??
                'The server rejected the report (HTTP ${error.statusCode ?? 'unknown'}). Check the report details and retry.',
          ApiError.invalidResponse =>
            'The server response could not be read (HTTP ${error.statusCode ?? 'unknown'}). Retry the report.',
        };
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => _message = 'The report could not be submitted. Please retry.',
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  String get _locationLabel => _location == null
      ? 'Tap to detect current location'
      : 'Location captured · ±${_location!.accuracyMeters.round()} m';

  Widget _premiumHazardHeader() {
    return Row(
      children: [
        IconButton(
          tooltip: 'Back',
          onPressed: _submitting
              ? null
              : () => Navigator.of(context).maybePop(),
          style: IconButton.styleFrom(
            backgroundColor: Colors.white,
            foregroundColor: AuthBlue.blue,
          ),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        Expanded(
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: .9, end: 1),
            duration: !ImperialDesign.motionEnabled(context)
                ? Duration.zero
                : const Duration(milliseconds: 600),
            curve: Curves.easeOutCubic,
            builder: (context, value, child) {
              return Transform.scale(scale: value, child: child);
            },
            child: Image.asset(
              'assets/images/branding/wayhunter_logo.png',
              height: 92,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.high,
              semanticLabel: 'WAYHUNTER',
            ),
          ),
        ),
        const SizedBox(width: 48),
      ],
    );
  }

  Widget _hazardCard(Widget child) {
    return RoyalGoldEffect(
      mode: RoyalGoldMode.frame,
      child: _imperialHazardCardContent(child),
    );
  }

  Widget _imperialHazardCardContent(Widget child) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: ImperialDesign.cardRadius,
        border: Border.all(color: ImperialDesign.sapphire),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1710469C),
            blurRadius: 14,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _hazardEntry(Widget child, int milliseconds) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: !ImperialDesign.motionEnabled(context)
          ? Duration.zero
          : Duration(milliseconds: milliseconds),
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

  Widget _hazardLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: const TextStyle(
          color: AuthBlue.navy,
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  InputDecoration _hazardInput({String? hint, IconData? icon}) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFF64748B), fontSize: 14),
      prefixIcon: icon == null ? null : Icon(icon, color: AuthBlue.blue),
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.all(15),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: const BorderSide(color: ImperialDesign.sapphire),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: const BorderSide(color: AuthBlue.blue, width: 1.6),
      ),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(15)),
    );
  }

  ButtonStyle _hazardPrimary() {
    return FilledButton.styleFrom(
      backgroundColor: const Color(0xFF0866CC),
      foregroundColor: Colors.white,
      minimumSize: const Size.fromHeight(55),
      textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: ImperialDesign.sapphire, width: 1.3),
      ),
    );
  }

  Widget _hazardDetailsCard() {
    return _hazardCard(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _SafetySectionTitle(
            icon: Icons.warning_amber_rounded,
            title: 'Hazard details',
          ),

          const SizedBox(height: 17),

          _hazardLabel('Hazard type'),

          DropdownButtonFormField<String>(
            initialValue: _hazardType,
            isExpanded: true,
            dropdownColor: Colors.white,
            style: const TextStyle(
              color: AuthBlue.navy,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
            decoration: _hazardInput(icon: Icons.warning_amber_rounded),
            items: [
              for (final type in _hazardTypes)
                DropdownMenuItem(value: type, child: Text(type)),
            ],
            onChanged: _submitting
                ? null
                : (value) {
                    if (value != null) {
                      setState(() => _hazardType = value);
                    }
                  },
          ),

          const SizedBox(height: 18),

          _hazardLabel('Describe the hazard'),

          TextField(
            controller: _description,
            enabled: !_submitting,
            onChanged: (_) => setState(() {}),
            minLines: 3,
            maxLines: 5,
            maxLength: 1000,
            style: const TextStyle(
              color: AuthBlue.navy,
              fontSize: 16,
              height: 1.5,
            ),
            decoration: _hazardInput(hint: 'Tell travellers what happened...'),
          ),
        ],
      ),
    );
  }

  Widget _hazardLocationCard() {
    final location = _location;

    return _hazardCard(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _SafetySectionTitle(
            icon: Icons.my_location_rounded,
            title: 'Hazard location',
          ),

          const SizedBox(height: 12),

          Container(
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: const Color(0xFFEAF4FF),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: ImperialDesign.sapphire),
            ),
            child: Row(
              children: [
                Icon(
                  location == null
                      ? Icons.location_searching_rounded
                      : Icons.check_circle_rounded,
                  color: location == null
                      ? AuthBlue.blue
                      : const Color(0xFF16865C),
                  size: 31,
                ),

                const SizedBox(width: 11),

                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        location == null
                            ? 'Current GPS location'
                            : 'Location captured',
                        style: const TextStyle(
                          color: AuthBlue.navy,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),

                      const SizedBox(height: 4),

                      Text(
                        location == null
                            ? 'Detect your actual location'
                            : '${location.latitude.toStringAsFixed(5)}, '
                                  '${location.longitude.toStringAsFixed(5)}',
                        style: const TextStyle(
                          color: Color(0xFF48617E),
                          fontSize: 13,
                        ),
                      ),

                      if (location != null)
                        Text(
                          _locationLabel,
                          style: const TextStyle(
                            color: Color(0xFF16865C),
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          OutlinedButton.icon(
            onPressed: _locationBusy || _submitting ? null : _readLocation,
            icon: _locationBusy
                ? const SizedBox.square(
                    dimension: 19,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.my_location_rounded),
            label: Text(
              _locationBusy
                  ? 'Detecting location...'
                  : location == null
                  ? 'Detect Current Location'
                  : 'Refresh Location',
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: ImperialDesign.blue,
              backgroundColor: const Color(0xFFEAF3FF),
              minimumSize: const Size.fromHeight(50),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              textStyle: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
              side: const BorderSide(
                color: ImperialDesign.sapphire,
                width: 1.2,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _hazardEvidenceCard() {
    final photo = _photo;
    final captured = _photoCapturedAt;

    return _hazardCard(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _SafetySectionTitle(
            icon: Icons.photo_camera_outlined,
            title: 'Photo evidence',
          ),

          const SizedBox(height: 7),

          const Text(
            'Live camera photo required',
            style: TextStyle(color: Color(0xFF64748B), fontSize: 13),
          ),

          const SizedBox(height: 13),

          ClipRRect(
            borderRadius: BorderRadius.circular(17),
            child: Container(
              height: 175,
              color: const Color(0xFFF0F7FF),
              child: photo != null
                  ? Image.file(
                      File(photo.path),
                      fit: BoxFit.cover,
                      width: double.infinity,
                      errorBuilder: (context, error, stack) {
                        return const Center(
                          child: Text('Photo preview unavailable'),
                        );
                      },
                    )
                  : const Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.add_a_photo_outlined,
                          color: AuthBlue.blue,
                          size: 43,
                        ),

                        SizedBox(height: 10),

                        Text(
                          'Capture hazard photo',
                          style: TextStyle(
                            color: AuthBlue.navy,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),

                        SizedBox(height: 5),

                        Text(
                          'Your photo will appear here',
                          style: TextStyle(
                            color: Color(0xFF64748B),
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
            ),
          ),

          if (captured != null) ...[
            const SizedBox(height: 9),

            Text(
              'Captured: ${captured.toLocal()}',
              style: const TextStyle(
                color: Color(0xFF16865C),
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],

          const SizedBox(height: 12),

          _HazardImperialButton(
            child: FilledButton.icon(
              onPressed: _cameraBusy || _submitting ? null : _capturePhoto,
              icon: const Icon(Icons.photo_camera_outlined, size: 23),
              label: Text(
                _cameraBusy
                    ? 'Opening camera...'
                    : photo == null
                    ? 'Open Camera'
                    : 'Retake Photo',
              ),
              style: _hazardPrimary(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _hazardApprovalNotice() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFF4F9FF), Color(0xFFFFF9E9)],
        ),
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: ImperialDesign.sapphire),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.admin_panel_settings_outlined,
            color: AuthBlue.blue,
            size: 29,
          ),

          SizedBox(width: 11),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Admin verification',
                  style: TextStyle(
                    color: AuthBlue.navy,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),

                SizedBox(height: 5),

                Text(
                  'Your live photo is uploaded privately. '
                  'The report becomes a public route warning '
                  'only after Admin verification.',
                  style: TextStyle(
                    color: Color(0xFF48617E),
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canSubmit =
        !_submitting &&
        !_locationBusy &&
        !_cameraBusy &&
        _location != null &&
        _photo != null &&
        _description.text.trim().isNotEmpty &&
        widget.api.isCurrentAccount;

    return PopScope(
      canPop: !_submitting,
      child: AuthBlueBackground(
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 2, 12, 5),
                child: _premiumHazardHeader(),
              ),

              Expanded(
                child: ListView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 20),
                  children: [
                    _hazardEntry(
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 48,
                                height: 48,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFFE9E9),
                                  borderRadius: BorderRadius.circular(15),
                                  border: Border.all(
                                    color: const Color(0xFFF0B8B8),
                                  ),
                                ),
                                child: const Icon(
                                  Icons.warning_amber_rounded,
                                  color: Color(0xFFC74646),
                                  size: 29,
                                ),
                              ),

                              const SizedBox(width: 11),

                              const Expanded(
                                child: Text(
                                  'Report Hazard',
                                  style: TextStyle(
                                    color: AuthBlue.navy,
                                    fontSize: 28,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 9),

                          const Text(
                            'Help other travellers stay safe.',
                            style: TextStyle(
                              color: Color(0xFF48617E),
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      400,
                    ),

                    const SizedBox(height: 17),

                    _hazardEntry(_hazardDetailsCard(), 500),

                    const SizedBox(height: 13),

                    _hazardEntry(_hazardLocationCard(), 600),

                    const SizedBox(height: 13),

                    _hazardEntry(_hazardEvidenceCard(), 700),

                    const SizedBox(height: 13),

                    _hazardCard(
                      const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _SafetySectionTitle(
                            icon: Icons.info_outline_rounded,
                            title: 'Route warnings cannot be confirmed',
                          ),
                          SizedBox(height: 8),
                          Text(
                            'This report form does not confirm current route conditions. '
                            'An empty warning list is not confirmation that the route has no hazards. '
                            'Follow official road warnings.',
                            style: TextStyle(
                              color: Color(0xFF48617E),
                              fontSize: 14,
                              height: 1.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 13),
                    _hazardApprovalNotice(),

                    if (_message case final message?) ...[
                      const SizedBox(height: 12),

                      Container(
                        padding: const EdgeInsets.all(13),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFEEEE),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          message,
                          style: const TextStyle(
                            color: Color(0xFFB42335),
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              Container(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(23)),
                  boxShadow: [
                    BoxShadow(
                      color: Color(0x1910469C),
                      blurRadius: 15,
                      offset: Offset(0, -4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_submitting) ...[
                      const LinearProgressIndicator(color: AuthBlue.blue),
                      const SizedBox(height: 10),
                    ],

                    _HazardImperialButton(
                      child: FilledButton.icon(
                        onPressed: canSubmit ? _submit : null,
                        icon: const Icon(Icons.send_rounded, size: 22),
                        label: Text(
                          _submitting
                              ? 'Uploading report...'
                              : 'Submit Hazard Report',
                        ),
                        style: _hazardPrimary(),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SafetySectionTitle extends StatelessWidget {
  const _SafetySectionTitle({required this.icon, required this.title});
  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 22, color: AuthBlue.blue),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          title,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            fontSize: 19,
            color: AuthBlue.navy,
            fontWeight: FontWeight.w900,
          ),
        ),
      ),
    ],
  );
}

class TripHazardDetailsScreen extends StatelessWidget {
  const TripHazardDetailsScreen({super.key, required this.args});
  final HazardDetailsArgs args;

  @override
  Widget build(BuildContext context) {
    final warning = args.warning;
    return TripContent(
      title: 'Hazard details',
      children: [
        Text(
          warning.status.label,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        Text(
          warning.description?.isNotEmpty == true
              ? warning.description!
              : 'No description supplied.',
        ),
        Text(
          'Photo evidence: ${warning.hasPhotoEvidence ? 'Available' : 'Not available'}',
        ),
        Text('Photo captured: ${warning.photoCapturedAtUtc.toLocal()}'),
        Text('Reported by server: ${warning.reportedAtUtc.toLocal()}'),
        Text('Warning expires: ${warning.expiresAtUtc.toLocal()}'),
        if (warning.verifiedAtUtc case final verified?)
          Text('Verified: ${verified.toLocal()}'),
        if (warning.resolvedAtUtc case final resolved?)
          Text('Resolved: ${resolved.toLocal()}'),
        if (warning.latitude != null && warning.longitude != null)
          const Text('Hazard location is supplied by the server.'),
        const Text(
          'The 24-hour warning window is based on the server report timestamp. Verification state is shown only as returned by the server.',
        ),
      ],
    );
  }
}

class _HazardImperialButton extends StatelessWidget {
  const _HazardImperialButton({required this.child});

  final FilledButton child;

  @override
  Widget build(BuildContext context) {
    if (child.onPressed == null) {
      return child;
    }

    return RoyalGoldEffect(
      mode: RoyalGoldMode.button,
      radius: 14,
      child: child,
    );
  }
}
