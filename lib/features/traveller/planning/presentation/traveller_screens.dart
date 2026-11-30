import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:wayhunter_mobile/app/bootstrap/foundation_services.dart';
import 'package:wayhunter_mobile/app/router/app_routes.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_controls.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_page.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_states.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_surface.dart';
import 'package:wayhunter_mobile/features/traveller/active_trip/data/trip_sessions_api.dart';
import 'package:wayhunter_mobile/features/traveller/active_trip/domain/trip_session.dart';
import 'package:wayhunter_mobile/features/traveller/active_trip/presentation/active_trip_screen.dart';
import 'package:wayhunter_mobile/features/friends/presentation/friends_screen.dart';
import 'package:wayhunter_mobile/features/safety/presentation/safety_screens.dart';
import 'package:wayhunter_mobile/features/traveller/planning/data/trip_plans_api.dart';
import 'package:wayhunter_mobile/features/traveller/planning/domain/trip_plan.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/ai_trip_planning_screen.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/suggested_trips_screens.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/traveller_discovery_screens.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/trip_editor.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/trip_plan_widgets.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/trip_route_review.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/traveller_location_picker.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/traveller_place_picker.dart';
import 'package:wayhunter_mobile/shared/domain/models/navigation_refs.dart';

class TravellerHome extends StatelessWidget {
  const TravellerHome({super.key});

  @override
  Widget build(BuildContext context) => TripContent(
    title: 'Traveller',
    children: [
      WayhunterSurfaceCard(
        child: WayhunterButton.primary(
          label: 'Create new trip',
          onPressed: () =>
              Navigator.of(context).pushNamed<void>(createTripRoute),
        ),
      ),
      WayhunterSurfaceCard(
        child: WayhunterButton.secondary(
          label: 'My Plans',
          onPressed: () =>
              Navigator.of(context).pushNamed<void>(myTripPlansRoute),
        ),
      ),
      WayhunterSurfaceCard(
        child: WayhunterButton.secondary(
          label: 'Suggested Trips',
          onPressed: () =>
              Navigator.of(context).pushNamed<void>(suggestedTripsRoute),
        ),
      ),
      WayhunterSurfaceCard(
        child: WayhunterButton.secondary(
          label: 'AI Trip Planning',
          onPressed: () =>
              Navigator.of(context).pushNamed<void>(aiTripPlanningRoute),
        ),
      ),
      Wrap(
        spacing: 12,
        runSpacing: 8,
        children: [
          for (final (label, route) in [
            ('Nearby Places', nearbyPlacesRoute),
            ('Weather', travellerWeatherRoute),
          ])
            WayhunterButton.secondary(
              label: label,
              onPressed: () => Navigator.of(context).pushNamed<void>(route),
            ),
        ],
      ),
    ],
  );
}

class MyTripPlans extends StatefulWidget {
  const MyTripPlans({super.key, required this.api});
  final TripPlansApi api;

  @override
  State<MyTripPlans> createState() => _MyTripPlansState();
}

class _MyTripPlansState extends State<MyTripPlans> {
  late Future<List<TripPlan>> _plans = widget.api.list();

  void _load() {
    final plans = widget.api.list()..ignore();
    setState(() {
      _plans = plans;
    });
  }

  Future<void> _open(AppDestination destination) async {
    if (!widget.api.canShowPrivateData ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    await destination.open(context);
    if (mounted && widget.api.canShowPrivateData) _load();
  }

  @override
  Widget build(BuildContext context) =>
      TripAccountView(api: widget.api, builder: _read);

  Widget _read(BuildContext context) => TripRead(
    future: _plans,
    onRetry: _load,
    content: (plans) => TripContent(
      title: 'My Plans',
      children: [
        if (plans.isEmpty)
          const WayhunterEmptyView(
            title: 'No saved trips',
            message: 'Create a trip to start planning your stops.',
          ),
        for (final plan in plans)
          WayhunterSurfaceCard(
            onTap: () => _open(AppDestination.tripPlan(TripPlanRef(plan.id))),
            child: TripSummary(info: plan.information),
          ),
        WayhunterButton.primary(
          label: 'Create new trip',
          onPressed: () => _open(const AppDestination(createTripRoute)),
        ),
      ],
    ),
  );
}

class SavedTripDetails extends StatefulWidget {
  const SavedTripDetails({
    super.key,
    required this.api,
    required this.reference,
    required this.sessions,
  });

  final TripPlansApi api;
  final TripPlanRef reference;
  final TripSessionsApi sessions;

