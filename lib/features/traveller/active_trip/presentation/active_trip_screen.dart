import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_royal_gold.dart';
import 'package:wayhunter_mobile/features/memories/presentation/memory_thumbnail.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' as mapbox;
import 'package:wayhunter_mobile/features/traveller/planning/domain/trip_route_preview.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/mapbox_route_renderer.dart';
import 'package:wayhunter_mobile/app/router/app_routes.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_states.dart';
import 'package:wayhunter_mobile/features/auth/presentation/auth_visuals.dart';
import 'package:wayhunter_mobile/features/safety/data/trip_hazards_api.dart';
import 'package:wayhunter_mobile/features/safety/domain/hazard_warning.dart';
import 'package:wayhunter_mobile/features/traveller/active_trip/data/trip_sessions_api.dart';
import 'package:wayhunter_mobile/features/traveller/active_trip/data/trip_recovery_store.dart';
import 'package:wayhunter_mobile/features/traveller/active_trip/domain/trip_session.dart';
import 'package:wayhunter_mobile/features/traveller/planning/data/trip_plans_api.dart';
import 'package:wayhunter_mobile/features/traveller/planning/domain/trip_plan.dart';
import 'package:wayhunter_mobile/shared/domain/models/navigation_refs.dart';
import 'package:wayhunter_mobile/features/safety/presentation/safety_screens.dart';
import 'package:wayhunter_mobile/features/memories/presentation/memories_screens.dart';
import 'package:wayhunter_mobile/features/memories/data/trip_memories_api.dart';
import 'package:wayhunter_mobile/features/memories/domain/trip_memory.dart';
import 'package:wayhunter_mobile/features/friends/presentation/friends_screen.dart';
import 'package:wayhunter_mobile/app/bootstrap/foundation_services.dart';
import 'package:wayhunter_mobile/core/services/device_interfaces.dart';
import 'package:wayhunter_mobile/features/traveller/planning/data/traveller_discovery_api.dart';
import 'package:wayhunter_mobile/features/traveller/planning/domain/traveller_place.dart';

String tripSessionError(ApiException error) => switch (error.kind) {
  ApiError.unauthorized =>
    'Your sign-in session expired or is no longer authorized.',
  ApiError.forbidden => 'Your account cannot access this trip session.',
  ApiError.notFound =>
    'This session could not be recovered. It may have ended or is no longer available.',
  ApiError.unavailable =>
    'Trip sessions are unavailable on this app configuration.',
  ApiError.server =>
    'The trip service is unavailable. Try recovering when it is back online.',
  ApiError.conflict =>
    'The trip session changed. Recover its current status before continuing.',
  ApiError.network || ApiError.timeout =>
    'Could not reach the trip service. Check your connection.',
  ApiError.invalidResponse => 'The server returned an invalid trip session.',
  _ => 'Wayhunter could not accept this trip session request.',
};

class ActiveTripScreen extends StatefulWidget {
  const ActiveTripScreen({
    super.key,
    required this.reference,
    required this.plans,
    required this.sessions,
    required this.hazards,
  });

  final ActiveTripArgs reference;
  final TripPlansApi plans;
  final TripSessionsApi sessions;
  final TripHazardsApi hazards;

  @override
  State<ActiveTripScreen> createState() => _ActiveTripScreenState();
}

class TripStartPendingScreen extends StatefulWidget {
  const TripStartPendingScreen({
    super.key,
    required this.reference,
    required this.plans,
    required this.sessions,
    required this.initialError,
  });

  final TripPlanRef reference;
  final TripPlansApi plans;
  final TripSessionsApi sessions;
  final ApiException initialError;

  @override
  State<TripStartPendingScreen> createState() => _TripStartPendingScreenState();
}

class _TripStartPendingScreenState extends State<TripStartPendingScreen> {
  late ApiException _error = widget.initialError;
  bool _busy = false;

  Future<void> _retry() async {
    if (_busy || !widget.plans.canShowPrivateData) return;
    setState(() => _busy = true);
    try {
      final active = await widget.sessions.open(widget.reference);
      if (!mounted || !widget.plans.canShowPrivateData) return;
      Navigator.of(context).pushReplacementNamed<void, void>(
        AppRoutes.activeTrip,
        arguments: active,
      );
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(Icons.route_outlined, size: 54, color: Color(0xFF10668C)),
          const SizedBox(height: 14),
          Text(
            'Trip saved · Start pending',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              color: const Color(0xFF153B50),
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 8),
          Text(tripSessionError(_error), textAlign: TextAlign.center),
          const SizedBox(height: 20),
          _TravellerImperialButton(
            child: FilledButton.icon(
              onPressed: _busy ? null : _retry,
              icon: const Icon(Icons.refresh),
              label: Text(_busy ? 'Starting trip…' : 'Retry start trip'),
            ),
          ),
          if (_busy) const LinearProgressIndicator(),
        ],
      ),
    ),
  );
}

typedef _JourneyMemoryPoint = ({
  TripMemory memory,
  double latitude,
  double longitude,
  String locationName,
});

class _ActiveTripScreenState extends State<ActiveTripScreen> {
  List<_JourneyMemoryPoint> _memoryPoints = const [];
  bool _memoryPointsLoading = false;
  String? _memoryPointsError;
  int _memoryRequest = 0;
  bool _nearbyEnabled = false;
  bool _nearbyLoading = false;
  bool _gpsEnabled = false;
  TravellerCoordinates? _nearbyCenter;
  String? _nearbyMessage;
  int _nearbyRequest = 0;
  Timer? _hazardTimer;

