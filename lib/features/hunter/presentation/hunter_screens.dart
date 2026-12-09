import 'package:wayhunter_mobile/features/games/presentation/game_imperial_ui.dart';
import 'package:wayhunter_mobile/core/services/device_interfaces.dart';
import 'package:geocoding/geocoding.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' as mapbox;
import 'package:wayhunter_mobile/app/bootstrap/foundation_services.dart';
import 'package:wayhunter_mobile/app/router/app_routes.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/theme/wayhunter_tokens.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_controls.dart';

import 'package:wayhunter_mobile/core/widgets/wayhunter_states.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_surface.dart';
import 'package:wayhunter_mobile/features/auth/presentation/auth_visuals.dart';
import 'package:wayhunter_mobile/features/hunter/data/hunter_preview_drafts.dart';
import 'package:wayhunter_mobile/features/hunter/domain/hunter_history.dart';
import 'package:wayhunter_mobile/features/profile/presentation/account_read_panel.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/mapbox_route_renderer.dart';
import 'package:wayhunter_mobile/shared/presentation/person2_content.dart';

const hunterAddNewPlaceRoute = 'hunter.addNewPlace';

class HunterBluePage extends StatelessWidget {
  const HunterBluePage({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => AuthBlueBackground(
    child: Theme(
      data: Theme.of(context).copyWith(
        colorScheme: Theme.of(context).colorScheme.copyWith(
          primary: AuthBlue.blue,
          secondary: AuthBlue.blue,
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: AuthBlue.blue,
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(48),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: AuthBlue.navy,
            side: const BorderSide(color: AuthBlue.blue),
            minimumSize: const Size.fromHeight(46),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 11,
          ),
          fillColor: Colors.white.withValues(alpha: .82),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: AuthBlue.blue, width: 2),
          ),
        ),
      ),
      child: child,
    ),
  );
}

class HunterHomeScreen extends StatefulWidget {
  const HunterHomeScreen({
    super.key,
    this.loadPlaces,
    this.location,
    this.permissions,
  });

  final Future<List<ApprovedHunterPlace>> Function()? loadPlaces;
  final CurrentLocation? location;
  final DevicePermissions? permissions;

  @override
  State<HunterHomeScreen> createState() => _HunterHomeScreenState();
}