  @override
  State<SavedTripDetails> createState() => _SavedTripDetailsState();
}

class _SavedTripDetailsState extends State<SavedTripDetails> {
  final _stop = TextEditingController();
  LatLng? _stopLocation;
  TripStopDraft? _selectedPlace;

  num? get _latitude => _stopLocation?.latitude ?? _selectedPlace?.latitude;
  num? get _longitude => _stopLocation?.longitude ?? _selectedPlace?.longitude;
  late Future<TripPlan> _plan = _loadPlan();
  String? _error;
  bool _busy = false;
  bool _reloadRequired = false;
  bool _accessLost = false;
  bool _cancelBlocked = false;
  String? _startError;
  bool _recoveryUnavailable = false;
  int _discoveryRequest = 0;
  AsyncSnapshot<TripSession?> _discovery = const AsyncSnapshot.nothing();

  bool get _canInteract =>
      widget.api.canShowPrivateData &&
      ModalRoute.of(context)?.isCurrent == true;

  Future<TripPlan> _loadPlan() async {
    final sessions = widget.sessions;
    final reference = widget.reference;
    final request = ++_discoveryRequest;
    final plan = await widget.api.get(reference.id);
    var recoveryUnavailable = false;
    try {
      await sessions.loadRecovery(reference);
    } on ApiException {
      recoveryUnavailable = true;
    }
    if (mounted &&
        widget.api.canShowPrivateData &&
        request == _discoveryRequest) {
      _recoveryUnavailable = recoveryUnavailable;
      if (sessions.discoveryEnabled) unawaited(_checkCurrentSession());
    }
    return plan;
  }

  Future<void> _checkCurrentSession() async {
    final sessions = widget.sessions;
    final reference = widget.reference;
    final request = ++_discoveryRequest;
    final previous = sessions.known(reference);
    final pendingStart = sessions.hasPendingStart(reference);
    bool isCurrent() =>
        mounted &&
        widget.api.canShowPrivateData &&
        identical(sessions, widget.sessions) &&
        reference.id == widget.reference.id &&
        request == _discoveryRequest;
    setState(() {
      _discovery = const AsyncSnapshot.waiting();
      if (pendingStart) _startError = null;
    });
    try {
      final session = await sessions.discoverCurrent(reference);
      if (!isCurrent()) return;
      if (pendingStart && !_canInteract) {
        setState(() => _discovery = const AsyncSnapshot.nothing());
        return;
      }
      if (session != null &&
          pendingStart &&
          !_recoveryUnavailable &&
          sessions.hasPendingStart(reference)) {
        final recovered = await sessions.recover(session.reference);
        if (!isCurrent()) return;
        setState(() {
          _discovery = AsyncSnapshot.withData(ConnectionState.done, recovered);
        });
        await _showActiveTrip(
          ActiveTripArgs(
            plan: recovered.reference.plan,
            session: recovered.reference.session,
            useConfirmedRecovery: true,
          ),
        );
        return;
      }
      if (session == null) {
        sessions.clearKnownAfterDiscovery(reference, previous);
      }
      setState(
        () =>
            _discovery = AsyncSnapshot.withData(ConnectionState.done, session),
      );
    } on ApiException catch (error) {
      if (!isCurrent()) return;
      setState(
        () => _discovery = AsyncSnapshot.withError(ConnectionState.done, error),
      );
    }
  }

  @override
  void dispose() {
    _stop.dispose();
    super.dispose();
  }

  void _load() => setState(() {
    _error = null;
    _reloadRequired = false;
    _accessLost = false;
    _plan = _loadPlan()..ignore();
  });