  List<({NearbyCategory category, TravellerPlace place})> _activeNearbyPlaces =
      const [];
  TripSession? _session;
  TripPlan? _plan;
  String? _tripName;
  String? _notice;
  ApiException? _error;
  DateTime? _safeAt;
  String? _checkInError;
  HazardWarning? _submittedHazard;
  static const _hazardStore = SecureTripRecoveryStore('hazard-report');
  bool _hazardRestorationStarted = false;
  List<HazardWarning> _routeHazards = const [];
  String? _hazardRefreshError;
  bool _hazardsLoading = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _recover(useCachedResult: true);
    _startHazardRefresh();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hazardRestorationStarted) {
      _hazardRestorationStarted = true;
      unawaited(_restoreReporterHazard());
    }
  }

  Future<void> _restoreReporterHazard() async {
    final owner = FoundationServices.of(context).session.state.user?.id;
    if (owner == null || !widget.hazards.isCurrentAccount) return;
    try {
      final id = await _hazardStore.read(owner, widget.reference.plan.id);
      if (id == null ||
          !mounted ||
          !widget.hazards.isCurrentAccount ||
          _submittedHazard != null) {
        return;
      }
      final report = await widget.hazards.reporterStatus(id);
      if (mounted &&
          widget.hazards.isCurrentAccount &&
          _submittedHazard == null) {
        setState(() => _submittedHazard = report);
      }
    } on ApiException catch (_) {
      // Preserve the reference for a later retry when the service is available.
    }
  }

  Future<void> _toggleActiveNearby() async {
    if (_nearbyEnabled) {
      _nearbyRequest++;

      setState(() {
        _nearbyEnabled = false;
        _nearbyCenter = null;
        _nearbyLoading = false;
        _nearbyMessage = null;
        _activeNearbyPlaces = const [];
      });

      return;
    }

    if (!widget.plans.canShowPrivateData) return;

    final request = ++_nearbyRequest;
    final services = FoundationServices.of(context);

    setState(() {
      _nearbyEnabled = true;
      _nearbyLoading = true;
      _nearbyMessage = null;
      _activeNearbyPlaces = const [];
    });

    bool current() =>
        mounted &&
        request == _nearbyRequest &&
        _nearbyEnabled &&
        widget.plans.canShowPrivateData;

    try {
      var permission = await services.permissions.check(
        DevicePermission.location,
      );

      if (!current()) return;

      if (permission == DevicePermissionStatus.denied) {
        permission = await services.permissions.request(
          DevicePermission.location,
        );
      }

      if (!current()) return;

      if (permission != DevicePermissionStatus.granted) {
        setState(() {
          _nearbyMessage = 'Allow location access to find nearby places.';
        });
        return;
      }

      final location = await services.location.read();

      if (!current()) return;

      if (!location.latitude.isFinite ||
          !location.longitude.isFinite ||
          location.latitude.abs() > 90 ||
          location.longitude.abs() > 180) {
        setState(() {
          _nearbyMessage = 'Current GPS location unavailable.';
        });
        return;
      }

      setState(() => _gpsEnabled = true);

      final api = TravellerDiscoveryApi(services.api, services.session);

      final point = (
        latitude: location.latitude.toDouble(),
        longitude: location.longitude.toDouble(),
      );

      setState(() => _nearbyCenter = point);

      final found = <({NearbyCategory category, TravellerPlace place})>[];

      final seen = <String>{};

      var failures = 0;
      var unavailable = false;

      // Sequential requests avoid firing six requests simultaneously.

      for (final category in NearbyCategory.values) {
        if (!current() || !api.isCurrent) return;

        try {
          final result = await api.nearby(point, category);

          if (!current() || !api.isCurrent) return;

          for (final place in result.places) {
            final key = '${place.provider}:${place.id}';

            if (seen.add(key)) {
              found.add((category: category, place: place));
            }
          }

          setState(() {
            _activeNearbyPlaces = List.unmodifiable(found);
          });
        } on ApiException catch (error) {
          if (!current()) return;

          failures++;

          if (error.statusCode == 503) {
            unavailable = true;
          }

          if (error.statusCode == 429 ||
              error.kind == ApiError.unauthorized ||
              error.kind == ApiError.forbidden ||
              error.statusCode == 503) {
            break;
          }
        }
      }

      if (!current()) return;

      setState(() {
        _nearbyMessage = unavailable
            ? 'Mapbox Nearby POI search is unavailable in Sri Lanka.'
            : failures > 0
            ? '${found.length} places found. Some categories are unavailable.'
            : found.isEmpty
            ? 'No nearby places returned within 1 km.'
            : '${found.length} nearby places within 1 km of your location.';
      });
    } catch (_) {
      if (current()) {
        setState(() {
          _nearbyMessage =
              'Could not get nearby places. Check GPS and connection.';
        });
      }
    } finally {
      if (current()) {
        setState(() => _nearbyLoading = false);
      }
    }
  }

  List<HazardWarning> get _activeMapHazards {
    if (!widget.hazards.isCurrentAccount || !widget.plans.canShowPrivateData) {
      return const [];
    }

    final now = DateTime.now().toUtc();

    return _routeHazards
        .where((warning) {
          final lat = warning.latitude;
          final lon = warning.longitude;

          return warning.verified &&
              warning.status == HazardStatus.verified &&
              warning.isActiveAt(now) &&
              lat != null &&
              lon != null &&
              lat.isFinite &&
              lon.isFinite &&
              lat.abs() <= 90 &&
              lon.abs() <= 180;
        })
        .toList(growable: false);
  }

  void _startHazardRefresh() {
    _hazardTimer?.cancel();

    _hazardTimer = Timer.periodic(const Duration(seconds: 45), (_) {
      if (!mounted ||
          _session == null ||
          _session?.status == TripSessionStatus.finished ||
          !widget.plans.canShowPrivateData ||
          !widget.hazards.isCurrentAccount ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }

      if (!_busy && !_hazardsLoading) {
        unawaited(_refreshRouteHazards());
      }
    });
  }

  @override
  void dispose() {
    _hazardTimer?.cancel();
    _nearbyRequest++;
    _memoryRequest++;
    super.dispose();
  }

  Future<void> _refreshMemoryPoints() async {
    final plan = _plan;

    if (!mounted || plan == null || !widget.plans.canShowPrivateData) {
      return;
    }

    final request = ++_memoryRequest;
    final services = FoundationServices.of(context);

    final api = TripMemoriesApi(services.api, services.session);

    setState(() {
      _memoryPointsLoading = true;
      _memoryPointsError = null;
      _memoryPoints = const [];
    });

    bool current() =>
        mounted &&
        request == _memoryRequest &&
        widget.plans.canShowPrivateData &&
        api.isCurrentAccount;

    try {
      final memories = await api.list(widget.reference.plan.id);

      if (!current()) return;

      final stops = {
        for (final stop in plan.stops) stop.id.toLowerCase(): stop,
      };

      final points = <_JourneyMemoryPoint>[];

      for (final memory in memories) {
        final stopId = memory.tripStopId;

        if (stopId == null) continue;

        final stop = stops[stopId.toLowerCase()];

        if (stop == null) continue;

        final lat = stop.latitude;
        final lon = stop.longitude;

        if (lat == null ||
            lon == null ||
            !lat.isFinite ||
            !lon.isFinite ||
            lat.abs() > 90 ||
            lon.abs() > 180) {
          continue;
        }

        points.add((
          memory: memory,
          latitude: lat.toDouble(),
          longitude: lon.toDouble(),
          locationName: stop.name,
        ));
      }

      if (!current()) return;

      setState(() {
        _memoryPoints = List.unmodifiable(points);
      });
    } catch (_) {
      if (current()) {
        setState(() {
          _memoryPointsError = 'Memory locations could not be loaded.';
        });
      }
    } finally {
      if (current()) {
        setState(() {
          _memoryPointsLoading = false;
        });
      }
    }
  }

  Future<void> _openJourneyMemories() async {
    if (!widget.plans.canShowPrivateData) return;

    await Navigator.of(
      context,
    ).pushNamed<void>(tripMemoriesRoute, arguments: widget.reference.plan);

    if (!mounted || !widget.plans.canShowPrivateData) {
      return;
    }

    await _refreshMemoryPoints();
  }

  Future<void> _openMapMemory(_JourneyMemoryPoint point) async {
    if (!widget.plans.canShowPrivateData) return;

    await Navigator.of(context).pushNamed<bool>(
      tripMemoryDetailsRoute,
      arguments: TripMemoryDetailsArgs(
        plan: widget.reference.plan,
        memoryId: point.memory.id,
      ),
    );

    if (!mounted || !widget.plans.canShowPrivateData) {
      return;
    }

    await _refreshMemoryPoints();
  }

  Future<void> _recover({bool useCachedResult = false}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      // Recover also permits active members on the server. This owner-only
      // screen first checks the saved plan through the owner-only M2 read.
      final plan = await widget.plans.get(widget.reference.plan.id);
      if (!mounted || !widget.plans.canShowPrivateData) return;
      final known = widget.sessions.known(widget.reference.plan);
      final result =
          useCachedResult &&
              known != null &&
              (widget.reference.useConfirmedRecovery ||
                  known.status == TripSessionStatus.finished) &&
              known.reference.session.id.toLowerCase() ==
                  widget.reference.session.id.toLowerCase()
          ? known
          : await widget.sessions.recover(widget.reference);
      if (!mounted || !widget.plans.canShowPrivateData) return;
      setState(() {
        _tripName = plan.information.name;
        _plan = plan;
        _session = result;
      });
      await _refreshRouteHazards();
      if (mounted) await _refreshMemoryPoints();
    } on ApiException catch (error) {
      _showError(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showError(ApiException error) {
    if (!mounted) return;
    setState(() {
      _session = null;
      _error = error;
    });
  }

  Future<void> _change(TripSessionAction action) async {
    final current = _session;
    if (_busy || current == null || !action.allows(current.status)) return;
    setState(() {
      _busy = true;
      _notice = null;
    });
    try {
      final result = await widget.sessions.change(current.reference, action);
      if (mounted) setState(() => _session = result);
    } on ApiException catch (error) {
      if (!mounted) return;
      if (!TripSessionsApi.needsReconciliation(error)) {
        _showError(error);
        return;
      }
      setState(() {
        _session = null;
        _notice = 'The action was not confirmed. Checking the server status.';
      });
      try {
        final recovered = await widget.sessions.recover(current.reference);
        if (mounted) {
          setState(() {
            _session = recovered;
            _notice = 'Current session status recovered from the server.';
          });
        }
      } on ApiException catch (recoveryError) {
        _showError(recoveryError);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _checkIn(TripSession session) async {
    if (_busy || _safeAt != null) return;
    setState(() {
      _busy = true;
      _checkInError = null;
    });
    try {
      final time = await widget.sessions.checkIn(session);
      if (mounted) setState(() => _safeAt = time);
    } on ApiException catch (error) {
      if (!mounted) return;
      if (error.kind == ApiError.unauthorized ||
          error.kind == ApiError.forbidden) {
        _showError(error);
      } else {
        setState(
          () => _checkInError = switch (error.kind) {
            ApiError.conflict || ApiError.notFound =>
              'This session cannot accept a check-in. Recover the current trip status.',
            ApiError.unavailable || ApiError.server =>
              'Safe Check-in is unavailable. Try again when the service is back online.',
            _ =>
              'Check-in could not be confirmed. You can retry for this session.',
          },
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reportHazard() async {
    final result = await Navigator.of(
      context,
    ).pushNamed<Object?>(tripSafetyRoute, arguments: widget.reference.plan);
    if (!mounted || result is! HazardWarning) return;
    final owner = FoundationServices.of(context).session.state.user?.id;
    setState(() {
      _submittedHazard = result;
      _hazardRefreshError = null;
      _notice =
          'Hazard report submitted. It will appear to other travellers only after verification.';
    });
    if (owner != null && widget.hazards.isCurrentAccount) {
      try {
        await _hazardStore.write(owner, widget.reference.plan.id, result.id);
      } on ApiException catch (_) {
        if (mounted) {
          setState(
            () => _notice =
                'Report submitted, but status recovery is unavailable on this device.',
          );
        }
      }
    }
    await _refreshRouteHazards();
  }

  Future<void> _refreshRouteHazards() async {
    if (_hazardsLoading) return;
    setState(() {
      _hazardsLoading = true;
      _hazardRefreshError = null;
    });
    try {
      if (_submittedHazard == null) await _restoreReporterHazard();
      final submitted = _submittedHazard;
      if (submitted != null) {
        try {
          final updated = await widget.hazards.reporterStatus(submitted.id);
          if (mounted && _submittedHazard?.id == submitted.id) {
            setState(() => _submittedHazard = updated);
          }
        } on ApiException catch (_) {
          // Keep the last confirmed reporter status on temporary failure.
        }
      }
      final warnings = await widget.hazards.listForTrip(
        widget.reference.plan.id,
      );
      if (!mounted) return;
      setState(() => _routeHazards = warnings);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _hazardRefreshError = switch (error.kind) {
          ApiError.unauthorized => 'Sign in again to refresh route warnings.',
          ApiError.forbidden => 'You no longer have access to this trip.',
          ApiError.network || ApiError.timeout =>
            'Could not refresh route warnings. Check your connection.',
          _ =>
            'The report is saved, but route warnings could not be refreshed.',
        };
      });
    } finally {
      if (mounted) setState(() => _hazardsLoading = false);
    }
  }

  String _stopLabel(TripStop stop) {
    if (stop.name.toLowerCase() != 'pinned location' ||
        stop.latitude == null ||
        stop.longitude == null) {
      return stop.name;
    }
    return 'Pinned location (${stop.latitude!.toStringAsFixed(4)}, '
        '${stop.longitude!.toStringAsFixed(4)})';
  }

  @override
  Widget build(BuildContext context) {
    final session = _session;
    final error = _error;
    return PopScope(
      canPop: !_busy,
      child: switch ((session, error)) {
        (_, final ApiException failure) => WayhunterErrorView(
          title: 'Trip session unavailable',
          message: tripSessionError(failure),
          onRetry: _recover,
        ),
        (final TripSession confirmed, _) => _sessionContent(confirmed),
        _ => const WayhunterLoadingView(label: 'Checking trip session'),
      },
    );
  }

  Widget _premiumCard(Widget child, {Color color = Colors.white}) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        borderRadius: ImperialDesign.cardRadius,
        boxShadow: [
          BoxShadow(
            color: Color(0x2606469C),
            blurRadius: 20,
            offset: Offset(0, 7),
          ),
        ],
      ),
      child: RoyalGoldEffect(
        mode: RoyalGoldMode.frame,
        child: Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: color,
            borderRadius: ImperialDesign.cardRadius,
            border: Border.all(color: ImperialDesign.sapphire, width: 1.2),
          ),
          child: child,
        ),
      ),
    );
  }

  Widget _animatedCard(Widget child, int milliseconds) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: MediaQuery.of(context).disableAnimations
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

  Widget _summaryLine(IconData icon, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: AuthBlue.blue, size: 20),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                color: AuthBlue.navy,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tripSummary(TripSession session, TripPlan? plan) {
    final active = session.status.label.toLowerCase() == 'active';

    final color = active ? const Color(0xFF16865C) : AuthBlue.blue;

    final started = session.startedAtUtc.toLocal();

    final hour = started.hour.toString().padLeft(2, '0');
    final minute = started.minute.toString().padLeft(2, '0');

    return _premiumCard(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFEAF5FF), Color(0xFFCCE5FC)],
                  ),
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: ImperialDesign.sapphire),
                ),
                child: const Icon(
                  Icons.route_rounded,
                  color: AuthBlue.blue,
                  size: 29,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _tripName ?? 'Your journey',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AuthBlue.navy,
                    fontSize: 21,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: .10),
                  borderRadius: BorderRadius.circular(30),
                  border: Border.all(color: color.withValues(alpha: .25)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _ActiveTripPulse(color: color, animated: active),
                    const SizedBox(width: 6),
                    Text(
                      session.status.label,
                      style: TextStyle(
                        color: color,
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 11),
          _summaryLine(
            Icons.schedule_rounded,
            'Started ${tripDate(started)}  $hour:$minute',
          ),
          if (plan != null) ...[
            _summaryLine(
              Icons.calendar_month_outlined,
              '${tripDate(plan.information.start)} - '
              '${tripDate(plan.information.end)}',
            ),
            _summaryLine(
              Icons.groups_outlined,
              '${plan.information.headcount} traveller(s)',
            ),
            const Divider(color: Color(0xFFD4E5F5)),
            _summaryLine(
              Icons.location_on_outlined,
              '${plan.stops.length} planned locations',
            ),
          ],
        ],
      ),
      color: Colors.white,
    );
  }

  Widget _tripTimeline(TripPlan? plan) {
    final stops = [...?plan?.stops]
      ..sort((first, second) => first.order.compareTo(second.order));

    return _premiumCard(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.route_rounded, color: AuthBlue.blue, size: 26),
              const SizedBox(width: 9),
              const Expanded(
                child: Text(
                  'Trip stops',
                  style: TextStyle(
                    color: AuthBlue.navy,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              Text(
                '${stops.length} Places',
                style: const TextStyle(
                  color: AuthBlue.blue,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          if (stops.isEmpty)
            const Text('No saved locations for this trip.')
          else
            for (var index = 0; index < stops.length; index++) ...[
              if (index > 0)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 17),
                    child: Column(
                      children: [
                        for (var i = 0; i < 3; i++)
                          Container(
                            width: 3,
                            height: 5,
                            margin: const EdgeInsets.symmetric(vertical: 2),
                            decoration: BoxDecoration(
                              color: ImperialDesign.sapphire,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              _timelineStop(stops[index], index, stops.length),
            ],
        ],
      ),
      color: Colors.white,
    );
  }

  Widget _timelineStop(TripStop stop, int index, int count) {
    final first = index == 0;
    final last = !first && index == count - 1;

    final color = first
        ? const Color(0xFF16865C)
        : last
        ? const Color(0xFFC74646)
        : AuthBlue.blue;

    final label = first
        ? 'STARTING POINT'
        : last
        ? 'DESTINATION'
        : 'STOP ${index + 1}';

    var name = _stopLabel(stop);

    if (name.startsWith('Start - ')) {
      name = 'Start location';
    } else if (name.startsWith('End - ')) {
      name = 'Destination';
    } else if (name.startsWith('Stop - ')) {
      name = 'Journey stop ${index + 1}';
    } else if (stop.name.toLowerCase() == 'pinned location') {
      name = stop.name;
    }

    return Row(
      children: [
        Container(
          width: 37,
          height: 37,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2),
          ),
          child: Text(
            '${index + 1}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF4F9FF),
              borderRadius: ImperialDesign.cardRadius,
              border: Border.all(color: ImperialDesign.sapphire, width: 1.1),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: color,
                    fontSize: 11,
                    letterSpacing: .7,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  name,
                  style: const TextStyle(
                    color: AuthBlue.navy,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (stop.latitude != null && stop.longitude != null)
                  Text(
                    '${stop.latitude!.toStringAsFixed(5)}, '
                    '${stop.longitude!.toStringAsFixed(5)}',
                    style: const TextStyle(
                      color: Color(0xFF64748B),
                      fontSize: 12,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _hazardPanel() {
    final warnings = _routeHazards
        .where(
          (warning) =>
              warning.verified && warning.isActiveAt(DateTime.now().toUtc()),
        )
        .toList();

    return _premiumCard(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                warnings.isEmpty
                    ? Icons.shield_outlined
                    : Icons.warning_amber_rounded,
                color: warnings.isEmpty
                    ? AuthBlue.blue
                    : const Color(0xFFC74646),
                size: 25,
              ),
              const SizedBox(width: 9),
              const Expanded(
                child: Text(
                  'Journey safety',
                  style: TextStyle(
                    color: AuthBlue.navy,
                    fontSize: 19,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Refresh route warnings',
                onPressed: _hazardsLoading ? null : _refreshRouteHazards,
                icon: const Icon(Icons.refresh_rounded, color: AuthBlue.blue),
              ),
            ],
          ),

          if (_hazardsLoading)
            const LinearProgressIndicator(color: AuthBlue.blue),

          if (widget.hazards.isCurrentAccount && _submittedHazard != null) ...[
            Text(
              'Hazard report: ${_submittedHazard!.status.label}',
              style: const TextStyle(
                color: AuthBlue.navy,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              switch (_submittedHazard!.status) {
                HazardStatus.verified => 'Admin verification completed.',
                HazardStatus.resolved => 'Hazard resolved.',
                HazardStatus.expired => 'Hazard expired.',
                _ => 'Waiting for Admin review.',
              },
              style: const TextStyle(
                color: Color(0xFF48617E),
                fontSize: 13,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 10),
          ],

          if (_hazardRefreshError case final message?)
            Text(
              message,
              style: const TextStyle(color: Color(0xFFB42335), fontSize: 13),
            )
          else if (warnings.isEmpty)
            const Text(
              'No verified active warning returned '
              'for this trip.',
              style: TextStyle(
                color: Color(0xFF48617E),
                fontSize: 13,
                height: 1.5,
              ),
            )
          else
            for (final warning in warnings)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  warning.description ?? 'Verified route hazard',
                  style: const TextStyle(
                    color: Color(0xFFB42335),
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
        ],
      ),
    );
  }

  ButtonStyle _activeButtonStyle() {
    return FilledButton.styleFrom(
      backgroundColor: ImperialDesign.deepBlue,
      foregroundColor: Colors.white,
      disabledBackgroundColor: const Color(0xFFDCE5F0),
      disabledForegroundColor: const Color(0xFF8492A6),
      minimumSize: const Size.fromHeight(49),
      elevation: 0,
      textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      side: BorderSide.none,
    );
  }

  Widget _sessionContent(TripSession session) {
    final completed = session.status == TripSessionStatus.finished;

    final plan = _plan;

    final actions = TripSessionAction.values
        .where((action) => action.allows(session.status))
        .toList(growable: false);

    return ListenableBuilder(
      listenable: widget.plans.sessionChanges,
      builder: (context, _) {
        if (!widget.plans.canShowPrivateData) {
          return const WayhunterUnavailableView(
            title: 'Trip access unavailable',
            message: 'Sign in again to view your trip.',
          );
        }

        return AuthBlueBackground(
          child: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 2, 12, 5),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'Back',
                        onPressed: _busy
                            ? null
                            : () => Navigator.of(context).maybePop(),
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: AuthBlue.blue,
                        ),
                        icon: const Icon(Icons.arrow_back_rounded),
                      ),
                      const Expanded(child: _ActiveTripLogo()),
                      IconButton(
                        tooltip: 'Refresh trip status',
                        onPressed: _busy ? null : _recover,
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: AuthBlue.blue,
                        ),
                        icon: const Icon(Icons.refresh_rounded),
                      ),
                    ],
                  ),
                ),

                if (_busy)
                  const LinearProgressIndicator(
                    minHeight: 3,
                    color: AuthBlue.gold,
                  ),

                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(13, 4, 13, 17),
                    children: [
                      _animatedCard(
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    completed
                                        ? 'Completed Trip'
                                        : 'Active Trip',
                                    style: const TextStyle(
                                      color: AuthBlue.navy,
                                      fontSize: 31,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: -.7,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                const Icon(
                                  Icons.auto_awesome_rounded,
                                  color: AuthBlue.gold,
                                  size: 26,
                                ),
                              ],
                            ),
                            const SizedBox(height: 5),
                            Text(
                              completed
                                  ? 'Your adventure is complete.'
                                  : 'Your journey is '
                                        '${session.status.label.toLowerCase()}.',
                              style: const TextStyle(
                                color: Color(0xFF48617E),
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Container(
                              width: 105,
                              height: 3,
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [AuthBlue.gold, Color(0xFFFFE5A0)],
                                ),
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                          ],
                        ),
                        400,
                      ),

                      const SizedBox(height: 13),

                      _animatedCard(_tripSummary(session, plan), 500),

                      if (_notice case final message?) ...[
                        const SizedBox(height: 10),
                        _premiumCard(Text(message)),
                      ],

                      const SizedBox(height: 13),

                      if (plan != null)
                        _ActiveJourneyMap(
                          plan: plan,
                          api: widget.plans,
                          hazards: _activeMapHazards,
                          memoryPoints: _memoryPoints,
                          memoryLoading: _memoryPointsLoading,
                          memoryError: _memoryPointsError,
                          onMemoryTap: _openMapMemory,
                          nearbyEnabled: _nearbyEnabled,
                          nearbyLoading: _nearbyLoading,
                          nearbyMessage: _nearbyMessage,
                          nearbyPlaces: _activeNearbyPlaces,
                          gpsEnabled: _gpsEnabled,
                          nearbyCenter: _nearbyCenter,
                          onHazardTap: (warning) {
                            Navigator.of(context).pushNamed<void>(
                              tripHazardDetailsRoute,
                              arguments: HazardDetailsArgs(
                                plan: widget.reference.plan,
                                warning: warning,
                              ),
                            );
                          },
                        ),

                      const SizedBox(height: 13),

                      GridView.count(
                        crossAxisCount: 4,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        crossAxisSpacing: 7,
                        mainAxisSpacing: 7,
                        mainAxisExtent: 96,
                        children: [
                          _ActiveTripAction(
                            icon: Icons.travel_explore_rounded,
                            label: _nearbyEnabled ? 'Nearby ON' : 'Find nearby',
                            selected: _nearbyEnabled,
                            onTap: _busy || plan == null
                                ? null
                                : _toggleActiveNearby,
                          ),

                          _ActiveTripAction(
                            icon: Icons.warning_amber_rounded,
                            label: 'Report hazard',
                            onTap: _busy || completed ? null : _reportHazard,
                          ),

                          _ActiveTripAction(
                            icon: Icons.photo_camera_outlined,
                            label: 'Add memories',
                            onTap: _busy ? null : _openJourneyMemories,
                          ),

                          _ActiveTripAction(
                            icon: Icons.groups_outlined,
                            label: 'Trip friends',
                            onTap: _busy
                                ? null
                                : () => Navigator.of(context).pushNamed<void>(
                                    tripFriendsRoute,
                                    arguments: widget.reference.plan,
                                  ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 14),

                      _animatedCard(_tripTimeline(plan), 650),

                      const SizedBox(height: 13),

                      _hazardPanel(),
                    ],
                  ),
                ),

                Container(
                  padding: const EdgeInsets.fromLTRB(13, 12, 13, 10),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(23),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Color(0x2206469C),
                        blurRadius: 16,
                        offset: Offset(0, -4),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (completed)
                        _TravellerImperialButton(
                          child: FilledButton(
                            onPressed: () => Navigator.of(context).pop(),
                            style: _activeButtonStyle(),
                            child: const Text('Back to saved trip'),
                          ),
                        )
                      else ...[
                        if (_safeAt case final safeAt?)
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFE8F7EF),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Text(
                              'Safe check-in recorded at '
                              '${safeAt.toLocal()}',
                              style: const TextStyle(
                                color: Color(0xFF16865C),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          )
                        else
                          OutlinedButton.icon(
                            onPressed: _busy ? null : () => _checkIn(session),
                            icon: const Icon(
                              Icons.verified_user_outlined,
                              size: 23,
                            ),
                            label: const Text("I'm Safe"),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFF18764B),
                              backgroundColor: const Color(0xFFE7F6ED),
                              disabledForegroundColor: const Color(0xFF94A3B8),
                              disabledBackgroundColor: const Color(0xFFF0F3F7),
                              minimumSize: const Size.fromHeight(48),
                              textStyle: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                              side: const BorderSide(
                                color: Color(0xFF18764B),
                                width: 1.2,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),

                        if (_checkInError case final message?)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              message,
                              style: const TextStyle(color: Color(0xFFB42335)),
                            ),
                          ),

                        const SizedBox(height: 8),

                        if (actions.isNotEmpty)
                          Row(
                            children: [
                              for (final (index, action)
                                  in actions.indexed) ...[
                                if (index > 0) const SizedBox(width: 8),
                                Expanded(
                                  child: _TravellerImperialButton(
                                    child: FilledButton.icon(
                                      onPressed: _busy
                                          ? null
                                          : () => _change(action),
                                      style: _activeButtonStyle(),
                                      icon: Icon(
                                        action.label.toLowerCase().contains(
                                              'finish',
                                            )
                                            ? Icons.flag_rounded
                                            : action.label
                                                  .toLowerCase()
                                                  .contains('pause')
                                            ? Icons.pause_circle_outline
                                            : Icons.play_circle_outline,
                                        size: 20,
                                      ),
                                      label: Text(action.label),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),

                        TextButton.icon(
                          onPressed: _busy ? null : _recover,
                          icon: const Icon(Icons.refresh_rounded, size: 19),
                          label: const Text('Refresh trip status'),
                          style: TextButton.styleFrom(
                            foregroundColor: AuthBlue.blue,
                            textStyle: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ActiveTripLogo extends StatelessWidget {
  const _ActiveTripLogo();

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: .85, end: 1),
      duration: MediaQuery.of(context).disableAnimations
          ? Duration.zero
          : const Duration(milliseconds: 700),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) {
        return Transform.scale(scale: value, child: child);
      },
      child: Image.asset(
        'assets/images/branding/wayhunter_logo.png',
        height: 92,
        width: 220,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
        semanticLabel: 'WAYHUNTER',
      ),
    );
  }
}

class _ActiveTripPulse extends StatefulWidget {
  const _ActiveTripPulse({required this.color, required this.animated});

  final Color color;
  final bool animated;

  @override
  State<_ActiveTripPulse> createState() => _ActiveTripPulseState();
}

class _ActiveTripPulseState extends State<_ActiveTripPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(_ActiveTripPulse oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncAnimation();
  }

  void _syncAnimation() {
    if (widget.animated &&
        !const bool.fromEnvironment('WAYHUNTER_STATIC_DECORATIONS') &&
        !MediaQuery.of(context).disableAnimations) {
      if (!_controller.isAnimating) {
        _controller.repeat(reverse: true);
      }
    } else {
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return SizedBox(
          width: 15,
          height: 15,
          child: Center(
            child: Container(
              width: 9 + 5 * _controller.value,
              height: 9 + 5 * _controller.value,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: widget.color,
                boxShadow: [
                  BoxShadow(
                    color: widget.color.withValues(alpha: .3),
                    blurRadius: 6,
                    spreadRadius: 2 * _controller.value,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ActiveTripAction extends StatelessWidget {
  const _ActiveTripAction({
    required this.icon,
    required this.label,
    this.onTap,
    this.selected = false,
  });

  final bool selected;
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final hazard = icon == Icons.warning_amber_rounded;
    final animate = ImperialDesign.motionEnabled(context);

    final accent = !enabled
        ? const Color(0xFF94A3B8)
        : hazard
        ? const Color(0xFFB42318)
        : ImperialDesign.blue;

    final iconColor = selected ? Colors.white : accent;

    final iconBackground = selected
        ? Colors.white.withValues(alpha: 0.15)
        : hazard
        ? const Color(0xFFFFEEEE)
        : const Color(0xFFEAF3FF);

    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      child: AnimatedContainer(
        duration: animate ? const Duration(milliseconds: 220) : Duration.zero,
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          color: selected ? ImperialDesign.deepBlue : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: enabled ? ImperialDesign.sapphire : const Color(0xFFD6E1EC),
            width: 1.2,
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x2006469C),
              blurRadius: 10,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 6),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: iconBackground,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      alignment: Alignment.center,
                      child: Icon(icon, color: iconColor, size: 23),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: selected
                            ? Colors.white
                            : enabled
                            ? ImperialDesign.navy
                            : const Color(0xFF94A3B8),
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        height: 1.2,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ActiveJourneyMap extends StatefulWidget {
  const _ActiveJourneyMap({
    required this.plan,
    required this.api,
    required this.hazards,
    required this.memoryPoints,
    required this.memoryLoading,
    required this.memoryError,
    required this.onMemoryTap,
    required this.nearbyEnabled,
    required this.nearbyLoading,
    required this.nearbyMessage,
    required this.nearbyPlaces,
    required this.gpsEnabled,
    required this.nearbyCenter,
    required this.onHazardTap,
  });

  final List<HazardWarning> hazards;
  final List<_JourneyMemoryPoint> memoryPoints;
  final bool memoryLoading;
  final String? memoryError;
  final ValueChanged<_JourneyMemoryPoint> onMemoryTap;

  final bool nearbyEnabled;
  final bool nearbyLoading;
  final String? nearbyMessage;
  final bool gpsEnabled;
  final TravellerCoordinates? nearbyCenter;
  final ValueChanged<HazardWarning> onHazardTap;
  final List<({NearbyCategory category, TravellerPlace place})> nearbyPlaces;

  final TripPlan plan;
  final TripPlansApi api;

  @override
  State<_ActiveJourneyMap> createState() => _ActiveJourneyMapState();
}

class _ActiveJourneyMapState extends State<_ActiveJourneyMap> {
  Future<TripRoutePreview>? _preview;

  TripRoutePreview? _alternativePreview;

  bool _alternativeLoading = false;

  String? _alternativeMessage;

  int _alternativeGeneration = 0;

  String _hazardSignature(List<HazardWarning> warnings) {
    final entries =
        warnings
            .map(
              (warning) =>
                  '${warning.latitude}:${warning.longitude}:'
                  '${warning.verified}:${warning.status}',
            )
            .toList()
          ..sort();

    return entries.join('|');
  }

  void _clearAlternative() {
    _alternativeGeneration++;
    _alternativePreview = null;
    _alternativeLoading = false;
    _alternativeMessage = null;
  }

  Future<void> _findAlternative() async {
    if (_alternativeLoading ||
        widget.hazards.isEmpty ||
        !widget.api.canShowPrivateData) {
      return;
    }

    final generation = ++_alternativeGeneration;

    final api = widget.api;
    final planId = widget.plan.id;

    final hazardSignature = _hazardSignature(widget.hazards);

    bool current() =>
        mounted &&
        generation == _alternativeGeneration &&
        identical(widget.api, api) &&
        widget.plan.id == planId &&
        api.canShowPrivateData &&
        hazardSignature == _hazardSignature(widget.hazards);

    setState(() {
      _alternativeLoading = true;
      _alternativeMessage = null;
    });

    try {
      final result = await api.previewAlternativeRoute(planId);

      if (!current()) return;

      setState(() {
        _alternativePreview = result;
        _alternativeMessage =
            'Alternative route checked against known '
            'verified hazards. Follow local road warnings.';
      });
    } on ApiException catch (error) {
      if (!current()) return;

      setState(() {
        _alternativePreview = null;

        _alternativeMessage = switch (error.apiCode) {
          'NO_ACTIVE_ROUTE_HAZARDS' =>
            'No active route hazard requires avoidance.',

          'TOO_MANY_ROUTE_HAZARDS' =>
            'Too many reported hazards to calculate '
                'an alternative route.',

          'ALTERNATIVE_STILL_NEAR_HAZARD' =>
            'The alternative still passes near a known '
                'hazard. No suitable alternative was returned.',

          'INVALID_SAVED_ROUTE' => 'The saved trip route is incomplete.',

          _ => switch (error.statusCode) {
            401 || 403 => 'Your account cannot access this route.',

            429 => 'Daily route calculation limit reached.',

            503 => 'Mapbox alternative routing is unavailable.',

            _ => 'No verified hazard-avoiding alternative route is available.',
          },
        };
      });
    } catch (_) {
      if (current()) {
        setState(() {
          _alternativePreview = null;
          _alternativeMessage =
              'No verified hazard-avoiding alternative route is available.';
        });
      }
    } finally {
      if (current()) {
        setState(() => _alternativeLoading = false);
      }
    }
  }

  Widget _alternativeRouteControls() {
    final active = _alternativePreview != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),

        if (_alternativeLoading)
          const LinearProgressIndicator(color: AuthBlue.gold),

        if (_alternativeMessage case final message?)
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 10),
            child: Text(
              message,
              style: TextStyle(
                color: active ? AuthBlue.navy : const Color(0xFFA82D35),
                fontSize: 13,
                height: 1.4,
              ),
            ),
          ),

        if (active)
          OutlinedButton.icon(
            onPressed: () {
              setState(_clearAlternative);
            },
            icon: const Icon(Icons.undo_rounded),
            label: const Text('Show Original Route'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AuthBlue.blue,
              minimumSize: const Size.fromHeight(48),
              side: const BorderSide(color: ImperialDesign.sapphire),
            ),
          )
        else if (widget.hazards.isNotEmpty)
          _TravellerImperialButton(
            child: FilledButton.icon(
              onPressed: _alternativeLoading ? null : _findAlternative,
              icon: const Icon(Icons.alt_route_rounded),
              label: Text(
                _alternativeLoading
                    ? 'Calculating alternative...'
                    : 'Find Alternative Route',
              ),
              style: FilledButton.styleFrom(
                backgroundColor: AuthBlue.blue,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(50),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: const BorderSide(color: ImperialDesign.sapphire),
                ),
              ),
            ),
          ),

        if (active)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'Alternative preview only. '
              'The saved trip is unchanged. '
              'Road safety is not guaranteed.',
              style: TextStyle(
                color: Color(0xFF64748B),
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ),
      ],
    );
  }

  String _signature(TripPlan plan) {
    return plan.stops
        .map(
          (stop) =>
              '${stop.id}:${stop.order}:'
              '${stop.latitude}:${stop.longitude}',
        )
        .join('|');
  }

  void _loadPreview() {
    _clearAlternative();
    _preview = TripRoutePreview.supportsStops(widget.plan.stops)
        ? (widget.api.previewRoute(widget.plan)..ignore())
        : null;
  }

  @override
  void initState() {
    super.initState();
    _loadPreview();
  }

  @override
  void didUpdateWidget(_ActiveJourneyMap oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.api != widget.api ||
        oldWidget.plan.id != widget.plan.id ||
        _signature(oldWidget.plan) != _signature(widget.plan)) {
      _loadPreview();
    } else if (_hazardSignature(oldWidget.hazards) !=
        _hazardSignature(widget.hazards)) {
      _clearAlternative();
    }
  }

  Widget _message(String message, {bool retry = false}) {
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 180),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFFF4F9FF),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: const Color(0xFFD5E6F8)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 65,
            height: 65,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: const Color(0xFFE2EEFF),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: ImperialDesign.sapphire),
            ),
            child: const Icon(
              Icons.map_outlined,
              color: ImperialDesign.blue,
              size: 34,
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Route preview unavailable',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: ImperialDesign.navy,
              fontSize: 17,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Color(0xFF526B88),
              fontSize: 13,
              height: 1.5,
            ),
          ),
          if (retry) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () {
                setState(_loadPreview);
              },
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Retry route'),
              style: OutlinedButton.styleFrom(
                foregroundColor: ImperialDesign.blue,
                side: const BorderSide(color: ImperialDesign.sapphire),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return RoyalGoldEffect(
      mode: RoyalGoldMode.frame,
      child: _buildImperialJourneyMap(context),
    );
  }

  Widget _buildImperialJourneyMap(BuildContext context) {
    final preview = _preview;

    return Container(
      padding: const EdgeInsets.all(9),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: ImperialDesign.cardRadius,
        border: Border.all(color: ImperialDesign.sapphire),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1810469C),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.all(7),
            child: Row(
              children: [
                Icon(Icons.map_outlined, color: AuthBlue.blue, size: 25),
                SizedBox(width: 9),
                Expanded(
                  child: Text(
                    'Your journey map',
                    style: TextStyle(
                      color: AuthBlue.navy,
                      fontSize: 19,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
            ),
          ),

          if (preview == null)
            _message(
              'Route map needs 2 to 25 saved locations '
              'with valid coordinates.',
            )
          else
            FutureBuilder<TripRoutePreview>(
              future: preview,
              builder: (context, snapshot) {
                if (!widget.api.canShowPrivateData) {
                  return _message('Trip access unavailable.');
                }

                if (snapshot.connectionState != ConnectionState.done) {
                  return const SizedBox(
                    height: 250,
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircularProgressIndicator(color: AuthBlue.blue),
                          SizedBox(height: 12),
                          Text('Calculating your route...'),
                        ],
                      ),
                    ),
                  );
                }

                if (snapshot.hasError) {
                  final limit =
                      snapshot.error is ApiException &&
                      (snapshot.error as ApiException).statusCode == 429;

                  return _message(
                    limit
                        ? 'Daily route preview limit reached.'
                        : 'Could not calculate the route.',
                    retry: !limit,
                  );
                }

                final result = _alternativePreview ?? snapshot.requireData;

                final stops = [
                  ...widget.plan.stops,
                ]..sort((first, second) => first.order.compareTo(second.order));

                return Column(
                  children: [
                    if (_alternativePreview != null)
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEAF4FF),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: ImperialDesign.sapphire),
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.alt_route_rounded, color: AuthBlue.blue),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Alternative Route Preview',
                                style: TextStyle(
                                  color: AuthBlue.navy,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(17),
                      child: SizedBox(
                        height: 285,
                        child: _ActiveRouteCanvas(
                          key: ObjectKey(result),
                          preview: result,
                          stops: stops,
                          hazards: widget.hazards,
                          memoryPoints: widget.memoryPoints,
                          nearbyPlaces: widget.nearbyEnabled
                              ? widget.nearbyPlaces
                              : const [],
                          gpsEnabled: widget.gpsEnabled,
                          nearbyCenter: widget.nearbyCenter,
                          onMemoryTap: widget.onMemoryTap,
                          onHazardTap: widget.onHazardTap,
                        ),
                      ),
                    ),

                    if (widget.hazards.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFEEEE),
                          borderRadius: BorderRadius.circular(15),
                          border: Border.all(color: const Color(0xFFE8A0A0)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.warning_amber_rounded,
                                  color: Color(0xFFC74646),
                                  size: 28,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    '${widget.hazards.length} verified route warning(s)',
                                    style: const TextStyle(
                                      color: Color(0xFFA82D35),
                                      fontSize: 17,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            for (final warning in widget.hazards)
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: const Icon(
                                  Icons.location_on,
                                  color: Color(0xFFC74646),
                                ),
                                title: Text(
                                  warning.description ??
                                      'Verified route hazard',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFFA82D35),
                                  ),
                                ),
                                subtitle: Text(
                                  'Photo captured: ${warning.photoCapturedAtUtc.toLocal()}\n'
                                  'Location: ${warning.latitude?.toStringAsFixed(5) ?? 'unavailable'}, ${warning.longitude?.toStringAsFixed(5) ?? 'unavailable'}',
                                ),
                                trailing: const Icon(
                                  Icons.chevron_right_rounded,
                                ),
                                onTap: () => widget.onHazardTap(warning),
                              ),
                            const Text(
                              'Check local road conditions '
                              'before continuing.',
                              style: TextStyle(
                                color: Color(0xFFA82D35),
                                fontSize: 13,
                              ),
                            ),
                            _alternativeRouteControls(),
                          ],
                        ),
                      ),
                    ],

                    if (widget.memoryLoading ||
                        widget.memoryError != null ||
                        widget.memoryPoints.isNotEmpty) ...[
                      const SizedBox(height: 10),

                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Colors.white, Color(0xFFFFF8E5)],
                          ),
                          borderRadius: BorderRadius.circular(17),
                          border: Border.all(color: ImperialDesign.sapphire),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.photo_album_outlined,
                                  color: Color(0xFFB8860B),
                                  size: 29,
                                ),
                                const SizedBox(width: 9),
                                const Expanded(
                                  child: Text(
                                    'Journey memories',
                                    style: TextStyle(
                                      color: AuthBlue.navy,
                                      fontSize: 19,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ),
                                Text(
                                  '${widget.memoryPoints.length}',
                                  style: const TextStyle(
                                    color: Color(0xFFB8860B),
                                    fontSize: 20,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ],
                            ),

                            if (widget.memoryLoading)
                              const LinearProgressIndicator(
                                color: AuthBlue.gold,
                              ),

                            if (widget.memoryError case final message?)
                              Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Text(message),
                              ),

                            for (final point in widget.memoryPoints)
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: MemoryThumbnail(
                                  key: ValueKey(point.memory.id),
                                  memory: point.memory,
                                  size: 52,
                                ),
                                title: Text(
                                  point.memory.caption.isEmpty
                                      ? 'Journey memory'
                                      : point.memory.caption,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AuthBlue.navy,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 15,
                                  ),
                                ),
                                subtitle: Text(
                                  '${point.locationName} - Private',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                trailing: const Icon(
                                  Icons.chevron_right_rounded,
                                  color: Color(0xFFB8860B),
                                ),
                                onTap: () => widget.onMemoryTap(point),
                              ),
                          ],
                        ),
                      ),
                    ],
                    if (widget.nearbyEnabled) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEAF4FF),
                          borderRadius: BorderRadius.circular(15),
                          border: Border.all(color: ImperialDesign.sapphire),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Row(
                              children: [
                                Icon(
                                  Icons.travel_explore_rounded,
                                  color: AuthBlue.blue,
                                ),
                                SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Nearby places - 1 km',
                                    style: TextStyle(
                                      color: AuthBlue.navy,
                                      fontSize: 17,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 9),
                            if (widget.nearbyLoading)
                              const LinearProgressIndicator(
                                color: AuthBlue.blue,
                              ),
                            Wrap(
                              spacing: 7,
                              runSpacing: 5,
                              children: [
                                for (final category in NearbyCategory.values)
                                  Chip(
                                    avatar: Icon(
                                      _activeNearbyIcon(category),
                                      size: 17,
                                      color: _activeNearbyColor(category),
                                    ),
                                    label: Text(category.label),
                                    backgroundColor: Colors.white,
                                    side: const BorderSide(
                                      color: Color(0xFFC5DDF4),
                                    ),
                                  ),
                              ],
                            ),
                            if (widget.nearbyMessage case final message?) ...[
                              const SizedBox(height: 8),
                              Text(
                                message,
                                style: const TextStyle(
                                  color: AuthBlue.navy,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                            for (final item in widget.nearbyPlaces.take(12))
                              ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                leading: Icon(
                                  _activeNearbyIcon(item.category),
                                  color: _activeNearbyColor(item.category),
                                ),
                                title: Text(item.place.name),
                                subtitle: Text(
                                  '${item.category.label} - '
                                  '${item.place.provider}',
                                ),
                              ),
                            if (widget.nearbyPlaces.length > 12)
                              const Text(
                                'More returned locations are shown on the map.',
                              ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),

                    Row(
                      children: [
                        Expanded(
                          child: _mapStat(
                            Icons.route_rounded,
                            '${result.distanceKm.toStringAsFixed(1)} km',
                            _alternativePreview == null
                                ? 'Route distance'
                                : 'Alternative distance',
                          ),
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: _mapStat(
                            Icons.schedule_rounded,
                            '${result.durationMinutes.round()} min',
                            'Estimated time',
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 7),

                    Text(
                      '${result.provider} estimate. '
                      'Live traffic not included.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Color(0xFF64748B),
                        fontSize: 11,
                      ),
                    ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _mapStat(IconData icon, String value, String label) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF4FF),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        children: [
          Icon(icon, color: AuthBlue.blue, size: 21),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: const TextStyle(
                    color: AuthBlue.navy,
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Text(
                  label,
                  style: const TextStyle(
                    color: Color(0xFF64748B),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ActiveRouteCanvas extends StatefulWidget {
  const _ActiveRouteCanvas({
    super.key,
    required this.preview,
    required this.stops,
    required this.hazards,
    required this.memoryPoints,
    required this.nearbyPlaces,
    required this.gpsEnabled,
    required this.nearbyCenter,
    required this.onMemoryTap,
    required this.onHazardTap,
  });

  final ValueChanged<_JourneyMemoryPoint> onMemoryTap;
  final ValueChanged<HazardWarning> onHazardTap;

  final List<HazardWarning> hazards;
  final List<_JourneyMemoryPoint> memoryPoints;
  final List<({NearbyCategory category, TravellerPlace place})> nearbyPlaces;
  final bool gpsEnabled;
  final TravellerCoordinates? nearbyCenter;

  final TripRoutePreview preview;
  final List<TripStop> stops;

  @override
  State<_ActiveRouteCanvas> createState() => _ActiveRouteCanvasState();
}

class _ActiveRouteCanvasState extends State<_ActiveRouteCanvas> {
  mapbox.PointAnnotationManager? _overlayMarkers;
  mapbox.PointAnnotationManager? _memoryPhotoMarkers;
  mapbox.Cancelable? _memoryTapEvents;
  mapbox.Cancelable? _hazardTapEvents;

  final Map<String, _JourneyMemoryPoint> _memoryAnnotations = {};
  final Map<String, HazardWarning> _hazardAnnotations = {};

  int _photoGeneration = 0;
  TravellerCoordinates? _focusedNearbyCenter;

  bool _photosDrawing = false;
  bool _photosPending = false;

  bool _overlayDrawing = false;
  bool _overlayPending = false;
  bool _locationPuckEnabled = false;
  String? _overlayError;

  @override
  void didUpdateWidget(_ActiveRouteCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.nearbyCenter != widget.nearbyCenter) {
      unawaited(_syncNearbyCamera());
    }

    unawaited(_syncMapOverlays());

    if (_memorySignature(oldWidget.memoryPoints) !=
        _memorySignature(widget.memoryPoints)) {
      unawaited(_syncMemoryPhotoPins());
    }
  }

  String _memorySignature(List<_JourneyMemoryPoint> points) {
    return points
        .map(
          (point) =>
              '${point.memory.id}:${point.memory.updatedAtUtc}:'
              '${point.latitude}:${point.longitude}:'
              '${point.memory.media?.contentLength}',
        )
        .join('|');
  }

  Future<void> _syncNearbyCamera() async {
    final map = _map;

    if (map == null || !_ready || !mounted) return;

    final center = widget.nearbyCenter;

    if (center == _focusedNearbyCenter) return;

    try {
      if (center == null) {
        await _fitRoute();
      } else {
        await map.setCamera(
          mapbox.CameraOptions(
            center: mapbox.Point(
              coordinates: mapbox.Position(center.longitude, center.latitude),
            ),
            zoom: 14.5,
            pitch: 0,
            bearing: 0,
          ),
        );
      }

      if (mounted) {
        _focusedNearbyCenter = center;
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _overlayError = 'Could not change map focus.';
        });
      }
    }
  }

  Future<Uint8List> _makePhotoMarker(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(
      bytes,
      targetWidth: 112,
      targetHeight: 112,
    );

    try {
      final frame = await codec.getNextFrame();

      try {
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);

        const bounds = Rect.fromLTWH(0, 0, 128, 128);

        final border = RRect.fromRectAndRadius(
          bounds,
          const Radius.circular(20),
        );

        canvas.drawRRect(border, Paint()..color = const Color(0xFFD4AF37));

        final inner = RRect.fromRectAndRadius(
          const Rect.fromLTWH(5, 5, 118, 118),
          const Radius.circular(15),
        );

        canvas.save();
        canvas.clipRRect(inner);

        canvas.drawImageRect(
          frame.image,
          Rect.fromLTWH(
            0,
            0,
            frame.image.width.toDouble(),
            frame.image.height.toDouble(),
          ),
          const Rect.fromLTWH(5, 5, 118, 118),
          Paint()..filterQuality = FilterQuality.medium,
        );

        canvas.restore();

        final picture = recorder.endRecording();

        try {
          final image = await picture.toImage(128, 128);

          try {
            final data = await image.toByteData(format: ui.ImageByteFormat.png);

            if (data == null) {
              throw StateError('Could not create photo marker.');
            }

            return data.buffer.asUint8List(
              data.offsetInBytes,
              data.lengthInBytes,
            );
          } finally {
            image.dispose();
          }
        } finally {
          picture.dispose();
        }
      } finally {
        frame.image.dispose();
      }
    } finally {
      codec.dispose();
    }
  }

  Future<void> _syncMemoryPhotoPins() async {
    final generation = ++_photoGeneration;

    if (_photosDrawing) {
      _photosPending = true;
      return;
    }

    final map = _map;

    if (!mounted || map == null || !_ready) {
      return;
    }

    final services = context
        .getInheritedWidgetOfExactType<FoundationServices>();

    if (services == null) return;

    final api = TripMemoriesApi(services.api, services.session);

    bool current() =>
        mounted && generation == _photoGeneration && api.isCurrentAccount;

    _photosDrawing = true;

    try {
      final manager = _memoryPhotoMarkers ??= await map.annotations
          .createPointAnnotationManager();

      if (!current()) return;

      _memoryTapEvents?.cancel();

      _memoryAnnotations.clear();

      await manager.deleteAll();

      if (!current()) return;

      _memoryTapEvents = manager.tapEvents(
        onTap: (annotation) {
          if (!current()) return;

          final point = _memoryAnnotations[annotation.id];

          if (point != null) {
            widget.onMemoryTap(point);
          }
        },
      );

      // Limit native map photo markers to 12 per journey.
      // All remaining memories stay accessible in the album.

      final points = widget.memoryPoints.take(12).toList();

      for (final point in points) {
        if (!current()) return;

        final type = point.memory.media?.contentType;

        Uint8List? image;

        if (type == 'image/jpeg' || type == 'image/png') {
          try {
            final bytes = await api.downloadMedia(
              point.memory.tripPlanId,
              point.memory,
            );

            if (!current()) return;

            image = await _makePhotoMarker(bytes);
          } catch (_) {
            // Keep an honest text marker if media is unavailable.
          }
        }

        if (!current()) return;

        final annotation = await manager.create(
          mapbox.PointAnnotationOptions(
            geometry: mapbox.Point(
              coordinates: mapbox.Position(point.longitude, point.latitude),
            ),
            image: image,
            iconSize: image == null ? null : .55,
            textField: image != null
                ? null
                : type == 'video/mp4'
                ? 'VIDEO'
                : type == null
                ? 'MEMORY'
                : 'PHOTO',
            textSize: 15,
            textColor: const Color(0xFFB8860B).toARGB32(),
            textHaloColor: Colors.white.toARGB32(),
            textHaloWidth: 3,
            textOffset: [0.0, 1.4],
          ),
        );

        if (!current()) return;

        _memoryAnnotations[annotation.id] = point;
      }
    } catch (_) {
      if (current()) {
        setState(() {
          _overlayError = 'Some private memory pins could not be displayed.';
        });
      }
    } finally {
      _photosDrawing = false;

      if (mounted && _photosPending) {
        _photosPending = false;
        unawaited(_syncMemoryPhotoPins());
      }
    }
  }

  Future<void> _syncMapOverlays() async {
    final map = _map;

    if (map == null || !_ready || !mounted) return;

    if (_overlayDrawing) {
      _overlayPending = true;
      return;
    }

    _overlayDrawing = true;

    try {
      do {
        _overlayPending = false;

        final manager = _overlayMarkers ??= await map.annotations
            .createPointAnnotationManager();

        if (!mounted) return;

        await manager.deleteAll();

        if (!mounted) return;

        final markers = <mapbox.PointAnnotationOptions>[
          for (final item in widget.nearbyPlaces)
            mapbox.PointAnnotationOptions(
              geometry: mapbox.Point(
                coordinates: mapbox.Position(
                  item.place.longitude.toDouble(),
                  item.place.latitude.toDouble(),
                ),
              ),
              textField:
                  '${_activeNearbySymbol(item.category)} '
                  '${item.place.name}',
              textSize: 13,
              textColor: _activeNearbyColor(item.category).toARGB32(),
              textHaloColor: Colors.white.toARGB32(),
              textHaloWidth: 2,
            ),

          for (final warning in widget.hazards)
            if (warning.verified &&
                warning.isActiveAt(DateTime.now().toUtc()) &&
                warning.latitude != null &&
                warning.longitude != null)
              mapbox.PointAnnotationOptions(
                geometry: mapbox.Point(
                  coordinates: mapbox.Position(
                    warning.longitude!,
                    warning.latitude!,
                  ),
                ),
                textField: '! HAZARD',
                textSize: 19,
                textColor: const Color(0xFFC74646).toARGB32(),
                textHaloColor: Colors.white.toARGB32(),
                textHaloWidth: 3,
              ),
        ];

        _hazardTapEvents?.cancel();

        _hazardAnnotations.clear();

        if (markers.isNotEmpty) {
          final created = await manager.createMulti(markers);

          if (!mounted) return;

          final active = widget.hazards
              .where(
                (warning) =>
                    warning.verified &&
                    warning.isActiveAt(DateTime.now().toUtc()) &&
                    warning.latitude != null &&
                    warning.longitude != null,
              )
              .toList();

          for (final annotation in created) {
            if (annotation == null || annotation.textField != '! HAZARD') {
              continue;
            }

            final coordinates = annotation.geometry.coordinates;

            for (final warning in active) {
              if ((coordinates.lng.toDouble() - warning.longitude!).abs() <
                      .000001 &&
                  (coordinates.lat.toDouble() - warning.latitude!).abs() <
                      .000001) {
                _hazardAnnotations[annotation.id] = warning;
                break;
              }
            }
          }
        }

        _hazardTapEvents = manager.tapEvents(
          onTap: (annotation) {
            if (!mounted) return;

            final warning = _hazardAnnotations[annotation.id];

            if (warning != null &&
                warning.verified &&
                warning.isActiveAt(DateTime.now().toUtc())) {
              widget.onHazardTap(warning);
            }
          },
        );

        if (!mounted) return;

        if (widget.gpsEnabled && !_locationPuckEnabled) {
          await map.location.updateSettings(
            mapbox.LocationComponentSettings(
              enabled: true,
              pulsingEnabled: true,
              showAccuracyRing: true,
            ),
          );

          if (!mounted) return;

          _locationPuckEnabled = true;
        }

        if (_overlayError != null) {
          setState(() => _overlayError = null);
        }
      } while (mounted && _overlayPending);
    } on Exception {
      if (mounted) {
        setState(() {
          _overlayError = 'Some map overlays could not be displayed.';
        });
      }
    } finally {
      _overlayDrawing = false;
    }
  }

  late final bool _configured = configureMapboxAccessToken();

  mapbox.MapboxMap? _map;

  bool _loaded = false;
  bool _drawing = false;
  bool _ready = false;

  String? _error;
  Timer? _timeout;

  List<mapbox.Point> get _cameraPoints => [
    for (final point in widget.preview.geometry)
      mapbox.Point(
        coordinates: mapbox.Position(point.longitude, point.latitude),
      ),
    for (final stop in widget.stops)
      mapbox.Point(
        coordinates: mapbox.Position(
          stop.longitude!.toDouble(),
          stop.latitude!.toDouble(),
        ),
      ),
  ];

  @override
  void initState() {
    super.initState();

    if (_configured) {
      _timeout = Timer(const Duration(seconds: 25), () {
        if (mounted && !_ready) {
          setState(() {
            _error = 'Mapbox could not load the map.';
          });
        }
      });
    }
  }

  Future<void> _fitRoute() async {
    final map = _map;

    if (map == null) return;

    final camera = await map.cameraForCoordinates(
      _cameraPoints,
      mapbox.MbxEdgeInsets(top: 40, bottom: 40, left: 35, right: 35),
      null,
      null,
    );

    if (mounted) {
      await map.setCamera(camera);
    }
  }

  Future<void> _draw() async {
    final map = _map;

    if (map == null || !_loaded || _drawing || _ready || _error != null) {
      return;
    }

    _drawing = true;

    try {
      final line = await map.annotations.createPolylineAnnotationManager();

      if (!mounted) return;

      final geometry = mapbox.LineString(
        coordinates: [
          for (final point in widget.preview.geometry)
            mapbox.Position(point.longitude, point.latitude),
        ],
      );

      await line.create(
        mapbox.PolylineAnnotationOptions(
          geometry: geometry,
          lineColor: Colors.white.toARGB32(),
          lineWidth: 9,
        ),
      );

      if (!mounted) return;

      await line.create(
        mapbox.PolylineAnnotationOptions(
          geometry: geometry,
          lineColor: const Color(0xFF0876D5).toARGB32(),
          lineWidth: 5,
        ),
      );

      if (!mounted) return;

      final markers = await map.annotations.createPointAnnotationManager();

      if (!mounted) return;

      await markers.createMulti([
        for (final (index, stop) in widget.stops.indexed)
          mapbox.PointAnnotationOptions(
            geometry: mapbox.Point(
              coordinates: mapbox.Position(
                stop.longitude!.toDouble(),
                stop.latitude!.toDouble(),
              ),
            ),
            textField: index == 0
                ? 'Start'
                : index == widget.stops.length - 1
                ? 'End'
                : '${index + 1}',
            textSize: 17,
            textColor:
                (index == 0
                        ? const Color(0xFF16865C)
                        : index == widget.stops.length - 1
                        ? const Color(0xFFC74646)
                        : AuthBlue.blue)
                    .toARGB32(),
            textHaloColor: Colors.white.toARGB32(),
            textHaloWidth: 3,
          ),
      ]);

      if (!mounted) return;

      await _fitRoute();

      if (!mounted) return;

      _timeout?.cancel();

      setState(() {
        _ready = true;
        _error = null;
      });
      unawaited(_syncMapOverlays());
      unawaited(_syncMemoryPhotoPins());
      unawaited(_syncNearbyCamera());
    } on Exception {
      _timeout?.cancel();

      if (mounted) {
        setState(() {
          _error = 'Could not display the saved route.';
        });
      }
    } finally {
      _drawing = false;
    }
  }

  @override
  void dispose() {
    _photoGeneration++;
    _timeout?.cancel();
    _memoryTapEvents?.cancel();
    _hazardTapEvents?.cancel();
    _memoryAnnotations.clear();
    _hazardAnnotations.clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_configured) {
      return const Center(child: Text('Mapbox configuration unavailable.'));
    }

    final first = widget.preview.geometry.first;

    return Stack(
      fit: StackFit.expand,
      children: [
        mapbox.MapWidget(
          viewport: mapbox.CameraViewportState(
            center: mapbox.Point(
              coordinates: mapbox.Position(first.longitude, first.latitude),
            ),
            zoom: 11,
          ),
          onMapCreated: (map) {
            _map = map;
            unawaited(_draw());
          },
          onMapLoadedListener: (_) {
            _loaded = true;
            unawaited(_draw());
          },
          onMapLoadErrorListener: (_) {
            if (mounted && !_ready) {
              setState(() {
                _error = 'Mapbox map unavailable.';
              });
            }
          },
        ),

        if (!_ready)
          Center(
            child: Card(
              color: Colors.white,
              child: Padding(
                padding: const EdgeInsets.all(13),
                child: Text(
                  _error ?? 'Loading journey map...',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AuthBlue.navy,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),

        if (_overlayError case final message?)
          Positioned(
            left: 8,
            right: 8,
            bottom: 32,
            child: Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Text(
                  message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ),
          ),

        if (_ready)
          Positioned(
            top: 10,
            right: 10,
            child: Material(
              elevation: 4,
              color: Colors.white,
              borderRadius: BorderRadius.circular(15),
              child: IconButton(
                tooltip: 'Fit full route',
                onPressed: () async {
                  try {
                    await _fitRoute();
                  } on Exception {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Could not fit the route.'),
                        ),
                      );
                    }
                  }
                },
                icon: const Icon(
                  Icons.center_focus_strong_rounded,
                  color: AuthBlue.blue,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

Color _activeNearbyColor(NearbyCategory category) => switch (category) {
  NearbyCategory.food => const Color(0xFFBA6500),
  NearbyCategory.hospital => const Color(0xFFC74646),
  NearbyCategory.fuel => const Color(0xFF0866CC),
  NearbyCategory.police => const Color(0xFF3548A0),
  NearbyCategory.atm => const Color(0xFF784AC6),
  NearbyCategory.attraction => const Color(0xFF16865C),
};

IconData _activeNearbyIcon(NearbyCategory category) => switch (category) {
  NearbyCategory.food => Icons.restaurant_rounded,
  NearbyCategory.hospital => Icons.local_hospital_rounded,
  NearbyCategory.fuel => Icons.local_gas_station_rounded,
  NearbyCategory.police => Icons.local_police_outlined,
  NearbyCategory.atm => Icons.local_atm_rounded,
  NearbyCategory.attraction => Icons.landscape_rounded,
};

String _activeNearbySymbol(NearbyCategory category) => switch (category) {
  NearbyCategory.food => 'FOOD',
  NearbyCategory.hospital => '+',
  NearbyCategory.fuel => 'FUEL',
  NearbyCategory.police => 'POLICE',
  NearbyCategory.atm => 'ATM',
  NearbyCategory.attraction => 'PLACE',
};

class _TravellerImperialButton extends StatelessWidget {
  const _TravellerImperialButton({required this.child});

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