class _HunterHomeScreenState extends State<HunterHomeScreen>
    with WidgetsBindingObserver {
  static const _districts = <String>[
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

  Future<List<ApprovedHunterPlace>>? _places;

  LocationSample? _position;
  String? _district;
  String? _locationError;

  Timer? _trackingTimer;

  bool _reading = false;
  bool _trackingActive = true;
  bool _districtLoading = false;

  int _trackingGeneration = 0;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addObserver(this);

    _places = widget.loadPlaces?.call();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _startTracking();
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _trackingActive = true;
      _startTracking();
    } else {
      _trackingActive = false;
      _trackingGeneration++;
      _trackingTimer?.cancel();

      if (mounted) {
        setState(() {
          _position = null;
          _district = null;
          _districtLoading = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _trackingActive = false;
    _trackingGeneration++;

    WidgetsBinding.instance.removeObserver(this);
    _trackingTimer?.cancel();

    super.dispose();
  }

  String _normalizeDistrict(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');

  bool _matchesDistrict(String value, String district) {
    final label = _normalizeDistrict(value);
    final expected = _normalizeDistrict(district);

    return label == expected || label == '${expected}district';
  }

  List<ApprovedHunterPlace> _districtPlaces(List<ApprovedHunterPlace> places) {
    final district = _district;

    if (district == null || _position == null) {
      return const [];
    }

    return places
        .where((place) => _matchesDistrict(place.district, district))
        .toList(growable: false);
  }

  Future<void> _reload() async {
    final load = widget.loadPlaces;

    if (load == null || !mounted) return;

    setState(() {
      _places = load();
    });
  }

  void _startTracking() {
    _trackingTimer?.cancel();

    if (!mounted || !_trackingActive) return;

    unawaited(_readGps(requestPermission: true));

    _trackingTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (!mounted || !_trackingActive) return;

      unawaited(_readGps());
    });
  }

  bool _trackingCurrent(int generation) =>
      mounted && _trackingActive && generation == _trackingGeneration;

  Future<void> _readGps({bool requestPermission = false}) async {
    if (!mounted || !_trackingActive || _reading) return;

    final permissions = widget.permissions;
    final location = widget.location;

    if (permissions == null || location == null) {
      setState(() {
        _position = null;
        _district = null;
        _locationError = 'Location services are unavailable.';
      });
      return;
    }

    final generation = _trackingGeneration;

    setState(() {
      _reading = true;
      _locationError = null;
    });

    try {
      var permission = await permissions
          .check(DevicePermission.location)
          .timeout(const Duration(seconds: 3));

      if (!_trackingCurrent(generation)) return;

      if (permission == DevicePermissionStatus.denied && requestPermission) {
        permission = await permissions.request(DevicePermission.location);
      }

      if (!_trackingCurrent(generation)) return;

      if (permission != DevicePermissionStatus.granted) {
        throw StateError('Allow location access to use Location Hunter.');
      }

      final sample = await location.read().timeout(const Duration(seconds: 8));

      if (!_trackingCurrent(generation)) return;

      if (!sample.latitude.isFinite ||
          !sample.longitude.isFinite ||
          sample.latitude.abs() > 90 ||
          sample.longitude.abs() > 180) {
        throw StateError('Invalid GPS location.');
      }

      final age = DateTime.now().difference(sample.capturedAt);

      if (age > const Duration(seconds: 60)) {
        throw StateError('Waiting for a fresh GPS location.');
      }

      setState(() {
        _position = sample;
        _district = null;
        _districtLoading = true;
        _locationError = null;
      });

      await _resolveDistrict(sample, generation);
    } catch (error) {
      if (!_trackingCurrent(generation)) return;

      setState(() {
        _position = null;
        _district = null;
        _districtLoading = false;

        _locationError = error is StateError
            ? error.message
            : 'GPS is unavailable. Check your location settings.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _reading = false;
        });
      }
    }
  }

  Future<void> _resolveDistrict(LocationSample sample, int generation) async {
    try {
      final results = await Geocoding()
          .placemarkFromCoordinates(sample.latitude, sample.longitude)
          .timeout(const Duration(seconds: 8));

      if (!_trackingCurrent(generation)) return;

      final first = results.isEmpty ? null : results.first;

      if (first?.isoCountryCode?.toUpperCase() != 'LK') {
        throw StateError('Could not verify a location inside Sri Lanka.');
      }

      final labels = [
        first?.subAdministrativeArea,
        first?.administrativeArea,
        first?.locality,
        first?.subLocality,
      ];

      final found = _districts
          .where(
            (district) => labels.any(
              (label) => label != null && _matchesDistrict(label, district),
            ),
          )
          .firstOrNull;

      if (found == null) {
        throw StateError('Your current district could not be identified.');
      }

      if (!_trackingCurrent(generation)) return;

      setState(() {
        _district = found;
        _districtLoading = false;
        _locationError = null;
      });
    } catch (error) {
      if (!_trackingCurrent(generation)) return;

      setState(() {
        _district = null;
        _districtLoading = false;

        _locationError = error is StateError
            ? error.message
            : 'District verification unavailable. Retrying automatically.';
      });
    }
  }

  static const _eliteNavy = Color(0xFF09274F);
  static const _eliteBlue = Color(0xFF0759B5);
  static const _eliteGold = Color(0xFFC89A35);
  static const _eliteMuted = Color(0xFF526D8B);

  // ==========================================
  // ANIMATED HUNTER RADAR
  // ==========================================

  Widget _eliteRadar({double size = 65}) {
    return SizedBox.square(
      dimension: size,
      child: GameImperialMotion(
        builder: (animation) => AnimatedBuilder(
          animation: animation,
          builder: (context, child) =>
              CustomPaint(painter: _EliteHunterRadarPainter(animation.value)),
        ),
      ),
    );
  }

  // ==========================================
  // OFFICIAL LOGO AND HUNTER HEADER
  // ==========================================

  Widget _eliteHeader() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Image.asset(
            'assets/images/branding/wayhunter_logo.png',
            width: 138,
            height: 70,
            fit: BoxFit.contain,
          ),
        ),

        const SizedBox(height: 3),

        Row(
          children: [
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'DISCOVER THE UNKNOWN',
                    style: TextStyle(
                      color: _eliteBlue,
                      fontSize: 9,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.6,
                    ),
                  ),

                  SizedBox(height: 5),

                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: 'Hunter ',
                          style: TextStyle(color: _eliteNavy),
                        ),
                        TextSpan(
                          text: 'Radar',
                          style: TextStyle(color: _eliteGold),
                        ),
                      ],
                    ),
                    style: TextStyle(
                      fontSize: 27,
                      fontWeight: FontWeight.w900,
                      height: 1.1,
                      letterSpacing: -.7,
                    ),
                  ),

                  SizedBox(height: 5),

                  Text(
                    'Real discoveries. Real locations.',
                    style: TextStyle(
                      color: _eliteMuted,
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(width: 8),

            _eliteRadar(),
          ],
        ),
      ],
    );
  }

  // ==========================================
  // ACTIVE DISTRICT STATUS
  // ==========================================

  Widget _eliteDistrictPanel() {
    final verified = _position != null && _district != null;

    final statusColor = verified
        ? const Color(0xFF6CE8AC)
        : const Color(0xFFFFD780);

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
                Color(0xFF164D8A),
                Color(0xFF73D5FF),
                Color(0xFFF3D17F),
                Color(0xFF2177C7),
                Color(0xFF164D8A),
              ],
            ),
          ),
          child: child,
        ),

        child: Container(
          padding: const EdgeInsets.fromLTRB(13, 11, 13, 10),
          decoration: BoxDecoration(
            borderRadius: GameImperial.radius,
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF071C3E), Color(0xFF103A70), Color(0xFF0A5186)],
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF174A7D),
                      border: Border.all(color: const Color(0xFF6ABFFF)),
                    ),
                    child: const Icon(
                      Icons.my_location_rounded,
                      color: Color(0xFFA8E0FF),
                      size: 23,
                    ),
                  ),

                  const SizedBox(width: 11),

                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'ACTIVE HUNTING DISTRICT',
                          style: TextStyle(
                            color: Color(0xFFA8CBE9),
                            fontSize: 9,
                            letterSpacing: .8,
                            fontWeight: FontWeight.w800,
                          ),
                        ),

                        const SizedBox(height: 4),

                        Text(
                          _district ??
                              (_districtLoading
                                  ? 'Identifying...'
                                  : 'Location pending'),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            height: 1.1,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                  ),

                  if (verified)
                    GameImperialMotion(
                      builder: (pulse) => AnimatedBuilder(
                        animation: pulse,
                        builder: (context, child) => Opacity(
                          opacity: .5 + pulse.value * .5,
                          child: child,
                        ),
                        child: Column(
                          children: [
                            Icon(
                              Icons.sensors_rounded,
                              color: statusColor,
                              size: 22,
                            ),
                            Text(
                              'GPS ACTIVE',
                              style: TextStyle(
                                color: statusColor,
                                fontSize: 8,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    IconButton(
                      tooltip: 'Retry location',
                      onPressed: _reading
                          ? null
                          : () => _readGps(requestPermission: true),
                      color: statusColor,
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                ],
              ),

              const SizedBox(height: 8),

              const Divider(height: 1, color: Color(0xFF355A84)),

              const SizedBox(height: 8),

              Row(
                children: [
                  const Icon(
                    Icons.lock_outline_rounded,
                    color: Color(0xFF9BD9FF),
                    size: 14,
                  ),

                  const SizedBox(width: 5),

                  Expanded(
                    child: Text(
                      verified
                          ? 'GPS-locked territory'
                          : 'Waiting for verification',
                      style: const TextStyle(
                        color: Color(0xFFD4E6FF),
                        fontSize: 10,
                      ),
                    ),
                  ),

                  Icon(
                    verified
                        ? Icons.verified_user_outlined
                        : Icons.location_searching_rounded,
                    color: statusColor,
                    size: 15,
                  ),

                  const SizedBox(width: 4),

                  Text(
                    verified ? 'Verified' : 'Pending',
                    style: TextStyle(
                      color: statusColor,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================
  // ACTUAL APPROVED DISCOVERY COUNT
  // ==========================================

  Widget _eliteDiscoveryCard() {
    return FutureBuilder<List<ApprovedHunterPlace>>(
      future: _places,
      builder: (context, snapshot) {
        final places = _districtPlaces(
          snapshot.data ?? const <ApprovedHunterPlace>[],
        );

        final available =
            _position != null &&
            _district != null &&
            !snapshot.hasError &&
            widget.loadPlaces != null &&
            snapshot.connectionState == ConnectionState.done;

        final target = available ? places.length : 0;

        return GameImperialCard(
          padding: const EdgeInsets.all(10),
          child: InkWell(
            onTap: _reload,
            borderRadius: GameImperial.radius,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.explore_outlined, color: _eliteBlue, size: 23),
                    Spacer(),
                    Icon(Icons.refresh_rounded, size: 14, color: _eliteMuted),
                  ],
                ),

                const SizedBox(height: 5),

                if (available)
                  TweenAnimationBuilder<double>(
                    tween: Tween<double>(end: target.toDouble()),
                    duration: MediaQuery.of(context).disableAnimations
                        ? Duration.zero
                        : const Duration(milliseconds: 500),
                    builder: (context, value, child) => Text(
                      value.round().toString().padLeft(2, '0'),
                      style: const TextStyle(
                        color: _eliteNavy,
                        fontSize: 25,
                        height: 1.1,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  )
                else
                  const Text(
                    '--',
                    style: TextStyle(
                      color: _eliteNavy,
                      fontSize: 25,
                      height: 1.1,
                      fontWeight: FontWeight.w900,
                    ),
                  ),

                const SizedBox(height: 4),

                const Text(
                  'Discoveries',
                  style: TextStyle(
                    color: _eliteNavy,
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                  ),
                ),

                const SizedBox(height: 3),

                Text(
                  snapshot.hasError
                      ? 'Tap to retry'
                      : available
                      ? 'Approved places'
                      : 'Awaiting data',
                  style: const TextStyle(color: _eliteMuted, fontSize: 9),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ==========================================
  // MY HUNTS CARD
  // ==========================================

  Widget _eliteMyHuntsCard() {
    return GameImperialCard(
      padding: const EdgeInsets.all(10),
      child: InkWell(
        borderRadius: GameImperial.radius,
        onTap: () => const AppDestination(AppRoutes.myHunts).open(context),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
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
                    child: const Icon(
                      Icons.auto_stories_outlined,
                      color: _eliteGold,
                      size: 25,
                    ),
                  ),
                ),

                const Spacer(),

                const Icon(
                  Icons.arrow_forward_rounded,
                  color: _eliteBlue,
                  size: 16,
                ),
              ],
            ),

            const SizedBox(height: 10),

            const Text(
              'My Hunts',
              style: TextStyle(
                color: _eliteNavy,
                fontSize: 18,
                height: 1.15,
                fontWeight: FontWeight.w900,
              ),
            ),

            const SizedBox(height: 6),

            const Text(
              'Discovery journal',
              style: TextStyle(color: _eliteMuted, fontSize: 10),
            ),

            const SizedBox(height: 4),

            const Text(
              'View submissions',
              style: TextStyle(
                color: _eliteBlue,
                fontSize: 9,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // LIVE MAP WITH ELITE FRAME
  // ==========================================

  Widget _eliteMap() {
    return Container(
      padding: const EdgeInsets.all(1.5),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: GameImperial.radius,
        gradient: const LinearGradient(
          colors: [Color(0xFF83D6FF), Color(0xFF145EA9), Color(0xFFD2AB51)],
        ),
      ),
      child: ClipRRect(
        borderRadius: GameImperial.radius,
        child: ColoredBox(
          color: _eliteNavy,
          child: Column(
            children: [
              Expanded(
                child: FutureBuilder<List<ApprovedHunterPlace>>(
                  future: _places,
                  builder: (context, snapshot) {
                    return _HunterPlacesMap(
                      position: _position,
                      district: _district,
                      places: _districtPlaces(
                        snapshot.data ?? const <ApprovedHunterPlace>[],
                      ),
                      loading: _reading,
                      unavailable:
                          snapshot.hasError || widget.loadPlaces == null,
                      locationError: _locationError,
                      onRetry: _reading
                          ? null
                          : () => _readGps(requestPermission: true),
                    );
                  },
                ),
              ),

              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.radar_rounded,
                      color: Color(0xFF79CCFF),
                      size: 17,
                    ),

                    const SizedBox(width: 7),

                    Expanded(
                      child: Text(
                        _position != null && _district != null
                            ? 'Live territory tracking'
                            : 'Location verification',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),

                    const Icon(
                      Icons.lock_outline_rounded,
                      color: Color(0xFFF0C96E),
                      size: 16,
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

  // ==========================================
  // START NEW HUNT
  // ==========================================

  Widget _eliteStartHunt() {
    return GameImperialButton(
      label: 'Start a New Hunt',
      icon: const Icon(Icons.add_location_alt_outlined, size: 23),
      onPressed: _position == null || _district == null
          ? null
          : () => const AppDestination(hunterAddNewPlaceRoute).open(context),
    );
  }

  // ==========================================
  // RESPONSIVE ELITE HUNTER SCREEN
  // ==========================================

  @override
  Widget build(BuildContext context) => HunterBluePage(
    child: SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxHeight < 680;

          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(14, compact ? 2 : 6, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: compact ? 8 : 11,
              children: [
                _eliteHeader(),

                _eliteDistrictPanel(),

                SizedBox(height: compact ? 225 : 300, child: _eliteMap()),

                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: _eliteDiscoveryCard()),

                    const SizedBox(width: 10),

                    Expanded(child: _eliteMyHuntsCard()),
                  ],
                ),

                _eliteStartHunt(),

                const Text(
                  'Discover and capture a new place',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: _eliteMuted,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}

// ==========================================
// DECORATIVE RADAR PAINTER
// NOT A REAL POI OR LOCATION DATA SOURCE
// ==========================================

class _EliteHunterRadarPainter extends CustomPainter {
  const _EliteHunterRadarPainter(this.progress);

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide * .46;

    canvas.drawCircle(center, radius, Paint()..color = const Color(0xFF09274F));

    final line = Paint()
      ..color = const Color(0xFF4586B7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8;

    for (final fraction in [.25, .5, .75]) {
      canvas.drawCircle(center, radius * fraction, line);
    }

    canvas.drawLine(
      center.translate(-radius, 0),
      center.translate(radius, 0),
      line,
    );

    canvas.drawLine(
      center.translate(0, -radius),
      center.translate(0, radius),
      line,
    );

    final angle = progress * 6.283185;

    final sweep = Paint()
      ..shader = SweepGradient(
        transform: GradientRotation(angle),
        colors: const [Color(0x0049B7FF), Color(0x0049B7FF), Color(0x6649B7FF)],
        stops: const [0, .78, 1],
      ).createShader(Rect.fromCircle(center: center, radius: radius));

    canvas.drawCircle(center, radius * .94, sweep);

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = const Color(0xFFD4AE53)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    canvas.drawCircle(
      center,
      radius * .1,
      Paint()..color = const Color(0xFFFFD87D),
    );
  }

  @override
  bool shouldRepaint(covariant _EliteHunterRadarPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class _HunterPlacesMap extends StatefulWidget {
  const _HunterPlacesMap({
    required this.position,
    required this.district,
    required this.places,
    required this.loading,
    required this.unavailable,
    required this.locationError,
    required this.onRetry,
  });

  final LocationSample? position;
  final String? district;
  final List<ApprovedHunterPlace> places;

  final bool loading;
  final bool unavailable;

  final String? locationError;
  final VoidCallback? onRetry;

  @override
  State<_HunterPlacesMap> createState() => _HunterPlacesMapState();
}

class _HunterPlacesMapState extends State<_HunterPlacesMap> {
  final bool _supportedPlatform =
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  late final bool _configured =
      _supportedPlatform && configureMapboxAccessToken();

  mapbox.MapboxMap? _map;
  mapbox.CircleAnnotationManager? _gpsMarkers;
  mapbox.PointAnnotationManager? _placeMarkers;

  Timer? _mapTimeout;

  bool _loaded = false;
  bool _updating = false;
  bool _updatePending = false;
  bool _ready = false;

  int _mapGeneration = 0;

  String? _error;

  void _resetMap() {
    _mapGeneration++;
    _mapTimeout?.cancel();

    _map = null;
    _gpsMarkers = null;
    _placeMarkers = null;

    _loaded = false;
    _ready = false;
    _error = null;
  }

  void _startMapTimeout() {
    _mapTimeout?.cancel();

    _mapTimeout = Timer(const Duration(seconds: 15), () {
      if (!mounted || _ready) return;

      setState(() {
        _error = 'Mapbox map loading timed out.';
      });
    });
  }

  bool _currentMap(int generation) =>
      mounted &&
      generation == _mapGeneration &&
      widget.position != null &&
      widget.district != null;

  Future<void> _syncMap() async {
    final map = _map;
    final position = widget.position;
    final generation = _mapGeneration;

    if (!_loaded ||
        map == null ||
        position == null ||
        widget.district == null) {
      return;
    }

    if (_updating) {
      _updatePending = true;
      return;
    }

    _updating = true;

    try {
      final point = mapbox.Point(
        coordinates: mapbox.Position(position.longitude, position.latitude),
      );

      final camera = mapbox.CameraOptions(
        center: point,
        zoom: 12,
        bearing: 0,
        pitch: 0,
      );

      await map.setCamera(camera);

      if (!_currentMap(generation)) return;

      final gps = _gpsMarkers ??= await map.annotations
          .createCircleAnnotationManager();

      if (!_currentMap(generation)) return;

      await gps.deleteAll();

      if (!_currentMap(generation)) return;

      await gps.create(
        mapbox.CircleAnnotationOptions(
          geometry: point,
          circleRadius: 19,
          circleColor: const Color(0xFF58B5FF).toARGB32(),
          circleOpacity: 0.24,
          circleStrokeColor: const Color(0xFF238FFF).toARGB32(),
          circleStrokeWidth: 1.5,
        ),
      );

      if (!_currentMap(generation)) return;

      await gps.create(
        mapbox.CircleAnnotationOptions(
          geometry: point,
          circleRadius: 8,
          circleColor: const Color(0xFF087BFF).toARGB32(),
          circleStrokeColor: Colors.white.toARGB32(),
          circleStrokeWidth: 3,
        ),
      );

      if (!_currentMap(generation)) return;

      final markers = _placeMarkers ??= await map.annotations
          .createPointAnnotationManager();

      if (!_currentMap(generation)) return;

      await markers.deleteAll();

      if (!_currentMap(generation)) return;

      if (widget.places.isNotEmpty) {
        await markers.createMulti([
          for (final place in widget.places)
            mapbox.PointAnnotationOptions(
              geometry: mapbox.Point(
                coordinates: mapbox.Position(
                  place.longitude.toDouble(),
                  place.latitude.toDouble(),
                ),
              ),
              textField: place.name,
              textSize: 12,
              textColor: AuthBlue.navy.toARGB32(),
              textHaloColor: Colors.white.toARGB32(),
              textHaloWidth: 1.5,
            ),
        ]);
      }

      if (!_currentMap(generation)) return;

      _mapTimeout?.cancel();

      setState(() {
        _ready = true;
        _error = null;
      });
    } catch (_) {
      if (!_currentMap(generation)) return;

      setState(() {
        _error = 'Could not update the live map.';
      });
    } finally {
      _updating = false;

      if (mounted && _updatePending) {
        _updatePending = false;
        unawaited(_syncMap());
      }
    }
  }

  @override
  void didUpdateWidget(covariant _HunterPlacesMap oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (widget.position == null || widget.district == null) {
      _resetMap();
      return;
    }

    if (oldWidget.position != widget.position ||
        oldWidget.district != widget.district ||
        !listEquals(oldWidget.places, widget.places)) {
      unawaited(_syncMap());
    }
  }

  @override
  void dispose() {
    _mapGeneration++;
    _mapTimeout?.cancel();

    super.dispose();
  }

  Widget _statusMessage(String message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              widget.loading
                  ? Icons.location_searching_rounded
                  : Icons.location_off_outlined,
              size: 38,
              color: AuthBlue.blue,
            ),

            const SizedBox(height: 10),

            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AuthBlue.navy,
                fontSize: 12,
                height: 1.5,
                fontWeight: FontWeight.w700,
              ),
            ),

            if (widget.loading) ...[
              const SizedBox(height: 12),
              const CircularProgressIndicator(
                color: AuthBlue.blue,
                strokeWidth: 2,
              ),
            ] else if (widget.onRetry != null) ...[
              const SizedBox(height: 10),
              TextButton.icon(
                onPressed: widget.onRetry,
                icon: const Icon(Icons.refresh),
                label: const Text('Retry location'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final position = widget.position;
    final district = widget.district;

    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: ColoredBox(
        color: const Color(0xFFE5F2FF),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (position == null || district == null)
              _statusMessage(
                widget.locationError ?? 'Verifying your live district...',
              )
            else if (!_configured)
              _statusMessage('Mapbox is unavailable in this build.')
            else
              AbsorbPointer(
                child: mapbox.MapWidget(
                  key: ValueKey(district),
                  viewport: mapbox.CameraViewportState(
                    center: mapbox.Point(
                      coordinates: mapbox.Position(
                        position.longitude,
                        position.latitude,
                      ),
                    ),
                    zoom: 12,
                  ),
                  styleUri: mapbox.MapboxStyles.MAPBOX_STREETS,
                  onMapCreated: (map) {
                    _map = map;
                    _startMapTimeout();

                    unawaited(_syncMap());
                  },
                  onMapLoadedListener: (_) {
                    if (!mounted) return;

                    _loaded = true;

                    unawaited(_syncMap());
                  },
                  onMapLoadErrorListener: (_) {
                    if (!mounted || _ready) return;

                    setState(() {
                      _error = 'Mapbox could not load.';
                    });
                  },
                ),
              ),

            if (district != null)
              Positioned(
                left: 10,
                top: 10,
                right: 10,
                child: Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: const [
                      BoxShadow(color: Color(0x22104383), blurRadius: 8),
                    ],
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.lock_outline_rounded,
                        color: AuthBlue.blue,
                        size: 18,
                      ),

                      const SizedBox(width: 7),

                      Expanded(
                        child: Text(
                          '$district - GPS locked',
                          style: const TextStyle(
                            color: AuthBlue.navy,
                            fontWeight: FontWeight.w900,
                            fontSize: 11,
                          ),
                        ),
                      ),

                      const Icon(
                        Icons.my_location_rounded,
                        color: Color(0xFF16865C),
                        size: 18,
                      ),
                    ],
                  ),
                ),
              ),

            if (_error case final error?)
              Center(
                child: Container(
                  margin: const EdgeInsets.all(15),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    error,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AuthBlue.navy, fontSize: 12),
                  ),
                ),
              ),

            if (widget.loading ||
                (_configured && district != null && !_ready && _error == null))
              const Align(
                alignment: Alignment.bottomCenter,
                child: LinearProgressIndicator(
                  color: AuthBlue.blue,
                  minHeight: 3,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class MyHuntsScreen extends StatefulWidget {
  const MyHuntsScreen({
    super.key,
    required this.history,
    this.demoHistory,
    this.readStatus,
    this.previewDrafts,
  });

  final HunterHistory history;
  final HunterHistory? demoHistory;
  final Future<HuntSummary> Function(String)? readStatus;
  final HunterPreviewDrafts? previewDrafts;

  @override
  State<MyHuntsScreen> createState() => _MyHuntsScreenState();
}

class _MyHuntsScreenState extends State<MyHuntsScreen> {
  static const _navy = Color(0xFF09274F);
  static const _blue = Color(0xFF0755A5);
  static const _gold = Color(0xFFB8860B);
  static const _muted = Color(0xFF526D8B);
  static const _green = Color(0xFF16865C);

  final bool _demo = false;

  Future<List<HuntSummary>>? _hunts;

  String _selectedFilter = 'All';

  @override
  void initState() {
    super.initState();
    _hunts = widget.history.load();
  }

  @override
  void didUpdateWidget(MyHuntsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.history != widget.history) {
      _hunts = widget.history.load();
      _selectedFilter = 'All';
    }
  }

  void _refreshHunts() {
    if (!mounted) return;

    setState(() {
      _hunts = widget.history.load();
    });
  }

  // ==========================================
  // ACTUAL BACKEND STATUS
  // ==========================================

  String _statusName(HuntSummary hunt) => hunt.status.name.toLowerCase();

  bool _isApproved(HuntSummary hunt) => _statusName(hunt) == 'approved';

  bool _isPending(HuntSummary hunt) {
    final status = _statusName(hunt);

    return status == 'pending' ||
        status == 'submitted' ||
        status == 'underreview' ||
        status == 'inreview' ||
        status == 'pendingreview';
  }

  bool _isRejected(HuntSummary hunt) => _statusName(hunt) == 'rejected';

  Color _statusColor(HuntSummary hunt) {
    if (_isApproved(hunt)) return _green;

    if (_isRejected(hunt)) {
      return const Color(0xFFB93838);
    }

    if (_isPending(hunt)) return _gold;

    return _muted;
  }

  IconData _statusIcon(HuntSummary hunt) {
    if (_isApproved(hunt)) {
      return Icons.verified_user_outlined;
    }

    if (_isRejected(hunt)) {
      return Icons.cancel_outlined;
    }

    if (_isPending(hunt)) {
      return Icons.schedule_rounded;
    }

    return Icons.description_outlined;
  }

  // ==========================================
  // PREMIUM DISCOVERY JOURNAL HERO
  // ==========================================

  Widget _journalHero() {
    return Container(
      clipBehavior: Clip.antiAlias,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: GameImperial.radius,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF071C3F), Color(0xFF103F77), Color(0xFF0875B5)],
        ),
        border: Border.all(color: const Color(0xFFD9B65F)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x25103F77),
            blurRadius: 15,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        children: [
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'YOUR DISCOVERY JOURNAL',
                  style: TextStyle(
                    color: Color(0xFFFFD87D),
                    fontSize: 9,
                    letterSpacing: 1.2,
                    fontWeight: FontWeight.w900,
                  ),
                ),

                SizedBox(height: 10),

                Text(
                  'Every discovery\ntells a story.',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 23,
                    height: 1.15,
                    fontWeight: FontWeight.w900,
                  ),
                ),

                SizedBox(height: 9),

                Text(
                  'Track your hunts and verification progress.',
                  style: TextStyle(
                    color: Color(0xFFCCE5FF),
                    fontSize: 11,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(width: 12),

          SizedBox.square(
            dimension: 82,
            child: GameImperialMotion(
              builder: (animation) => AnimatedBuilder(
                animation: animation,
                builder: (context, child) {
                  final value = animation.value;

                  return Stack(
                    alignment: Alignment.center,
                    children: [
                      Transform.rotate(
                        angle: value * 6.283185,
                        child: Container(
                          width: 78,
                          height: 78,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: const Color(0x88FFD36A)),
                          ),
                          child: const Align(
                            alignment: Alignment.topCenter,
                            child: Icon(
                              Icons.auto_awesome,
                              color: Color(0xFFFFDB82),
                              size: 15,
                            ),
                          ),
                        ),
                      ),

                      Transform.translate(
                        offset: Offset(0, -value * 4),
                        child: child,
                      ),
                    ],
                  );
                },

                child: Container(
                  width: 61,
                  height: 61,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color(0xFFFFE9A6),
                        Color(0xFFD8A83F),
                        Color(0xFF9B6819),
                      ],
                    ),
                    border: Border.all(
                      color: const Color(0xFFFFE6A0),
                      width: 2,
                    ),
                    boxShadow: const [
                      BoxShadow(color: Color(0x55FFD36A), blurRadius: 14),
                    ],
                  ),
                  child: const Icon(
                    Icons.auto_stories_rounded,
                    color: Colors.white,
                    size: 31,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // ANIMATED BACKEND COUNTER CARD
  // ==========================================

  Widget _statCard({
    required String label,
    required int count,
    required IconData icon,
    required Color color,
  }) {
    return GameImperialCard(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 13),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: color.withValues(alpha: .09),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, color: color, size: 20),
          ),

          const SizedBox(height: 8),

          TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: count.toDouble()),
            duration: MediaQuery.of(context).disableAnimations
                ? Duration.zero
                : const Duration(milliseconds: 650),
            builder: (context, value, child) => Text(
              value.round().toString().padLeft(2, '0'),
              style: TextStyle(
                color: color,
                fontSize: 26,
                height: 1.1,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),

          const SizedBox(height: 6),

          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _navy,
              fontSize: 10,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  Widget _statistics(List<HuntSummary> hunts) {
    final pending = hunts.where(_isPending).length;
    final approved = hunts.where(_isApproved).length;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _statCard(
            label: 'Submitted',
            count: hunts.length,
            icon: Icons.layers_outlined,
            color: _blue,
          ),
        ),

        const SizedBox(width: 8),

        Expanded(
          child: _statCard(
            label: 'Pending',
            count: pending,
            icon: Icons.schedule_rounded,
            color: _gold,
          ),
        ),

        const SizedBox(width: 8),

        Expanded(
          child: _statCard(
            label: 'Approved',
            count: approved,
            icon: Icons.verified_user_outlined,
            color: _green,
          ),
        ),
      ],
    );
  }

  // ==========================================
  // STATUS FILTERS
  // ==========================================

  Widget _filters() {
    const filters = ['All', 'Pending', 'Approved', 'Rejected'];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final filter in filters)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(filter),
                selected: _selectedFilter == filter,
                showCheckmark: false,
                selectedColor: const Color(0xFF0B427F),
                backgroundColor: Colors.white,
                side: BorderSide(
                  color: _selectedFilter == filter
                      ? const Color(0xFF67BEFF)
                      : const Color(0xFFB7D6F5),
                ),
                labelStyle: TextStyle(
                  color: _selectedFilter == filter ? Colors.white : _navy,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
                onSelected: (_) {
                  setState(() {
                    _selectedFilter = filter;
                  });
                },
              ),
            ),
        ],
      ),
    );
  }

  List<HuntSummary> _filteredHunts(List<HuntSummary> hunts) {
    return switch (_selectedFilter) {
      'Pending' => hunts.where(_isPending).toList(),
      'Approved' => hunts.where(_isApproved).toList(),
      'Rejected' => hunts.where(_isRejected).toList(),
      _ => hunts,
    };
  }

  // ==========================================
  // ACTUAL VERIFICATION PROGRESS
  // ==========================================

  Widget _progressSegment({required String label, required Color color}) {
    return Expanded(
      child: Column(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 350),
            height: 4,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(6),
            ),
          ),

          const SizedBox(height: 5),

          Text(
            label,
            style: const TextStyle(
              color: _muted,
              fontSize: 9,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _verificationProgress(HuntSummary hunt) {
    const inactive = Color(0xFFDFE8F2);

    final approved = _isApproved(hunt);
    final rejected = _isRejected(hunt);
    final pending = _isPending(hunt);

    if (!approved && !rejected && !pending) {
      return const SizedBox.shrink();
    }

    return Row(
      children: [
        _progressSegment(label: 'Submitted', color: _green),

        const SizedBox(width: 5),

        _progressSegment(
          label: 'Review',
          color: approved || rejected
              ? _green
              : pending
              ? const Color(0xFFE1B348)
              : inactive,
        ),

        const SizedBox(width: 5),

        _progressSegment(
          label: 'Decision',
          color: approved
              ? _green
              : rejected
              ? const Color(0xFFB93838)
              : inactive,
        ),
      ],
    );
  }

  // ==========================================
  // PREMIUM HUNT CARD
  // ==========================================

  Widget _huntCard(HuntSummary hunt) {
    final statusColor = _statusColor(hunt);

    return GameImperialCard(
      padding: const EdgeInsets.all(14),
      child: InkWell(
        borderRadius: GameImperial.radius,
        onTap: () => _openDetails(hunt),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFFF0F7FF), Color(0xFFD9EBFF)],
                    ),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFB0D5FF)),
                  ),
                  child: GameImperialMotion(
                    builder: (animation) => AnimatedBuilder(
                      animation: animation,
                      builder: (context, child) => Transform.translate(
                        offset: Offset(0, -animation.value * 2),
                        child: child,
                      ),
                      child: const Icon(
                        Icons.location_on_outlined,
                        color: _blue,
                        size: 27,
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
                        hunt.name,
                        style: const TextStyle(
                          color: _navy,
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),

                      const SizedBox(height: 6),

                      Row(
                        children: [
                          Icon(_statusIcon(hunt), color: statusColor, size: 14),

                          const SizedBox(width: 5),

                          Expanded(
                            child: Text(
                              _isPending(hunt)
                                  ? 'Awaiting Admin decision'
                                  : _isApproved(hunt)
                                  ? 'Approved discovery'
                                  : _isRejected(hunt)
                                  ? 'Submission rejected'
                                  : 'Submission status',
                              style: TextStyle(
                                color: statusColor,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const Icon(Icons.chevron_right_rounded, color: _blue, size: 23),
              ],
            ),

            const SizedBox(height: 13),

            _HuntStatusIndicator(hunt.status),

            const SizedBox(height: 13),

            _verificationProgress(hunt),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // EMPTY JOURNAL
  // ==========================================

  Widget _emptyJournal({required bool filtered}) {
    return GameImperialCard(
      child: Column(
        children: [
          const SizedBox(height: 14),

          const Icon(Icons.auto_stories_outlined, color: _gold, size: 53),

          const SizedBox(height: 14),

          Text(
            filtered ? 'No $_selectedFilter hunts' : 'Your story begins here',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _navy,
              fontSize: 18,
              fontWeight: FontWeight.w900,
            ),
          ),

          const SizedBox(height: 8),

          Text(
            filtered
                ? 'Choose another status to view your hunts.'
                : 'Your submitted discoveries will appear here.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: _muted, fontSize: 12, height: 1.5),
          ),

          const SizedBox(height: 14),

          if (filtered)
            GameImperialButton(
              label: 'View All Hunts',
              icon: const Icon(Icons.layers_outlined),
              onPressed: () => setState(() {
                _selectedFilter = 'All';
              }),
            )
          else
            GameImperialButton(
              label: 'Start a New Hunt',
              icon: const Icon(Icons.add_location_alt_outlined),
              onPressed: () =>
                  const AppDestination(AppRoutes.hunter).open(context),
            ),

          const SizedBox(height: 7),
        ],
      ),
    );
  }

  // ==========================================
  // REAL BACKEND HISTORY
  // ==========================================

  Widget _historyContent() {
    return FutureBuilder<List<HuntSummary>>(
      future: _hunts,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const GameImperialCard(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(color: _blue, strokeWidth: 2),

                    SizedBox(height: 12),

                    Text(
                      'Loading your discoveries...',
                      style: TextStyle(color: _muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        if (snapshot.error is HunterHistoryUnavailable) {
          return WayhunterUnavailableView(
            title: 'Hunt history unavailable',
            message:
                'Your submissions will appear when the Hunter service is connected.',
            action: WayhunterButton.secondary(
              label: 'Retry',
              onPressed: _refreshHunts,
            ),
          );
        }

        if (snapshot.hasError) {
          return _huntReadError(
            snapshot.error!,
            _refreshHunts,
            'Could not load hunts',
          );
        }

        final hunts = snapshot.requireData
            .where((hunt) => hunt.status != HuntStatus.draft)
            .toList(growable: false);

        final visibleHunts = _filteredHunts(hunts);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            _statistics(hunts),

            Row(
              children: [
                const Expanded(
                  child: Text(
                    'YOUR DISCOVERIES',
                    style: TextStyle(
                      color: _navy,
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.1,
                    ),
                  ),
                ),

                IconButton(
                  tooltip: 'Refresh hunts',
                  color: _blue,
                  onPressed: _refreshHunts,
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ],
            ),

            _filters(),

            if (visibleHunts.isEmpty)
              _emptyJournal(filtered: hunts.isNotEmpty)
            else
              for (final hunt in visibleHunts) _huntCard(hunt),
          ],
        );
      },
    );
  }

  // ==========================================
  // FINAL MY HUNTS UI
  // ==========================================

  @override
  Widget build(BuildContext context) {
    return GameImperialPage(
      children: [
        const GameImperialHeader(
          title: 'My Hunts',
          subtitle: 'Your journey. Your discoveries.',
          showBack: false,
        ),

        _journalHero(),

        _historyContent(),

        const SizedBox(height: 8),

        const Text(
          'REAL WORLD. REAL ADVENTURES.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: _gold,
            fontSize: 9,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.4,
          ),
        ),

        const SizedBox(height: 8),
      ],
    );
  }

  void _openDetails(HuntSummary hunt) {
    final demo = _demo;
    final readStatus = demo ? null : widget.readStatus;
    final services = context
        .getInheritedWidgetOfExactType<FoundationServices>();
    final session = services?.session;
    final state = session?.state;
    final details = Person2Content(
      safeArea: false,
      children: [
        const Text(
          'DISCOVERY JOURNAL',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Color(0xFFB8860B),
            fontSize: 10,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.5,
          ),
        ),

        GameImperialMotion(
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
              padding: const EdgeInsets.all(19),
              decoration: BoxDecoration(
                borderRadius: GameImperial.radius,
                gradient: const LinearGradient(
                  colors: [
                    Color(0xFF071C3E),
                    Color(0xFF104781),
                    Color(0xFF0875B5),
                  ],
                ),
              ),
              child: Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'YOUR DISCOVERY',
                          style: TextStyle(
                            color: Color(0xFFFFD77D),
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1,
                          ),
                        ),

                        SizedBox(height: 9),

                        Text(
                          'Hunt Details',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 26,
                            fontWeight: FontWeight.w900,
                          ),
                        ),

                        SizedBox(height: 8),

                        Text(
                          'Track your discovery and Admin review status.',
                          style: TextStyle(
                            color: Color(0xFFD0E6FF),
                            fontSize: 12,
                            height: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(width: 12),

                  GameImperialMotion(
                    builder: (motion) => AnimatedBuilder(
                      animation: motion,
                      builder: (context, child) => Transform.translate(
                        offset: Offset(0, -motion.value * 4),
                        child: child,
                      ),

                      child: Container(
                        width: 61,
                        height: 61,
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
                          Icons.location_on_outlined,
                          color: Colors.white,
                          size: 32,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

        const SizedBox(height: 7),
        if (demo)
          const WayhunterStatusIndicator(
            label: 'Development demo data',
            tone: WayhunterStatusTone.info,
          ),
        if (readStatus != null && hunt.id != null)
          AccountReadPanel<HuntSummary>(
            label: 'hunt status',
            load: () => readStatus(hunt.id!),
            content: (summary) => _HuntDetails(
              summary,
              onEdit: summary.status == HuntStatus.draft
                  ? () => _editDraft(summary)
                  : null,
            ),
            errorBuilder: (error, retry) =>
                _huntReadError(error, retry, 'Could not load hunt status'),
          )
        else
          _HuntDetails(
            hunt,
            onEdit: hunt.status == HuntStatus.draft
                ? () => _editDraft(hunt)
                : null,
          ),
      ],
    );
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => HunterBluePage(
          child: Scaffold(
            backgroundColor: Colors.transparent,
            appBar: AppBar(
              backgroundColor: Colors.transparent,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              scrolledUnderElevation: 0,
              foregroundColor: AuthBlue.navy,
              centerTitle: true,
              toolbarHeight: 72,
              title: Image.asset(
                'assets/images/branding/wayhunter_logo.png',
                width: 130,
                height: 68,
                fit: BoxFit.contain,
              ),
              actions: [
                Builder(
                  builder: (routeContext) => IconButton(
                    tooltip: 'Close Hunt Details',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.of(routeContext).maybePop(),
                  ),
                ),
              ],
            ),
            bottomNavigationBar: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Builder(
                  builder: (routeContext) => WayhunterButton.primary(
                    label: 'Back to My Hunts',
                    onPressed: () => Navigator.of(routeContext).maybePop(),
                  ),
                ),
              ),
            ),
            body: session == null
                ? details
                : ListenableBuilder(
                    listenable: session,
                    builder: (_, _) =>
                        identical(state, session.state) &&
                            !session.currentSessionRejected
                        ? details
                        : const WayhunterUnavailableView(
                            title: 'Hunt status unavailable',
                          ),
                  ),
          ),
        ),
      ),
    );
  }

  void _editDraft(HuntSummary hunt) {
    if (hunt.id == null || !mounted) return;
    Navigator.of(
      context,
    ).pushNamed<void>(hunterAddNewPlaceRoute, arguments: hunt);
  }
}

Widget _huntReadError(Object error, VoidCallback retry, String title) =>
    switch (error) {
      ApiException(kind: ApiError.unauthorized) =>
        const WayhunterUnavailableView(
          title: 'Session expired',
          message: 'Sign in again to view your hunts.',
        ),
      ApiException(kind: ApiError.forbidden) => const WayhunterUnavailableView(
        title: 'Hunt access denied',
      ),
      ApiException(kind: ApiError.notFound) => const WayhunterUnavailableView(
        title: 'Hunt unavailable',
      ),
      _ => WayhunterErrorView(
        title: title,
        message: switch (error) {
          ApiException(kind: ApiError.network || ApiError.timeout) =>
            'Check your connection and try again.',
          ApiException(kind: ApiError.server || ApiError.unavailable) =>
            'The Hunter service is unavailable right now.',
          _ => null,
        },
        onRetry: retry,
      ),
    };

class _HuntDetails extends StatelessWidget {
  const _HuntDetails(this.hunt, {this.onEdit});

  final HuntSummary hunt;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) => AuthGlassCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: WayhunterLayout.medium,
      children: [
        Text(hunt.name, style: Theme.of(context).textTheme.titleLarge),
        if (hunt.district case final district?) Text(district),
        _HuntStatusIndicator(hunt.status),
        Text(switch (hunt.status) {
          HuntStatus.draft => 'Draft',
          HuntStatus.pending => 'Awaiting Admin review.',
          HuntStatus.held => 'Held for review.',
          HuntStatus.approved => 'Review approved.',
          HuntStatus.rejected =>
            hunt.reviewReason ?? 'Review reason unavailable.',
        }),
        if (hunt.submittedAt ?? hunt.createdAt case final time?)
          Text(
            MaterialLocalizations.of(context).formatMediumDate(time.toLocal()),
          ),
        if (onEdit != null)
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: onEdit,
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Edit draft'),
            ),
          ),
      ],
    ),
  );
}

class _HuntStatusIndicator extends StatelessWidget {
  const _HuntStatusIndicator(this.status);

  final HuntStatus status;

  @override
  Widget build(BuildContext context) {
    final (label, tone) = switch (status) {
      HuntStatus.draft => ('Draft', WayhunterStatusTone.neutral),
      HuntStatus.pending => ('Pending', WayhunterStatusTone.warning),
      HuntStatus.held => ('Held', WayhunterStatusTone.warning),
      HuntStatus.approved => ('Approved', WayhunterStatusTone.success),
      HuntStatus.rejected => ('Rejected', WayhunterStatusTone.danger),
    };
    return WayhunterStatusIndicator(label: label, tone: tone);
  }
}