  Future<void> _mutate(
    Future<TripPlan?> Function() operation, {
    bool cancelling = false,
  }) async {
    if (_busy || _reloadRequired || _cancelBlocked || !_canInteract) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final plan = await operation();
      if (!mounted || !widget.api.canShowPrivateData) return;
      if (plan == null) {
        Navigator.of(context).pop();
      } else {
        setState(() {
          _plan = SynchronousFuture(plan);
        });
      }
    } on ApiException catch (error) {
      if (!mounted || !widget.api.canShowPrivateData) return;
      setState(() {
        final uncertain = tripMutationUncertain(error);
        final conflict = error.kind == ApiError.conflict;
        _cancelBlocked = cancelling && (uncertain || conflict);
        _error = switch ((cancelling, conflict, uncertain)) {
          (true, true, _) =>
            'Wayhunter reports that this trip is already cancelled.',
          (true, _, true) =>
            'Cancellation could not be confirmed. The saved plan does not report cancellation status.',
          _ => tripError(error),
        };
        _accessLost = switch (error.kind) {
          ApiError.unauthorized ||
          ApiError.forbidden ||
          ApiError.notFound => true,
          _ => false,
        };
        _reloadRequired = !_cancelBlocked && (conflict || uncertain);
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit(TripPlan plan) async {
    if (!_canInteract) return;
    await Navigator.of(context).push<TripPlan>(
      MaterialPageRoute(
        builder: (_) => WayhunterPageScaffold(
          appBar: AppBar(),
          body: TripEditor(api: widget.api, plan: plan),
        ),
      ),
    );
    if (mounted && widget.api.canShowPrivateData) _load();
  }

  void _reviewRoute(TripPlan plan) {
    if (!_canInteract) return;
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => WayhunterPageScaffold(
          appBar: AppBar(),
          body: TripRouteReview(plan: plan, api: widget.api),
        ),
      ),
    );
  }

  void _add(TripPlan plan) {
    final name = _stop.text.trim();
    if (!TripStopDraft.isValidName(name)) {
      setState(() => _error = 'Enter a stop name up to 200 characters.');
      return;
    }
    FocusScope.of(context).unfocus();
    _mutate(() async {
      final updated = await widget.api.addStop(
        plan,
        TripStopDraft(
          name,
          placeId: name == _selectedPlace?.name
              ? _selectedPlace?.placeId
              : null,
          latitude: _latitude,
          longitude: _longitude,
        ),
      );
      if (mounted) {
        _stop.clear();
        _stopLocation = null;
        _selectedPlace = null;
      }
      return updated;
    });
  }

  Future<void> _pickStopLocation(FoundationServices services) async {
    final point = await Navigator.of(context).push<LatLng>(
      MaterialPageRoute(
        builder: (_) => TravellerLocationPicker(
          maps: services.maps,
          location: services.location,
          permissions: services.permissions,
          initialSelection: _latitude == null
              ? null
              : LatLng(_latitude!.toDouble(), _longitude!.toDouble()),
        ),
      ),
    );
    if (mounted && point != null) {
      setState(() {
        _stopLocation = point;
        _selectedPlace = null;
      });
    }
  }

  Future<void> _searchPlaces() async {
    final stop = await pickTravellerPlace(context);
    if (!mounted || stop == null) return;
    setState(() {
      _stop.text = stop.name;
      _stopLocation = null;
      _selectedPlace = stop;
    });
  }

  void _move(TripPlan plan, int from, int to) {
    final ids = plan.stops.map((stop) => stop.id).toList();
    ids.insert(to, ids.removeAt(from));
    _mutate(() => widget.api.reorder(plan, ids));
  }

  Future<void> _cancel(TripPlan plan) async {
    if (_busy || !_canInteract) return;
    final confirmed = await showWayhunterConfirmation(
      context,
      title: 'Cancel trip?',
      message: 'Cancel this saved trip plan?',
      confirmLabel: 'Cancel trip',
      destructive: true,
    );
    if (confirmed && mounted) {
      await _mutate(() async {
        await widget.api.cancel(plan.id);
        return null;
      }, cancelling: true);
    }
  }

  Future<void> _openSession({
    ActiveTripArgs? discovered,
    bool allowStart = true,
  }) async {
    if (_busy || _reloadRequired || !_canInteract) return;
    final discoveryReady =
        _discovery.connectionState == ConnectionState.done &&
        !_discovery.hasError;
    if (widget.sessions.discoveryEnabled &&
        allowStart &&
        (!discoveryReady || _discovery.data != null)) {
      return;
    }
    setState(() {
      _busy = true;
      _startError = null;
    });
    ActiveTripArgs? reference;
    try {
      reference =
          discovered ??
          await widget.sessions.open(widget.reference, allowStart: allowStart);
    } on ApiException catch (error) {
      if (mounted && widget.api.canShowPrivateData) {
        setState(() {
          _startError = widget.sessions.startNeedsVerification(widget.reference)
              ? 'Start could not be confirmed. Recovery requires a session ID. Starting again is blocked.'
              : tripSessionError(error);
          _accessLost =
              error.kind == ApiError.unauthorized ||
              error.kind == ApiError.forbidden;
          if (_accessLost) _error = _startError;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!mounted || !_canInteract) return;
    if (reference == null) {
      if (widget.sessions.discoveryEnabled &&
          widget.sessions.hasPendingStart(widget.reference)) {
        await _checkCurrentSession();
      }
      return;
    }
    await _showActiveTrip(reference);
  }

  Future<void> _showActiveTrip(ActiveTripArgs reference) async {
    if (!_canInteract) return;
    await AppDestination.activeTrip(reference).open(context);
    if (!mounted || !_canInteract) return;
    if (widget.sessions.discoveryEnabled) {
      await _checkCurrentSession();
    } else {
      setState(() {});
    }
  }

  Future<void> _recoverWithId() async {
    final id = await showDialog<String>(
      context: context,
      builder: (_) => const _TripSessionIdDialog(),
    );
    if (!mounted || id == null) return;
    await AppDestination.activeTrip(
      ActiveTripArgs(plan: widget.reference, session: TripSessionRef(id)),
    ).open(context);
    if (mounted) setState(() => _startError = null);
    if (mounted && widget.sessions.discoveryEnabled) {
      await _checkCurrentSession();
    }
  }

  Widget _trip(TripPlan plan) {
    final services = context
        .dependOnInheritedWidgetOfExactType<FoundationServices>();
    final knownSession = widget.sessions.known(widget.reference);
    final discoveryEnabled = widget.sessions.discoveryEnabled;
    final startBlocked = discoveryEnabled
        ? widget.sessions.hasPendingStart(widget.reference)
        : widget.sessions.startNeedsVerification(widget.reference);
    final finishPending = widget.sessions.finishNeedsVerification(
      widget.reference,
    );
    final editable = !_busy && !_reloadRequired && !_cancelBlocked;
    final useDiscovery = discoveryEnabled && !startBlocked && !finishPending;
    final discovered = useDiscovery ? _discovery.data : null;
    final discoveryReady =
        _discovery.connectionState == ConnectionState.done &&
        !_discovery.hasError;
    final shownSession = useDiscovery ? discovered : knownSession;
    return PopScope(
      canPop: !_busy,
      child: TripContent(
        title: 'Saved trip',
        children: [
          WayhunterSurfaceCard(child: TripSummary(info: plan.information)),
          if (!useDiscovery || discoveryReady)
            WayhunterButton.primary(
              label: finishPending
                  ? 'Recover trip session'
                  : switch (shownSession?.status) {
                      null => 'Start trip',
                      TripSessionStatus.finished => 'View completed trip',
                      _ => 'Open trip session',
                    },
              onPressed: editable && !startBlocked && !_recoveryUnavailable
                  ? () => _openSession(
                      discovered: discovered?.reference,
                      allowStart:
                          !discoveryEnabled ||
                          (useDiscovery &&
                              discoveryReady &&
                              discovered == null),
                    )
                  : null,
            )
          else if (_discovery.error case final ApiException error) ...[
            Semantics(
              liveRegion: true,
              child: Text(
                error.kind == ApiError.notFound
                    ? 'Open session lookup is unavailable for this trip.'
                    : tripSessionError(error),
              ),
            ),
            WayhunterButton.secondary(
              label: 'Retry session lookup',
              onPressed: editable ? _checkCurrentSession : null,
            ),
          ] else
            const Column(
              children: [
                WayhunterLoadingView(),
                Text('Checking for an open trip session'),
              ],
            ),
          if (_recoveryUnavailable)
            WayhunterButton.secondary(
              label: 'Retry trip recovery storage',
              onPressed: editable ? _load : null,
            ),
          if (_startError case final message?)
            Semantics(liveRegion: true, child: Text(message))
          else if (startBlocked && discoveryEnabled) ...[
            if (_discovery.connectionState == ConnectionState.waiting)
              const WayhunterLoadingView(
                label: 'Checking the unconfirmed Start',
              )
            else ...[
              Semantics(
                liveRegion: true,
                child: Text(switch (_discovery.error) {
                  ApiException(kind: ApiError.notFound) =>
                    'Open session lookup is unavailable for this trip. Starting again is blocked.',
                  ApiException error =>
                    '${tripSessionError(error)} Starting again is blocked.',
                  _ when _recoveryUnavailable =>
                    'Start could not be confirmed. Retry trip recovery storage.',
                  _ =>
                    'Start could not be confirmed. No open session was verified. Starting again is blocked.',
                }),
              ),
              WayhunterButton.secondary(
                label: 'Retry session lookup',
                onPressed: editable && !_recoveryUnavailable
                    ? _checkCurrentSession
                    : null,
              ),
            ],
          ] else if (startBlocked)
            const Text(
              'Start could not be confirmed. Recovery requires a session ID.',
            ),
          if (knownSession == null || discoveryEnabled)
            WayhunterButton.secondary(
              label: 'Recover with session ID',
              onPressed:
                  editable &&
                      !(startBlocked &&
                          discoveryEnabled &&
                          _discovery.connectionState == ConnectionState.waiting)
                  ? _recoverWithId
                  : null,
            ),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              WayhunterButton.secondary(
                label: 'Edit trip information',
                onPressed: editable && plan.hasRowVersion
                    ? () => _edit(plan)
                    : null,
              ),
              WayhunterButton.secondary(
                label: 'Add Friends',
                onPressed: editable
                    ? () => Navigator.of(context).pushNamed<void>(
                        tripFriendsRoute,
                        arguments: TripPlanRef(plan.id),
                      )
                    : null,
              ),
              WayhunterButton.secondary(
                label: 'Trip safety',
                onPressed: editable
                    ? () => Navigator.of(context).pushNamed<void>(
                        tripSafetyRoute,
                        arguments: widget.reference,
                      )
                    : null,
              ),
            ],
          ),
          if (!plan.hasRowVersion)
            const Text('Editing trip information requires a server version.'),
          const WayhunterHeader(title: 'Trip stops'),
          if (plan.stops.isEmpty) const Text('No stops added yet.'),
          for (final (i, stop) in plan.stops.indexed)
            TripStopTile(
              name: stop.name,
              coordinates: stop.latitude == null
                  ? null
                  : 'Saved pin ${stop.latitude!.toStringAsFixed(5)}, '
                        '${stop.longitude!.toStringAsFixed(5)}',
              index: i,
              moveUp: editable && i > 0 ? () => _move(plan, i, i - 1) : null,
              moveDown: editable && i + 1 < plan.stops.length
                  ? () => _move(plan, i, i + 1)
                  : null,
              remove: editable
                  ? () => _mutate(() => widget.api.removeStop(plan, stop.id))
                  : null,
            ),
          WayhunterTextField(
            label: 'Stop name',
            controller: _stop,
            enabled: editable,
          ),
          if (services != null)
            WayhunterButton.secondary(
              label: 'Pick location on map',
              onPressed: editable ? () => _pickStopLocation(services) : null,
            ),
          if (services != null)
            WayhunterButton.secondary(
              label: 'Search places',
              onPressed: editable ? _searchPlaces : null,
            ),
          if (_latitude case final latitude?)
            ListTile(
              title: Text(stopCoordinates(latitude, _longitude!)),
              trailing: IconButton(
                tooltip: 'Clear selected location',
                onPressed: editable
                    ? () => setState(() {
                        _stopLocation = null;
                        _selectedPlace = null;
                      })
                    : null,
                icon: const Icon(Icons.close),
              ),
            ),
          WayhunterButton.secondary(
            label: 'Add stop',
            onPressed: editable ? () => _add(plan) : null,
          ),
          WayhunterButton.secondary(
            label: 'Review route',
            onPressed: editable ? () => _reviewRoute(plan) : null,
          ),
          if (_busy) const WayhunterLoadingView(label: 'Updating trip'),
          if (_error case final message?)
            Semantics(liveRegion: true, child: Text(message)),
          if (_reloadRequired)
            WayhunterButton.secondary(
              label: 'Reload saved plan',
              onPressed: _load,
            ),
          WayhunterButton.secondary(
            label: 'Cancel trip plan',
            onPressed: editable ? () => _cancel(plan) : null,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) =>
      TripAccountView(api: widget.api, builder: _read);

  Widget _read(BuildContext context) => _accessLost
      ? WayhunterErrorView(
          title: 'Trip access unavailable',
          message: _error,
          onRetry: _load,
        )
      : TripRead(future: _plan, onRetry: _load, content: _trip);
}

class _TripSessionIdDialog extends StatefulWidget {
  const _TripSessionIdDialog();

  @override
  State<_TripSessionIdDialog> createState() => _TripSessionIdDialogState();
}

class _TripSessionIdDialogState extends State<_TripSessionIdDialog> {
  final _formKey = GlobalKey<FormState>();
  String _id = '';

  void _checkSession() {
    if (_formKey.currentState!.validate()) {
      Navigator.of(context).pop(_id);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Recover trip session'),
    content: Form(
      key: _formKey,
      child: TextFormField(
        decoration: const InputDecoration(
          labelText: 'Server-confirmed session ID',
        ),
        onChanged: (value) => _id = value.trim(),
        onFieldSubmitted: (_) => _checkSession(),
        validator: (_) {
          if (_id.isEmpty) return 'Enter the session ID.';
          return isTripPlanId(_id) ? null : 'Enter a valid session ID (UUID).';
        },
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      TextButton(onPressed: _checkSession, child: const Text('Check session')),
    ],
  );
}
