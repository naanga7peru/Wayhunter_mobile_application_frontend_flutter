import 'dart:io';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_royal_gold.dart';
import 'package:wayhunter_mobile/features/traveller/planning/data/ai_trip_generator.dart';
import 'package:wayhunter_mobile/features/traveller/planning/domain/ai_trip_itinerary.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' as mapbox;
import 'package:wayhunter_mobile/app/bootstrap/foundation_services.dart';
import 'package:wayhunter_mobile/app/router/app_routes.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/network/session_api.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_controls.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_states.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_page.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_surface.dart';
import 'package:wayhunter_mobile/features/friends/data/trip_invitations_api.dart';
import 'package:wayhunter_mobile/features/friends/data/user_follows_api.dart';
import 'package:wayhunter_mobile/features/auth/presentation/auth_visuals.dart';
import 'package:wayhunter_mobile/features/traveller/planning/data/trip_plans_api.dart';
import 'package:wayhunter_mobile/features/traveller/planning/data/suggested_trips_api.dart';
import 'package:wayhunter_mobile/features/traveller/planning/domain/suggested_trip_plan.dart';
import 'package:wayhunter_mobile/features/traveller/active_trip/data/trip_sessions_api.dart';
import 'package:wayhunter_mobile/features/traveller/active_trip/presentation/active_trip_screen.dart';
import 'package:wayhunter_mobile/features/traveller/planning/domain/trip_plan.dart';
import 'package:wayhunter_mobile/features/traveller/planning/domain/trip_route_preview.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/mapbox_route_renderer.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/traveller_location_picker.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/traveller_place_picker.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/trip_plan_widgets.dart';
import 'package:wayhunter_mobile/shared/domain/models/navigation_refs.dart';

const myTripPlansRoute = 'traveller.myPlans';
const createTripRoute = 'traveller.createTrip';

enum _Step { information, stops, review }

enum _RouteTarget { start, end, stop }

class TripEditor extends StatefulWidget {
  const TripEditor({super.key, required this.api, this.plan, this.draft})
    : assert(plan == null || draft == null);

  final TripPlansApi api;
  final TripPlan? plan;
  final TripDraft? draft;

  @override
  State<TripEditor> createState() => _TripEditorState();
}

class _TripEditorState extends State<TripEditor> {
  final _form = GlobalKey<FormState>();
  final _stop = TextEditingController();
  final _routeStart = TextEditingController();
  final _routeEnd = TextEditingController();
  late final _stops = <TripStopDraft>[...?widget.draft?.stops];
  final _stopsScroll = ScrollController();
  late final _initialInfo =
      widget.plan?.information ?? widget.draft?.information;
  late final _name = TextEditingController(text: _initialInfo?.name);
  late final _budget = TextEditingController(
    text: _initialInfo?.budget.toString(),
  );
  late final _headcount = TextEditingController(
    text: _initialInfo?.headcount.toString(),
  );
  late final _start = TextEditingController(
    text: _initialInfo == null ? null : tripDate(_initialInfo.start),
  );
  late final _end = TextEditingController(
    text: _initialInfo == null ? null : tripDate(_initialInfo.end),
  );
  DateTime? _startDate;
  DateTime? _endDate;
  _Step _step = _Step.information;
  TripInformation? _info;
  bool _busy = false;
  bool _reloadRequired = false;
  bool _uncertainCreate = false;
  String? _error;
  String? _stopError;
  String? _draftReviewError;
  Future<List<TripPlan>>? _savedPlanSuggestions;
  Future<List<SuggestedTripPlan>>? _sharedTripSuggestions;
  TripStopDraft? _startPlace;
  TripStopDraft? _endPlace;
  _RouteTarget _routeTarget = _RouteTarget.start;
  TripRoutePreview? _routePreview;
  bool _previewBusy = false;

  int _routeRevision = 0;
  String? _routeMessage;
  LatLng? _stopLocation;
  TripStopDraft? _selectedPlace;
  TripStopDraft? _editingStop;
  final Set<String> _selectedFriendIds = {};

  num? get _latitude => _stopLocation?.latitude ?? _selectedPlace?.latitude;
  num? get _longitude => _stopLocation?.longitude ?? _selectedPlace?.longitude;

  @override
  void initState() {
    super.initState();
    _startDate = _initialInfo?.start;
    _endDate = _initialInfo?.end;
  }

  @override
  void dispose() {
    _stopsScroll.dispose();
    for (final controller in [
      _name,
      _budget,
      _headcount,
      _start,
      _end,
      _stop,
      _routeStart,
      _routeEnd,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  void _continue() {
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _info = TripInformation(
        name: _name.text.trim(),
        start: _startDate!,
        end: _endDate!,
        budget: parseTripBudget(_budget.text)!,
        vehicle: _initialInfo?.vehicle ?? 'Not specified',
        headcount: parseTripHeadcount(_headcount.text)!,
      );
      _step = widget.plan == null ? _Step.stops : _Step.review;
    });
    if (widget.plan == null) _loadSavedRouteSuggestions();
  }

  Widget _dateInput({
    required String label,
    required TextEditingController controller,
    required bool isStart,
  }) => TextFormField(
    controller: controller,
    readOnly: true,
    onTap: _pickTripDates,
    validator: (_) {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);

      final selectedDate = isStart ? _startDate : _endDate;

      if (widget.plan == null &&
          selectedDate != null &&
          selectedDate.isBefore(today)) {
        return 'Past dates are not allowed.';
      }

      if (isStart && _startDate == null) return 'Choose a start date.';
      if (!isStart && _endDate == null) return 'Choose an end date.';
      if (_startDate != null &&
          _endDate != null &&
          _endDate!.isBefore(_startDate!)) {
        return 'End date must be on or after start date.';
      }
      return null;
    },
    decoration: _premiumDecoration(label, Icons.calendar_month_outlined),
  );

  Future<void> _pickTripDates() async {
    FocusScope.of(context).unfocus();

    final now = DateTime.now();

    final today = DateTime(now.year, now.month, now.day);

    final lastDate = DateTime(now.year + 5, 12, 31);

    final savedStart = _startDate;
    final savedEnd = _endDate;

    final start =
        savedStart != null &&
            !savedStart.isBefore(today) &&
            !savedStart.isAfter(lastDate)
        ? savedStart
        : today;

    final end =
        savedEnd != null &&
            !savedEnd.isBefore(start) &&
            !savedEnd.isAfter(lastDate)
        ? savedEnd
        : start;

    final range = await showDateRangePicker(
      context: context,
      firstDate: today,
      lastDate: lastDate,
      currentDate: today,
      initialDateRange: DateTimeRange(start: start, end: end),
      helpText: 'Choose your trip dates',
      saveText: 'Apply dates',
      cancelText: 'Cancel',
      confirmText: 'Apply dates',
      fieldStartLabelText: 'Start date',
      fieldEndLabelText: 'End date',
      builder: (context, child) {
        final theme = Theme.of(context);

        const blue = Color(0xFF06469C);
        const navy = Color(0xFF102343);
        const gold = Color(0xFFD4AF37);
        const pale = Color(0xFFEAF5FF);

        return Theme(
          data: theme.copyWith(
            colorScheme: const ColorScheme.light(
              primary: blue,
              onPrimary: Colors.white,
              secondary: gold,
              onSecondary: navy,
              surface: Colors.white,
              onSurface: navy,
              outline: Color(0xFFB8CDE3),
            ),
            scaffoldBackgroundColor: pale,
            datePickerTheme: DatePickerThemeData(
              backgroundColor: Colors.white,
              rangePickerBackgroundColor: pale,
              rangePickerHeaderBackgroundColor: blue,
              rangePickerHeaderForegroundColor: Colors.white,
              rangePickerHeaderHeadlineStyle: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w900,
                color: Colors.white,
              ),
              rangePickerHeaderHelpStyle: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
              rangeSelectionBackgroundColor: const Color(0xFFD2E6FC),
              rangePickerSurfaceTintColor: Colors.transparent,
              weekdayStyle: const TextStyle(
                color: blue,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
              dayStyle: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
              dayForegroundColor: WidgetStateProperty.resolveWith<Color?>((
                states,
              ) {
                if (states.contains(WidgetState.disabled)) {
                  return const Color(0xFFB6C0CD);
                }

                if (states.contains(WidgetState.selected)) {
                  return Colors.white;
                }

                return navy;
              }),
              dayBackgroundColor: WidgetStateProperty.resolveWith<Color?>((
                states,
              ) {
                if (states.contains(WidgetState.selected)) {
                  return blue;
                }

                return Colors.transparent;
              }),
              dayShape: WidgetStateProperty.resolveWith<OutlinedBorder?>((
                states,
              ) {
                return CircleBorder(
                  side: states.contains(WidgetState.selected)
                      ? const BorderSide(color: gold, width: 1.8)
                      : BorderSide.none,
                );
              }),
              todayBorder: const BorderSide(color: gold, width: 1.5),
              todayForegroundColor: WidgetStateProperty.resolveWith<Color?>(
                (states) =>
                    states.contains(WidgetState.selected) ? Colors.white : blue,
              ),
              todayBackgroundColor: WidgetStateProperty.resolveWith<Color?>(
                (states) => states.contains(WidgetState.selected)
                    ? blue
                    : Colors.transparent,
              ),
            ),
            textButtonTheme: TextButtonThemeData(
              style: TextButton.styleFrom(
                foregroundColor: blue,
                textStyle: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
    );

    if (!mounted || range == null) return;

    setState(() {
      _startDate = range.start;
      _endDate = range.end;
      _start.text = tripDate(range.start);
      _end.text = tripDate(range.end);
    });
  }

  Future<void> _openFriendPicker() async {
    final services = context
        .getInheritedWidgetOfExactType<FoundationServices>();
    if (services == null) return;
    try {
      final following = await UserFollowsApi(
        services.api,
        services.session,
      ).list('following');
      if (!mounted) return;
      final selected = await Navigator.of(context).push<Set<String>>(
        MaterialPageRoute<Set<String>>(
          fullscreenDialog: true,
          builder: (_) => Scaffold(
            backgroundColor: const Color(0xFFEAF5FF),
            resizeToAvoidBottomInset: true,
            body: _TripFollowingPicker(
              people: following.items,
              initialSelection: _selectedFriendIds,
            ),
          ),
        ),
      );

      if (mounted && selected != null) {
        setState(() {
          _selectedFriendIds
            ..clear()
            ..addAll(selected);
        });
      }
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not load Following: ${tripError(error)}'),
          ),
        );
      }
    }
  }

  Future<String?> _sendSelectedInvitations(String tripId) async {
    if (_selectedFriendIds.isEmpty) return null;
    final services = context
        .getInheritedWidgetOfExactType<FoundationServices>();
    if (services == null) return 'Trip saved; invitations were not sent.';
    final invitations = TripInvitationsApi(services.api, services.session);
    var sent = 0;
    var failed = 0;
    for (final userId in _selectedFriendIds) {
      try {
        await invitations.send(TripPlanRef(tripId), UserRef(userId));
        sent++;
      } on ApiException {
        failed++;
      } catch (_) {
        failed++;
      }
    }
    if (failed == 0) return '$sent trip invitation(s) sent.';
    return '$sent invitation(s) sent; $failed could not be confirmed. You can retry from the trip.';
  }

  void _saveEditedDetails() {
    if (widget.plan == null || _busy || !_form.currentState!.validate()) {
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _info = TripInformation(
        name: _name.text.trim(),
        start: _startDate!,
        end: _endDate!,
        budget: parseTripBudget(_budget.text)!,
        vehicle: _initialInfo?.vehicle ?? 'Not specified',
        headcount: parseTripHeadcount(_headcount.text)!,
      );
    });
    _save();
  }

  void _loadSavedRouteSuggestions() {
    final services = FoundationServices.of(context);
    setState(() {
      _savedPlanSuggestions = widget.api.list();
      _sharedTripSuggestions = SuggestedTripsApi(
        SessionApi(services.api, services.session),
      ).list();
    });
  }

  void _retrySharedSuggestions() {
    final services = FoundationServices.of(context);
    setState(() {
      _sharedTripSuggestions = SuggestedTripsApi(
        SessionApi(services.api, services.session),
      ).list();
    });
  }

  List<TripStopDraft> get _orderedRouteStops => [
    if (_routeStart.text.trim().isNotEmpty)
      _startPlace ?? TripStopDraft(_routeStart.text.trim()),
    ..._stops,
    if (_routeEnd.text.trim().isNotEmpty)
      _endPlace ?? TripStopDraft(_routeEnd.text.trim()),
  ];

  void _selectRouteTarget(_RouteTarget target) => setState(() {
    _routeTarget = target;
    _routeMessage = null;
  });

  void _onRouteMapTap(double latitude, double longitude) {
    if (_busy) return;

    if (!latitude.isFinite ||
        !longitude.isFinite ||
        latitude.abs() > 90 ||
        longitude.abs() > 180) {
      return;
    }

    final coordinates =
        '${latitude.toStringAsFixed(5)}, '
        '${longitude.toStringAsFixed(5)}';

    setState(() {
      _routePreview = null;
      _routeMessage = null;

      switch (_routeTarget) {
        case _RouteTarget.start:
          _startPlace = TripStopDraft(
            'Start - $coordinates',
            latitude: latitude,
            longitude: longitude,
          );
          _routeStart.text = _startPlace!.name;

          _routeTarget = _endPlace == null
              ? _RouteTarget.end
              : _RouteTarget.stop;
          break;

        case _RouteTarget.end:
          _endPlace = TripStopDraft(
            'End - $coordinates',
            latitude: latitude,
            longitude: longitude,
          );
          _routeEnd.text = _endPlace!.name;
          _routeTarget = _RouteTarget.stop;
          break;

        case _RouteTarget.stop:
          if (_stops.length >= 98) {
            _routeMessage = 'Maximum route locations reached.';
            break;
          }

          final duplicate = _orderedRouteStops.any(
            (stop) => stop.latitude == latitude && stop.longitude == longitude,
          );

          if (duplicate) {
            _routeMessage = 'This location is already added.';
            break;
          }

          _stops.add(
            TripStopDraft(
              'Stop - $coordinates',
              latitude: latitude,
              longitude: longitude,
            ),
          );
          break;
      }
    });

    _scheduleRoutePreview();
  }

  void _scheduleRoutePreview() {
    final revision = ++_routeRevision;

    setState(() {
      _routePreview = null;
      _previewBusy = false;
    });

    final points = _orderedRouteStops;

    if (points.length < 2 ||
        _startPlace == null ||
        _endPlace == null ||
        points.any(
          (point) => point.latitude == null || point.longitude == null,
        )) {
      return;
    }

    Future<void>.delayed(const Duration(milliseconds: 750), () async {
      if (!mounted || revision != _routeRevision || _step != _Step.stops) {
        return;
      }

      await _previewRoute();
    });
  }

  Future<void> _searchRouteLocation() async {
    if (_busy) return;

    final target = _routeTarget;
    final place = await pickTravellerPlace(context);

    if (!mounted || place == null) return;

    if (target == _RouteTarget.stop && _stops.length >= 98) {
      setState(() {
        _routeMessage = 'Maximum route locations reached.';
      });
      return;
    }

    setState(() {
      switch (target) {
        case _RouteTarget.start:
          _startPlace = place;
          _routeStart.text = place.name;
          _routeTarget = _endPlace == null
              ? _RouteTarget.end
              : _RouteTarget.stop;
          break;

        case _RouteTarget.end:
          _endPlace = place;
          _routeEnd.text = place.name;
          _routeTarget = _RouteTarget.stop;
          break;

        case _RouteTarget.stop:
          final duplicate = _orderedRouteStops.any(
            (stop) => stop.name.toUpperCase() == place.name.toUpperCase(),
          );

          if (!duplicate) {
            _stops.add(place);
          }
          break;
      }

      _routeMessage = null;
    });

    _scheduleRoutePreview();
  }

  void _removeJourneyPoint(int index) {
    if (_busy) return;

    final hasStart = _startPlace != null;

    setState(() {
      if (hasStart && index == 0) {
        _startPlace = null;
        _routeStart.clear();
        _routeTarget = _RouteTarget.start;
      } else {
        final stopIndex = index - (hasStart ? 1 : 0);

        if (stopIndex >= 0 && stopIndex < _stops.length) {
          _stops.removeAt(stopIndex);
        } else {
          _endPlace = null;
          _routeEnd.clear();
          _routeTarget = _RouteTarget.end;
        }
      }

      _routeMessage = null;
    });

    _scheduleRoutePreview();
  }

  Future<void> _clearJourney() async {
    final confirmed = await showWayhunterConfirmation(
      context,
      title: 'Clear your route?',
      message: 'All selected route locations will be removed.',
      confirmLabel: 'Clear route',
    );

    if (!mounted || !confirmed) return;

    setState(() {
      _startPlace = null;
      _endPlace = null;
      _routeStart.clear();
      _routeEnd.clear();
      _stops.clear();
      _clearStopInput();
      _routeTarget = _RouteTarget.start;
      _routePreview = null;
      _routeMessage = null;
    });

    _scheduleRoutePreview();
  }

  Future<void> _previewRoute() async {
    FocusScope.of(context).unfocus();

    final revision = ++_routeRevision;
    final stops = _orderedRouteStops;

    bool active() =>
        mounted &&
        revision == _routeRevision &&
        _step == _Step.stops &&
        widget.api.canShowPrivateData;

    if (stops.length < 2 ||
        stops.any((stop) => stop.latitude == null || stop.longitude == null)) {
      setState(() {
        _routePreview = null;
        _previewBusy = false;
        _routeMessage = 'Select valid start and end locations.';
      });
      return;
    }

    if (stops.length > 25) {
      setState(() {
        _routePreview = null;
        _previewBusy = false;
        _routeMessage = 'Route preview supports up to 25 locations.';
      });
      return;
    }

    setState(() {
      _previewBusy = true;
      _routePreview = null;
      _routeMessage = null;
    });

    try {
      final preview = await widget.api.previewRouteForStops(stops);

      if (!active()) return;

      setState(() {
        _routePreview = preview;
        _routeMessage =
            '${preview.distanceKm.toStringAsFixed(1)} km'
            ' \u00B7 ${preview.durationMinutes.round()} min';
      });
    } on ApiException catch (error) {
      if (!active()) return;

      setState(() {
        _routeMessage = switch (error.kind) {
          ApiError.unavailable || ApiError.server =>
            'Route service unavailable. Locations are retained.',
          ApiError.unauthorized ||
          ApiError.forbidden => 'Sign in again to preview your route.',
          _ => 'Could not preview route: ${tripError(error)}',
        };
      });
    } finally {
      if (mounted && revision == _routeRevision) {
        setState(() => _previewBusy = false);
      }
    }
  }

  Future<void> _chooseSavedRoute() async {
    final plans = _savedPlanSuggestions;
    if (plans == null) return;
    final loaded = await plans;
    if (!mounted) return;
    final selected = await showModalBottomSheet<TripPlan>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SizedBox(
        height: MediaQuery.sizeOf(context).height * .65,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'Your saved trip routes',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            for (final plan in loaded.where((item) => item.stops.isNotEmpty))
              ListTile(
                title: Text(plan.information.name),
                subtitle: Text('${plan.stops.length} saved places'),
                onTap: () => Navigator.pop(context, plan),
              ),
            if (loaded.every((plan) => plan.stops.isEmpty))
              const Padding(
                padding: EdgeInsets.all(18),
                child: Text('No saved trip has route places yet.'),
              ),
          ],
        ),
      ),
    );
    if (!mounted || selected == null) return;
    final stops = [...selected.stops]
      ..sort((a, b) => a.order.compareTo(b.order));
    if (stops.isEmpty) return;
    setState(() {
      _startPlace = _asDraft(stops.first);
      _routeStart.text = stops.first.name;
      _endPlace = stops.length > 1 ? _asDraft(stops.last) : null;
      _routeEnd.text = stops.length > 1 ? stops.last.name : '';
      _stops
        ..clear()
        ..addAll(stops.skip(1).take(stops.length - 2).map(_asDraft));
      _routePreview = null;
      _routeMessage = null;
    });
  }

  TripStopDraft _asDraft(TripStop stop) => TripStopDraft(
    stop.name,
    placeId: stop.placeId,
    latitude: stop.latitude,
    longitude: stop.longitude,
  );

  void _saveStop() {
    final name = _stop.text.trim();
    final editing = _editingStop;
    setState(() {
      _stopError = switch (name) {
        _ when !TripStopDraft.isValidName(name) =>
          'Enter a stop name up to 200 characters.',
        _ when editing == null && _stops.length >= 100 =>
          'A new trip can include up to 100 stops.',
        _
            when _stops.any(
              (stop) =>
                  stop != editing &&
                  stop.name.toUpperCase() == name.toUpperCase(),
            ) =>
          'This stop is already in the trip.',
        _ => null,
      };
      if (_stopError == null) {
        final stop = TripStopDraft(
          name,
          placeId: name == _selectedPlace?.name
              ? _selectedPlace?.placeId
              : null,
          latitude: _latitude,
          longitude: _longitude,
        );
        if (editing == null) {
          _stops.add(stop);
        } else {
          _stops[_stops.indexOf(editing)] = stop;
        }
        _routePreview = null;
        _clearStopInput();
      }
    });
  }

  void _clearStopInput() {
    _stop.clear();
    _stopLocation = null;
    _selectedPlace = null;
    _editingStop = null;
    _stopError = null;
    _draftReviewError = null;
  }

  void _editStop(TripStopDraft stop) {
    setState(() {
      _clearStopInput();
      _editingStop = stop;
      _stop.text = stop.name;
      _selectedPlace = stop;
    });
    _stopsScroll.animateTo(
      0,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
    );
  }

  void _removeStop(TripStopDraft stop) => setState(() {
    if (stop == _editingStop) _clearStopInput();
    _stops.remove(stop);
    _draftReviewError = null;
  });

  void _reviewStops() {
    final error = widget.draft == null
        ? null
        : switch (_stops) {
            _ when _editingStop != null =>
              'Update or cancel the stop edit before reviewing.',
            _ when _stops.length > 100 =>
              'Remove stops until the trip has at most 100.',
            _
                when _stops.any(
                  (stop) => !TripStopDraft.isValidName(stop.name),
                ) =>
              'Edit stop names to fit the 200-character limit.',
            _
                when _stops
                        .map((stop) => stop.name.toUpperCase())
                        .toSet()
                        .length !=
                    _stops.length =>
              'Rename or remove duplicate stops before reviewing.',
            _ => null,
          };
    setState(() {
      _draftReviewError = error;
      if (error == null) _step = _Step.review;
    });
  }

  Future<void> _submitNewTrip() async {
    if (_busy || _reloadRequired || _uncertainCreate) return;
    if (_routeStart.text.trim().isEmpty || _routeEnd.text.trim().isEmpty) {
      setState(
        () => _routeMessage = 'Add both a start place and an end place.',
      );
      return;
    }
    if (_stop.text.trim().isNotEmpty) {
      _saveStop();
      if (_stopError != null) return;
    }
    await _save();
  }

  Future<void> _pickStopLocation() async {
    FocusScope.of(context).unfocus();
    final services = FoundationServices.of(context);
    final location = await Navigator.of(context).push<LatLng>(
      MaterialPageRoute(
        builder: (_) => TravellerLocationPicker(
          maps: services.maps,
          permissions: services.permissions,
          location: services.location,
          initialSelection: _latitude == null
              ? null
              : LatLng(_latitude!.toDouble(), _longitude!.toDouble()),
        ),
      ),
    );
    if (!mounted || location == null) return;
    setState(() {
      _stopLocation = location;
      _selectedPlace = null;
    });
  }

  Future<void> _searchPlaces() async {
    final stop = await pickTravellerPlace(context);
    if (!mounted || stop == null) return;
    setState(() {
      switch (_routeTarget) {
        case _RouteTarget.start:
          _startPlace = stop;
          _routeStart.text = stop.name;
          break;
        case _RouteTarget.end:
          _endPlace = stop;
          _routeEnd.text = stop.name;
          break;
        case _RouteTarget.stop:
          _stop.text = stop.name;
          _stopLocation = null;
          _selectedPlace = stop;
          _stopError = null;
          break;
      }
      _routePreview = null;
      _routeMessage = null;
    });
  }

  void _moveStop(int from, int to) => setState(() {
    _stops.insert(to, _stops.removeAt(from));
    _routePreview = null;
  });

  Future<void> _save() async {
    if (_busy || _reloadRequired || _uncertainCreate) return;
    if (_orderedRouteStops.any(
      (stop) => stop.placeId?.startsWith('mbt_') == true,
    )) {
      setState(
        () => _error =
            'Temporary Mapbox locations can preview routes but cannot be saved in a trip.',
      );
      return;
    }
    final plan = widget.plan;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final saved = plan == null
          ? await widget.api.create(_info!, _orderedRouteStops)
          : await widget.api.update(plan, _info!);
      if (!mounted || !widget.api.canShowPrivateData) return;
      if (plan == null) {
        final invitationMessage = await _sendSelectedInvitations(saved.id);
        if (!mounted || !widget.api.canShowPrivateData) return;
        if (invitationMessage != null && mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(invitationMessage)));
        }
        final services = FoundationServices.of(context);
        final sessions = TripSessionsApi(
          services.api,
          services.session,
          recoveryStore: services.tripRecovery,
          discovery: services.tripSessionDiscovery,
        );
        try {
          final active = await sessions.open(TripPlanRef(saved.id));
          if (!mounted || !widget.api.canShowPrivateData) return;
          Navigator.of(context).pushReplacementNamed<void, void>(
            AppRoutes.activeTrip,
            arguments: active,
          );
        } on ApiException catch (error) {
          if (!mounted || !widget.api.canShowPrivateData) return;
          Navigator.of(context).pushReplacement<void, void>(
            MaterialPageRoute<void>(
              builder: (_) => WayhunterPageScaffold(
                body: TripStartPendingScreen(
                  reference: TripPlanRef(saved.id),
                  plans: widget.api,
                  sessions: sessions,
                  initialError: error,
                ),
              ),
            ),
          );
        }
      } else {
        Navigator.of(context).pop(saved);
      }
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = tripError(error);
        _uncertainCreate = plan == null && tripMutationUncertain(error);
        _reloadRequired =
            plan != null &&
            (error.kind == ApiError.conflict || tripMutationUncertain(error));
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmRetry() async {
    if (_busy ||
        !_uncertainCreate ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    final confirmed = await showWayhunterConfirmation(
      context,
      title: 'Create another request?',
      message:
          'Continue only if the trip is missing from My Plans. The previous request may have saved it.',
      confirmLabel: 'Try saving again',
    );
    if (confirmed && mounted && widget.api.canShowPrivateData) {
      setState(() => _uncertainCreate = false);
      await _save();
    }
  }

  String? _requiredText(String? value, int max) {
    final text = value?.trim() ?? '';
    return text.isEmpty || text.length > max
        ? 'Enter between 1 and $max characters.'
        : null;
  }

  List<Widget> _information() => [
    Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          WayhunterTextField(
            label: 'Trip name',
            controller: _name,
            validator: (value) => _requiredText(value, 200),
          ),
          Row(
            children: [
              Expanded(
                child: _dateInput(
                  label: 'Start date',
                  controller: _start,
                  isStart: true,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _dateInput(
                  label: 'End date',
                  controller: _end,
                  isStart: false,
                ),
              ),
            ],
          ),
          WayhunterTextField(
            label: 'Budget (LKR)',
            controller: _budget,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            validator: (value) => parseTripBudget(value ?? '') == null
                ? 'Enter a nonnegative amount with up to two decimal places.'
                : null,
          ),
          WayhunterTextField(
            label: 'Group size',
            controller: _headcount,
            keyboardType: TextInputType.number,
            validator: (value) => parseTripHeadcount(value ?? '') == null
                ? 'Enter a valid group size of at least 1.'
                : null,
          ),
          WayhunterButton.primary(label: 'Continue', onPressed: _continue),
          if (widget.plan == null)
            WayhunterButton.secondary(
              label: _selectedFriendIds.isEmpty
                  ? 'Add Friends (Optional)'
                  : 'Friends selected (${_selectedFriendIds.length})',
              onPressed: _openFriendPicker,
            ),
        ],
      ),
    ),
  ];

  List<Widget> _editStops({bool includeStepActions = true}) => [
    WayhunterTextField(label: 'Stop name', controller: _stop),
    WayhunterButton.secondary(
      label: _editingStop == null ? 'Add stop' : 'Update stop',
      onPressed: _saveStop,
    ),
    if (_editingStop != null)
      WayhunterButton.secondary(
        label: 'Cancel stop edit',
        onPressed: () => setState(_clearStopInput),
      ),
    Wrap(
      spacing: 12,
      runSpacing: 8,
      children: [
        WayhunterButton.secondary(
          label: 'Pick on map',
          onPressed: _pickStopLocation,
        ),
        if (context.dependOnInheritedWidgetOfExactType<FoundationServices>() !=
            null)
          WayhunterButton.secondary(
            label: 'Search places',
            onPressed: _searchPlaces,
          ),
      ],
    ),
    if (_latitude case final latitude?)
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text('Draft pin ${stopCoordinates(latitude, _longitude!)}'),
        subtitle: const Text('Add a stop name to save this map location.'),
        trailing: IconButton(
          tooltip: 'Clear draft pin',
          onPressed: () => setState(() {
            _stopLocation = null;
            _selectedPlace = null;
          }),
          icon: const Icon(Icons.close),
        ),
      ),
    if (_stopError case final message?) Text(message),
    for (var i = 0; i < _stops.length; i++)
      Builder(
        builder: (_) {
          final index = i;
          final stop = _stops[index];
          return TripStopTile(
            name: stop.name,
            coordinates: stop.draftPinLabel,
            index: index,
            moveUp: index > 0 ? () => _moveStop(index, index - 1) : null,
            moveDown: index + 1 < _stops.length
                ? () => _moveStop(index, index + 1)
                : null,
            remove: () => _removeStop(stop),
            edit: widget.draft == null ? null : () => _editStop(stop),
          );
        },
      ),
    if (_draftReviewError case final error?)
      Semantics(liveRegion: true, child: Text(error)),
    if (includeStepActions) ...[
      WayhunterButton.primary(label: 'Review trip', onPressed: _reviewStops),
      WayhunterButton.secondary(
        label: 'Back to trip information',
        onPressed: () => setState(() => _step = _Step.information),
      ),
    ],
  ];

  List<Widget> _review() => [
    WayhunterSurfaceCard(child: TripSummary(info: _info!)),
    if (widget.plan == null)
      for (final (index, stop) in _stops.indexed) ...[
        Text('${index + 1}. ${stop.name}'),
        if (stop.draftPinLabel case final label?) Text(label),
      ],
    if (_error case final message?)
      Semantics(liveRegion: true, child: Text(message)),
    if (_busy) const WayhunterLoadingView(label: 'Saving trip'),
    if (_reloadRequired)
      WayhunterButton.secondary(
        label: 'Back to saved plan',
        onPressed: () => Navigator.of(context).pop(),
      )
    else if (_uncertainCreate) ...[
      const Text(
        'Check My Plans before retrying to avoid creating a duplicate trip.',
      ),
      WayhunterButton.secondary(
        label: 'Check My Plans',
        onPressed: () =>
            Navigator.of(context).pushNamed<void>(myTripPlansRoute),
      ),
      WayhunterButton.secondary(
        label: 'Review retry',
        onPressed: _confirmRetry,
      ),
    ] else
      WayhunterButton.primary(
        label: 'Save trip',
        onPressed: _busy ? null : _save,
      ),
    WayhunterButton.secondary(
      label: 'Back to editing',
      onPressed: _busy
          ? null
          : () => setState(() {
              _step = widget.plan == null ? _Step.stops : _Step.information;
            }),
    ),
  ];

  @override
  Widget build(BuildContext context) => widget.plan != null
      ? TripAccountView(api: widget.api, builder: _createFlow)
      : widget.draft != null
      ? TripAccountView(api: widget.api, builder: _editor)
      : _createFlow(context);

  Widget _tripInformationContent(BuildContext context) {
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final compact =
        MediaQuery.sizeOf(context).width < 360 ||
        MediaQuery.textScalerOf(context).scale(1) > 1.5;
    return ListView(
      padding: EdgeInsets.zero,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        const SizedBox(height: 5),
        Text(
          widget.plan == null ? 'Create New Trip' : 'Edit Details',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: AuthBlue.navy,
            fontSize: compact
                ? 16
                : keyboardOpen
                ? 22
                : 30,
            fontWeight: FontWeight.w900,
            letterSpacing: -.7,
            height: 1.15,
          ),
        ),
        if (!keyboardOpen && !compact) ...[
          const SizedBox(height: 7),
          Text(
            widget.plan == null
                ? 'Plan your journey with the right details.'
                : 'Update your saved trip details.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Color(0xFF48617E),
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 10),
          Center(
            child: Container(
              width: 65,
              height: 2.5,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(5),
                gradient: const LinearGradient(
                  colors: [
                    Colors.transparent,
                    AuthBlue.gold,
                    Color(0xFFFFD85A),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 9),
        ],
        if (widget.plan == null && !keyboardOpen && !compact) ...[
          const SizedBox(height: 6),
          _stepBanner(),
        ],
        const SizedBox(height: 6),
        Theme(
          data: Theme.of(context).copyWith(
            inputDecorationTheme: InputDecorationTheme(
              filled: true,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
              fillColor: Colors.white.withValues(alpha: .8),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: Color(0xFFB7D8EE)),
              ),
            ),
          ),
          child: _tripDetailsForm(compact: compact),
        ),
        if (_error case final message?) ...[
          const SizedBox(height: 10),
          AuthGlassCard(
            padding: const EdgeInsets.all(12),
            child: Text(
              message,
              style: const TextStyle(
                color: Color(0xFF9A3142),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
        if (_uncertainCreate) ...[
          const SizedBox(height: 8),
          const Text(
            'Check My Plans before retrying. The server may already have saved this trip.',
            style: TextStyle(color: AuthBlue.navy),
          ),
          AuthSecondaryButton(
            label: 'Check My Plans',
            onPressed: () =>
                Navigator.of(context).pushNamed<void>(myTripPlansRoute),
          ),
          AuthSecondaryButton(label: 'Review retry', onPressed: _confirmRetry),
        ],
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _createFlow(BuildContext context) => _step == _Step.stops
      ? _fullMapRouteScreen(context)
      : PopScope<Object?>(
          canPop: !_busy && _step == _Step.information,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop || _busy || _step == _Step.information) return;
            setState(() => _step = _Step.information);
          },
          child: AuthBlueBackground(
            child: SafeArea(
              top: true,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 40,
                          height: 40,
                          child: IconButton(
                            tooltip: _step == _Step.stops
                                ? 'Back to trip details'
                                : 'Back',
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints.tightFor(
                              width: 40,
                              height: 40,
                            ),
                            onPressed: _busy
                                ? null
                                : () {
                                    FocusManager.instance.primaryFocus
                                        ?.unfocus();
                                    if (_step == _Step.stops) {
                                      setState(() => _step = _Step.information);
                                    } else {
                                      Navigator.of(context).maybePop();
                                    }
                                  },
                            icon: const Icon(
                              Icons.arrow_back,
                              color: AuthBlue.navy,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Center(
                            child: Image.asset(
                              'assets/images/branding/wayhunter_logo.png',
                              height: 76,
                              width: 220,
                              fit: BoxFit.contain,
                              filterQuality: FilterQuality.high,
                              semanticLabel: 'WAYHUNTER',
                            ),
                          ),
                        ),
                        const SizedBox(width: 40),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                      child: _step == _Step.information
                          ? _tripInformationContent(context)
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const SizedBox(height: 5),
                                Text(
                                  _step == _Step.information
                                      ? widget.plan == null
                                            ? 'Create New Trip'
                                            : 'Edit Details'
                                      : 'Build Your Route',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: AuthBlue.navy,
                                    fontSize:
                                        MediaQuery.viewInsetsOf(
                                              context,
                                            ).bottom >
                                            0
                                        ? 22
                                        : 30,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: -.7,
                                    height: 1.15,
                                  ),
                                ),
                                if (MediaQuery.viewInsetsOf(context).bottom ==
                                    0) ...[
                                  const SizedBox(height: 7),
                                  Text(
                                    _step == _Step.information
                                        ? widget.plan == null
                                              ? 'Plan your journey with the right details.'
                                              : 'Update your saved trip details.'
                                        : 'Add stops in the order you plan to visit them.',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: Color(0xFF48617E),
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Center(
                                    child: Container(
                                      width: 65,
                                      height: 2.5,
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(5),
                                        gradient: const LinearGradient(
                                          colors: [
                                            Colors.transparent,
                                            AuthBlue.gold,
                                            Color(0xFFFFD85A),
                                            Colors.transparent,
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 9),
                                ],
                                if (widget.plan == null &&
                                    MediaQuery.viewInsetsOf(context).bottom ==
                                        0) ...[
                                  const SizedBox(height: 6),
                                  _stepBanner(),
                                ],
                                const SizedBox(height: 6),
                                Expanded(
                                  child: Theme(
                                    data: Theme.of(context).copyWith(
                                      inputDecorationTheme:
                                          InputDecorationTheme(
                                            filled: true,
                                            isDense: true,
                                            contentPadding:
                                                const EdgeInsets.symmetric(
                                                  horizontal: 12,
                                                  vertical: 10,
                                                ),
                                            fillColor: Colors.white.withValues(
                                              alpha: .8,
                                            ),
                                            border: OutlineInputBorder(
                                              borderRadius:
                                                  BorderRadius.circular(14),
                                            ),
                                            enabledBorder: OutlineInputBorder(
                                              borderRadius:
                                                  BorderRadius.circular(14),
                                              borderSide: const BorderSide(
                                                color: Color(0xFFB7D8EE),
                                              ),
                                            ),
                                          ),
                                    ),
                                    child: _step == _Step.information
                                        ? SingleChildScrollView(
                                            keyboardDismissBehavior:
                                                ScrollViewKeyboardDismissBehavior
                                                    .onDrag,
                                            padding: const EdgeInsets.only(
                                              bottom: 8,
                                            ),
                                            child: _tripDetailsForm(),
                                          )
                                        : _routeBuilder(),
                                  ),
                                ),
                                if (_error case final message?) ...[
                                  const SizedBox(height: 10),
                                  AuthGlassCard(
                                    padding: const EdgeInsets.all(12),
                                    child: Text(
                                      message,
                                      style: const TextStyle(
                                        color: Color(0xFF9A3142),
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                                if (_uncertainCreate) ...[
                                  const SizedBox(height: 8),
                                  const Text(
                                    'Check My Plans before retrying. The server may already have saved this trip.',
                                    style: TextStyle(color: AuthBlue.navy),
                                  ),
                                  AuthSecondaryButton(
                                    label: 'Check My Plans',
                                    onPressed: () => Navigator.of(
                                      context,
                                    ).pushNamed<void>(myTripPlansRoute),
                                  ),
                                  AuthSecondaryButton(
                                    label: 'Review retry',
                                    onPressed: _confirmRetry,
                                  ),
                                ],
                              ],
                            ),
                    ),
                  ),
                  if (MediaQuery.viewInsetsOf(context).bottom == 0)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_busy)
                            const LinearProgressIndicator(minHeight: 3),
                          if (_step == _Step.information && widget.plan == null)
                            _PremiumTripNextButton(
                              onPressed: _busy ? null : _continue,
                            )
                          else if (_step == _Step.information)
                            _TravellerImperialButton(
                              child: FilledButton.icon(
                                onPressed: _busy ? null : _saveEditedDetails,
                                style: authPrimaryStyle().copyWith(
                                  minimumSize: const WidgetStatePropertyAll(
                                    Size.fromHeight(48),
                                  ),
                                ),
                                icon: const Icon(Icons.save_outlined),
                                label: Text(
                                  _busy ? 'Saving changes…' : 'Save changes',
                                ),
                              ),
                            )
                          else ...[
                            _TravellerImperialButton(
                              child: FilledButton.icon(
                                onPressed: _busy || _uncertainCreate
                                    ? null
                                    : _submitNewTrip,
                                style: authPrimaryStyle().copyWith(
                                  minimumSize: const WidgetStatePropertyAll(
                                    Size.fromHeight(48),
                                  ),
                                ),
                                icon: const Icon(Icons.send_outlined),
                                label: Text(
                                  _busy ? 'Submitting trip…' : 'Submit Trip',
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            AuthSecondaryButton(
                              label: 'Back · Trip Details',
                              onPressed: _busy
                                  ? null
                                  : () => setState(
                                      () => _step = _Step.information,
                                    ),
                            ),
                          ],
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        );

  Widget _fullMapRouteScreen(BuildContext context) {
    final points = _orderedRouteStops;

    final instruction = switch (_routeTarget) {
      _RouteTarget.start => 'Tap map to select your start',
      _RouteTarget.end => 'Tap map to select your destination',
      _RouteTarget.stop => 'Tap map to add another stop',
    };

    void backToDetails() {
      if (_busy) return;

      _routeRevision++;

      setState(() {
        _previewBusy = false;

        _step = _Step.information;
      });
    }

    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) backToDetails();
      },
      child: AuthBlueBackground(
        child: SafeArea(
          child: Column(
            children: [
              Container(
                margin: const EdgeInsets.fromLTRB(10, 3, 10, 10),
                padding: const EdgeInsets.fromLTRB(8, 3, 8, 11),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: ImperialDesign.cardRadius,
                  border: Border.all(
                    color: ImperialDesign.sapphire,
                    width: 1.3,
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x1810469C),
                      blurRadius: 14,
                      offset: Offset(0, 5),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Back to trip details',
                      onPressed: _busy ? null : backToDetails,
                      style: IconButton.styleFrom(
                        backgroundColor: const Color(0xFFEAF4FF),
                        foregroundColor: AuthBlue.blue,
                      ),
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Image.asset(
                            'assets/images/branding/wayhunter_logo.png',
                            height: 72,
                            width: 205,
                            fit: BoxFit.contain,
                            filterQuality: FilterQuality.high,
                            semanticLabel: 'WAYHUNTER',
                          ),
                          const SizedBox(height: 2),
                          const Text(
                            'Build Your Route',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: AuthBlue.navy,
                              fontSize: 25,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -.5,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 13,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFE8F3FF),
                              borderRadius: ImperialDesign.cardRadius,
                              border: Border.all(
                                color: ImperialDesign.sapphire,
                              ),
                            ),
                            child: const Text(
                              'STEP 2 OF 2',
                              style: TextStyle(
                                color: AuthBlue.blue,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.3,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Clear route',
                      onPressed: points.isEmpty || _busy ? null : _clearJourney,
                      style: IconButton.styleFrom(
                        backgroundColor: const Color(0xFFEAF4FF),
                        foregroundColor: AuthBlue.blue,
                      ),
                      icon: const Icon(Icons.restart_alt_rounded),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(28),
                  ),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final height = constraints.maxHeight;

                      return Stack(
                        fit: StackFit.expand,
                        children: [
                          // Map keeps the same dimensions.
                          // Journey panel overlays the map.

                          _TripRouteMap(
                            stops: points,
                            preview: _routePreview,
                            onMapTap: _onRouteMapTap,
                            cameraTopPadding: 155,
                            cameraBottomPadding: height * .36,
                          ),

                          Positioned(
                            top: 13,
                            left: 12,
                            right: 12,
                            child: Material(
                              color: Colors.white,
                              elevation: 5,
                              surfaceTintColor: Colors.transparent,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(15),
                                side: const BorderSide(
                                  color: ImperialDesign.sapphire,
                                  width: 1.1,
                                ),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(18),
                                onTap: _busy ? null : _searchRouteLocation,
                                child: const Padding(
                                  padding: EdgeInsets.all(12),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.search_rounded,
                                        color: AuthBlue.blue,
                                        size: 24,
                                      ),
                                      SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          'Search a place',
                                          style: TextStyle(
                                            color: AuthBlue.navy,
                                            fontSize: 16,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                      Icon(
                                        Icons.arrow_forward_rounded,
                                        color: AuthBlue.blue,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),

                          Positioned(
                            top: 76,
                            left: 12,
                            right: 12,
                            child: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: ImperialDesign.sapphire,
                                ),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x2210469C),
                                    blurRadius: 12,
                                    offset: Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: Column(
                                children: [
                                  Row(
                                    children: [
                                      _routeModeButton(
                                        'Start',
                                        Icons.trip_origin,
                                        _RouteTarget.start,
                                      ),
                                      const SizedBox(width: 5),
                                      _routeModeButton(
                                        'Stop',
                                        Icons.add_location_alt_outlined,
                                        _RouteTarget.stop,
                                      ),
                                      const SizedBox(width: 5),
                                      _routeModeButton(
                                        'End',
                                        Icons.flag_outlined,
                                        _RouteTarget.end,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 5),
                                  Text(
                                    instruction,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: AuthBlue.navy,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),

                          DraggableScrollableSheet(
                            initialChildSize: .34,
                            minChildSize: .18,
                            maxChildSize: .72,
                            snap: true,
                            snapSizes: const [.18, .34, .72],
                            builder: (context, controller) {
                              return _journeyPanel(context, controller);
                            },
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _routeModeButton(String label, IconData icon, _RouteTarget target) {
    final selected = _routeTarget == target;
    final compact =
        MediaQuery.sizeOf(context).width < 360 ||
        MediaQuery.textScalerOf(context).scale(1) > 1.5;

    return Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _busy ? null : () => _selectRouteTarget(target),
          borderRadius: BorderRadius.circular(12),
          child: AnimatedContainer(
            duration: ImperialDesign.motionEnabled(context)
                ? const Duration(milliseconds: 220)
                : Duration.zero,
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 3),
            decoration: BoxDecoration(
              color: selected ? ImperialDesign.blue : const Color(0xFFEDF5FF),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: selected
                    ? ImperialDesign.blue
                    : ImperialDesign.sapphire.withValues(alpha: 0.24),
              ),
            ),
            child: compact
                ? Text(
                    label,
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      color: selected ? Colors.white : AuthBlue.navy,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        icon,
                        size: 16,
                        color: selected
                            ? ImperialDesign.lightGold
                            : ImperialDesign.blue,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        label,
                        style: TextStyle(
                          color: selected ? Colors.white : AuthBlue.navy,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _journeyPanel(BuildContext context, ScrollController controller) {
    final points = _orderedRouteStops;

    final canSubmit =
        _startPlace != null &&
        _endPlace != null &&
        !_busy &&
        !_uncertainCreate &&
        !_reloadRequired;

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(29)),
        border: Border.fromBorderSide(
          BorderSide(color: ImperialDesign.sapphire, width: 1),
        ),
        boxShadow: [
          BoxShadow(
            color: Color(0x4010469C),
            blurRadius: 22,
            offset: Offset(0, -5),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(29)),
        child: ListView(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(15, 8, 15, 14),
          children: [
            Center(
              child: Container(
                width: 45,
                height: 5,
                decoration: BoxDecoration(
                  color: const Color(0xFF82AFDC),
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            const SizedBox(height: 9),

            Row(
              children: [
                Container(
                  width: 43,
                  height: 43,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE4F1FF),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: ImperialDesign.sapphire),
                  ),
                  child: const Icon(
                    Icons.alt_route_rounded,
                    color: AuthBlue.blue,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Your journey',
                        style: TextStyle(
                          color: AuthBlue.navy,
                          fontSize: 23,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Text(
                        'Swipe up for route details',
                        style: TextStyle(
                          color: Color(0xFF526B88),
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE4F1FF),
                    borderRadius: ImperialDesign.cardRadius,
                  ),
                  child: Text(
                    '${points.length} places',
                    style: const TextStyle(
                      color: AuthBlue.blue,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),

            _premiumRouteStats(points.length),

            const SizedBox(height: 11),

            SizedBox(
              width: double.infinity,
              child: RoyalGoldButton(
                label: _busy ? 'Submitting trip...' : 'Confirm & Submit Trip',
                onPressed: canSubmit ? _submitNewTrip : null,
                loading: _busy,
              ),
            ),

            if (_error case final message?)
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text(
                  message,
                  style: const TextStyle(
                    color: Color(0xFF9A3142),
                    fontSize: 14,
                  ),
                ),
              ),

            if (_uncertainCreate) ...[
              TextButton(
                onPressed: () =>
                    Navigator.of(context).pushNamed<void>(myTripPlansRoute),
                child: const Text('Check My Plans'),
              ),
              TextButton(
                onPressed: _confirmRetry,
                child: const Text('Review retry'),
              ),
            ],

            const SizedBox(height: 16),

            _premiumJourneyTimeline(points),

            const SizedBox(height: 16),

            _journeyAiCard(),

            const SizedBox(height: 14),

            _liveRouteSuggestions(),

            const SizedBox(height: 12),

            OutlinedButton.icon(
              onPressed: _busy
                  ? null
                  : () async {
                      await _chooseSavedRoute();

                      if (mounted) {
                        _scheduleRoutePreview();
                      }
                    },
              icon: const Icon(Icons.bookmarks_outlined),
              label: const Text('Use my saved trip places'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AuthBlue.blue,
                backgroundColor: const Color(0xFFEAF3FF),
                side: const BorderSide(color: ImperialDesign.sapphire),
                minimumSize: const Size.fromHeight(48),
                textStyle: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),

                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _premiumRouteStats(int count) {
    final preview = _routePreview;

    final minutes = preview?.durationMinutes.round();

    final duration = minutes == null
        ? '--'
        : minutes < 60
        ? '${minutes}m'
        : '${minutes ~/ 60}h ${minutes % 60}m';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: ImperialDesign.cardRadius,
        border: Border.all(color: ImperialDesign.sapphire),
      ),
      child: Column(
        children: [
          Row(
            children: [
              _routeStat(
                Icons.route_outlined,
                preview == null
                    ? '--'
                    : '${preview.distanceKm.toStringAsFixed(1)} km',
                'Distance',
              ),
              _routeStat(Icons.schedule_rounded, duration, 'Travel time'),
              _routeStat(Icons.location_on_outlined, '$count', 'Locations'),
            ],
          ),
          if (_previewBusy) ...[
            const SizedBox(height: 8),
            const LinearProgressIndicator(
              minHeight: 3,
              color: ImperialDesign.blue,
              backgroundColor: AuthBlue.mist,
            ),
            const SizedBox(height: 6),
            const Text(
              'Calculating your route...',
              style: TextStyle(color: AuthBlue.blue, fontSize: 12),
            ),
          ] else if (preview == null) ...[
            const SizedBox(height: 6),
            Text(
              _routeMessage ?? 'Select start and end locations',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFF64748B), fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }

  Widget _routeStat(IconData icon, String value, String label) => Expanded(
    child: Column(
      children: [
        Icon(icon, color: AuthBlue.blue, size: 19),
        const SizedBox(height: 4),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: AuthBlue.navy,
            fontSize: 15,
            fontWeight: FontWeight.w900,
          ),
        ),
        Text(
          label,
          style: const TextStyle(color: Color(0xFF64748B), fontSize: 11),
        ),
      ],
    ),
  );

  Widget _premiumJourneyTimeline(List<TripStopDraft> points) {
    return RoyalGoldEffect(
      mode: RoyalGoldMode.frame,
      child: _premiumJourneyTimelineContent(points),
    );
  }

  Widget _premiumJourneyTimelineContent(List<TripStopDraft> points) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: ImperialDesign.cardRadius,
        border: Border.all(color: ImperialDesign.sapphire, width: 1.2),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1210469C),
            blurRadius: 15,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 43,
                height: 43,
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF3FF),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: ImperialDesign.sapphire),
                ),
                child: const Icon(
                  Icons.route_rounded,
                  color: AuthBlue.blue,
                  size: 25,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Route locations',
                      style: TextStyle(
                        color: AuthBlue.navy,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Your journey, step by step',
                      style: TextStyle(
                        color: Color(0xFF64748B),
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: ImperialDesign.cardRadius,
                  border: Border.all(color: ImperialDesign.sapphire),
                ),
                child: Text(
                  '${points.length} Places',
                  style: const TextStyle(
                    color: AuthBlue.blue,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 15),

          if (points.isEmpty)
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(17),
                border: Border.all(color: ImperialDesign.sapphire),
              ),
              child: const Column(
                children: [
                  Icon(
                    Icons.add_location_alt_outlined,
                    color: AuthBlue.blue,
                    size: 35,
                  ),
                  SizedBox(height: 9),
                  Text(
                    'Start your adventure',
                    style: TextStyle(
                      color: AuthBlue.navy,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  SizedBox(height: 5),
                  Text(
                    'Select your start and destination on the map.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Color(0xFF64748B),
                      fontSize: 12,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            )
          else
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: ImperialDesign.cardRadius,
                border: Border.all(color: ImperialDesign.sapphire),
              ),
              child: Column(
                children: [
                  for (var i = 0; i < points.length; i++) ...[
                    if (i > 0) _premiumTimelineConnector(),

                    if (_startPlace != null &&
                        _endPlace != null &&
                        i == points.length - 1 &&
                        _stops.length < 98) ...[
                      _premiumAddStopButton(),
                      _premiumTimelineConnector(),
                    ],

                    TweenAnimationBuilder<double>(
                      key: ValueKey(
                        'route-$i-${points[i].name}-${points[i].latitude}-${points[i].longitude}',
                      ),
                      tween: Tween<double>(begin: 0, end: 1),
                      duration: MediaQuery.of(context).disableAnimations
                          ? Duration.zero
                          : const Duration(milliseconds: 350),
                      curve: Curves.easeOutCubic,
                      builder: (context, value, child) {
                        return Opacity(
                          opacity: value,
                          child: Transform.translate(
                            offset: Offset(8 * (1 - value), 0),
                            child: child,
                          ),
                        );
                      },
                      child: _journeyLocation(points[i], i),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _premiumTimelineConnector() {
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(left: 23),
        child: Column(
          children: [
            for (var i = 0; i < 3; i++)
              Container(
                width: 3,
                height: 4,
                margin: const EdgeInsets.symmetric(vertical: 1.5),
                decoration: BoxDecoration(
                  color: AuthBlue.gold,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _premiumAddStopButton() {
    final selected = _routeTarget == _RouteTarget.stop;

    return Material(
      color: selected ? const Color(0xFFE9F4FF) : const Color(0xFFF7FBFF),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: _busy
            ? null
            : () {
                setState(() {
                  _routeTarget = _RouteTarget.stop;
                });

                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Swipe the journey panel down and tap the map to add a stop.',
                      ),
                      backgroundColor: AuthBlue.blue,
                      duration: Duration(seconds: 3),
                    ),
                  );
              },
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? AuthBlue.blue : const Color(0xFFC5DDF5),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 31,
                height: 31,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: AuthBlue.gold),
                ),
                child: const Icon(
                  Icons.add_rounded,
                  color: AuthBlue.blue,
                  size: 21,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Add another stop',
                      style: TextStyle(
                        color: AuthBlue.blue,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      selected
                          ? 'Tap a location on the map'
                          : 'Explore more along the way',
                      style: const TextStyle(
                        color: Color(0xFF64748B),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: AuthBlue.blue),
            ],
          ),
        ),
      ),
    );
  }

  Widget _journeyLocation(TripStopDraft point, int index) {
    final isStart = _startPlace != null && index == 0;

    final isEnd = _endPlace != null && index == _orderedRouteStops.length - 1;

    final color = isStart
        ? const Color(0xFF16865C)
        : isEnd
        ? const Color(0xFFC74646)
        : AuthBlue.blue;

    final stopIndex = index - (_startPlace == null ? 0 : 1);

    final pinned =
        point.name.startsWith('Start - ') ||
        point.name.startsWith('End - ') ||
        point.name.startsWith('Stop - ');

    final label = isStart
        ? 'Start place'
        : isEnd
        ? 'Destination'
        : 'Stop ${stopIndex + 1}';

    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.fromLTRB(11, 9, 4, 9),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: ImperialDesign.cardRadius,
        border: Border.all(color: const Color(0xFFD6E4F0)),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: color,
            child: Text(
              '${index + 1}',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  pinned ? label : point.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AuthBlue.navy,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  pinned && point.latitude != null && point.longitude != null
                      ? '${point.latitude!.toStringAsFixed(5)}, '
                            '${point.longitude!.toStringAsFixed(5)}'
                      : label,
                  maxLines: 2,
                  style: TextStyle(
                    color: color,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          if (!isStart && !isEnd) ...[
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'Move stop up',
              onPressed: !_busy && stopIndex > 0
                  ? () {
                      _moveStop(stopIndex, stopIndex - 1);
                      _scheduleRoutePreview();
                    }
                  : null,
              icon: const Icon(Icons.keyboard_arrow_up_rounded, size: 22),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'Move stop down',
              onPressed: !_busy && stopIndex < _stops.length - 1
                  ? () {
                      _moveStop(stopIndex, stopIndex + 1);
                      _scheduleRoutePreview();
                    }
                  : null,
              icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 22),
            ),
          ],
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: 'Remove location',
            onPressed: _busy ? null : () => _removeJourneyPoint(index),
            icon: const Icon(
              Icons.close_rounded,
              color: Color(0xFF64748B),
              size: 20,
            ),
          ),
        ],
      ),
    );
  }

  // Match only real saved locations.
  // A nearby match means approximately within 5 km.

  bool _placesMatch(TripStopDraft selected, TripStop saved) {
    final selectedId = selected.placeId;
    final savedId = saved.placeId;

    if (selectedId != null && savedId != null && selectedId == savedId) {
      return true;
    }

    final lat1 = selected.latitude;
    final lon1 = selected.longitude;
    final lat2 = saved.latitude;
    final lon2 = saved.longitude;

    if (lat1 == null || lon1 == null || lat2 == null || lon2 == null) {
      return false;
    }

    if (!lat1.isFinite || !lon1.isFinite || !lat2.isFinite || !lon2.isFinite) {
      return false;
    }

    final dy = (lat1.toDouble() - lat2.toDouble()) * 111.2;

    final dx = (lon1.toDouble() - lon2.toDouble()) * 110.0;

    return (dx * dx + dy * dy) <= 25;
  }

  int _matchedLocationCount(TripPlan plan) {
    final selected = _orderedRouteStops;
    final used = <int>{};

    var count = 0;

    for (final point in selected) {
      for (var i = 0; i < plan.stops.length; i++) {
        if (used.contains(i)) continue;

        if (_placesMatch(point, plan.stops[i])) {
          used.add(i);
          count++;
          break;
        }
      }
    }

    return count;
  }

  Future<void> _applyMatchedRoute(TripPlan plan) async {
    if (_busy || !widget.api.canShowPrivateData) return;

    final ordered = [...plan.stops]..sort((a, b) => a.order.compareTo(b.order));

    if (ordered.length < 2 ||
        ordered.length > 100 ||
        ordered.any(
          (stop) => stop.latitude == null || stop.longitude == null,
        )) {
      return;
    }

    final confirmed =
        await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(26),
              side: const BorderSide(
                color: ImperialDesign.sapphire,
                width: 1.5,
              ),
            ),
            title: Column(
              children: [
                Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE4F1FF),
                    shape: BoxShape.circle,
                    border: Border.all(color: AuthBlue.gold, width: 1.4),
                  ),
                  child: const Icon(
                    Icons.alt_route_rounded,
                    color: AuthBlue.blue,
                    size: 36,
                  ),
                ),
                const SizedBox(height: 15),
                const Text(
                  'Use this saved route?',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AuthBlue.navy,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  plan.information.name,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AuthBlue.blue,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Your current route locations will be replaced with the selected saved route.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Color(0xFF48617E),
                    fontSize: 14,
                    height: 1.5,
                  ),
                ),
              ],
            ),
            actionsAlignment: MainAxisAlignment.center,
            actions: [
              OutlinedButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AuthBlue.blue,
                  side: const BorderSide(color: Color(0xFF8DB9E1)),
                  minimumSize: const Size(95, 45),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(13),
                  ),
                ),
                child: const Text(
                  'Cancel',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              _TravellerImperialButton(
                child: FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF0866CC),
                    foregroundColor: Colors.white,
                    minimumSize: const Size(105, 45),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13),
                      side: const BorderSide(
                        color: ImperialDesign.sapphire,
                        width: 1.3,
                      ),
                    ),
                  ),
                  child: const Text(
                    'Use route',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ],
          ),
        ) ??
        false;

    if (!mounted || !confirmed || _busy || !widget.api.canShowPrivateData) {
      return;
    }

    setState(() {
      _startPlace = _asDraft(ordered.first);
      _endPlace = _asDraft(ordered.last);

      _routeStart.text = ordered.first.name;
      _routeEnd.text = ordered.last.name;

      _stops
        ..clear()
        ..addAll(ordered.skip(1).take(ordered.length - 2).map(_asDraft));

      _clearStopInput();
      _routeTarget = _RouteTarget.stop;
      _routePreview = null;
      _routeMessage = null;
    });

    _scheduleRoutePreview();
  }

  String _aiLocationName(TripStopDraft point) {
    final lat = point.latitude;
    final lon = point.longitude;

    if (lat == null || lon == null) {
      return point.name;
    }

    return '${point.name} (${lat.toStringAsFixed(5)}, '
        '${lon.toStringAsFixed(5)})';
  }

  Future<void> _openJourneyAiPlanner() async {
    if (_busy || !widget.api.canShowPrivateData) return;

    final info = _info;
    final start = _startPlace;
    final end = _endPlace;

    if (info == null || start == null || end == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Select your start and destination first.'),
          backgroundColor: AuthBlue.blue,
        ),
      );
      return;
    }

    final services = FoundationServices.of(context);

    final request = AiTripRequest(
      startLocation: _aiLocationName(start),
      destination: _aiLocationName(end),
      startDate: info.start,
      endDate: info.end,
      budgetLkr: info.budget,
      vehicleType: info.vehicle,
      headcount: info.headcount,
      preferences: [
        'Trip name: ${info.name}',
        if (_stops.isNotEmpty)
          'Existing stops: ${_stops.map(_aiLocationName).join('; ')}',
        'Recommend suitable places in Sri Lanka.',
        'Respect the travel dates and budget.',
        'Keep the selected start and destination.',
      ].join('\n'),
    );

    final selected = await Navigator.of(context).push<List<TripStopDraft>>(
      MaterialPageRoute<List<TripStopDraft>>(
        fullscreenDialog: true,
        builder: (_) => _JourneyAiPlanner(
          services: services,
          request: request,
          tripName: info.name,
          existingStops: List.unmodifiable(_orderedRouteStops),
          canShowPrivateData: () => mounted && widget.api.canShowPrivateData,
        ),
      ),
    );

    if (!mounted ||
        selected == null ||
        selected.isEmpty ||
        _busy ||
        _step != _Step.stops ||
        !widget.api.canShowPrivateData) {
      return;
    }

    final additions = <TripStopDraft>[];

    for (final point in selected) {
      final lat = point.latitude;
      final lon = point.longitude;

      if (lat == null ||
          lon == null ||
          !lat.isFinite ||
          !lon.isFinite ||
          lat.abs() > 90 ||
          lon.abs() > 180 ||
          !TripStopDraft.isValidName(point.name)) {
        continue;
      }

      final duplicate = [..._orderedRouteStops, ...additions].any(
        (existing) =>
            existing.name.trim().toLowerCase() ==
                point.name.trim().toLowerCase() ||
            (existing.latitude != null &&
                existing.longitude != null &&
                (existing.latitude! - lat).abs() < .0001 &&
                (existing.longitude! - lon).abs() < .0001),
      );

      if (!duplicate) {
        additions.add(point);
      }
    }

    if (_orderedRouteStops.length + additions.length > 25) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Route preview supports up to 25 locations. '
            'Remove some stops before applying this plan.',
          ),
        ),
      );
      return;
    }

    if (additions.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No new confirmed locations to add.')),
      );
      return;
    }

    setState(() {
      _stops.addAll(additions);
      _routeTarget = _RouteTarget.stop;
      _routeMessage = null;
    });

    _scheduleRoutePreview();

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: const Color(0xFF16865C),
        content: Text(
          '${additions.length} AI location(s) added to your journey.',
        ),
      ),
    );
  }

  Widget _journeyAiCard() {
    return RoyalGoldEffect(
      mode: RoyalGoldMode.frame,
      child: _journeyAiCardContent(),
    );
  }

  Widget _journeyAiCardContent() {
    final ready = _info != null && _startPlace != null && _endPlace != null;

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: ImperialDesign.cardRadius,
        border: Border.all(color: ImperialDesign.sapphire, width: 1.2),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1510469C),
            blurRadius: 15,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 49,
                height: 49,
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF3D4),
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: ImperialDesign.sapphire),
                ),
                child: const Icon(
                  Icons.auto_awesome_rounded,
                  color: Color(0xFFB8860B),
                  size: 28,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'AI Trip Planner',
                      style: TextStyle(
                        color: AuthBlue.navy,
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'Discover amazing places and create a personalised '
            'itinerary using your existing trip details.',
            style: TextStyle(
              color: Color(0xFF48617E),
              fontSize: 13,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Icon(
                ready ? Icons.check_circle_rounded : Icons.info_outline_rounded,
                color: ready ? const Color(0xFF16865C) : AuthBlue.blue,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  ready
                      ? 'Your trip details are ready'
                      : 'Select your start and destination first',
                  style: const TextStyle(
                    color: AuthBlue.navy,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _TravellerImperialButton(
            child: FilledButton.icon(
              onPressed: _busy ? null : _openJourneyAiPlanner,
              icon: const Icon(
                Icons.auto_awesome_rounded,
                color: Color(0xFFFFE5A0),
              ),
              label: const Text('Plan with AI'),
              style: FilledButton.styleFrom(
                backgroundColor: ImperialDesign.deepBlue,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(50),
                textStyle: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: const BorderSide(
                    color: ImperialDesign.sapphire,
                    width: 1.4,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _liveRouteSuggestions() {
    return RoyalGoldEffect(
      mode: RoyalGoldMode.frame,
      child: _liveRouteSuggestionsContent(),
    );
  }

  Widget _liveRouteSuggestionsContent() => Container(
    padding: const EdgeInsets.all(13),
    decoration: BoxDecoration(
      boxShadow: const [
        BoxShadow(
          color: Color(0x2006469C),
          blurRadius: 16,
          offset: Offset(0, 6),
        ),
      ],
      color: Colors.white,
      borderRadius: ImperialDesign.cardRadius,
      border: Border.all(color: ImperialDesign.sapphire, width: 1.2),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Row(
          children: [
            Icon(Icons.auto_awesome_rounded, color: AuthBlue.gold, size: 27),
            SizedBox(width: 9),
            Expanded(
              child: Text(
                'Suggested trips',
                style: TextStyle(
                  color: AuthBlue.navy,
                  fontSize: 19,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        const Text(
          'Discover routes similar to your selected places.',
          style: TextStyle(color: Color(0xFF64748B), fontSize: 12),
        ),
        const SizedBox(height: 13),
        FutureBuilder<List<TripPlan>>(
          future: _savedPlanSuggestions,
          builder: (context, snapshot) {
            if (!widget.api.canShowPrivateData) {
              return const Text('Sign in to view your saved routes.');
            }

            if (_orderedRouteStops.length < 2) {
              return _suggestionMessage(
                Icons.add_location_alt_outlined,
                'Choose your destinations',
                'Select two or more places to find similar saved routes.',
              );
            }

            if (snapshot.connectionState != ConnectionState.done) {
              return const LinearProgressIndicator(color: AuthBlue.blue);
            }

            if (snapshot.hasError) {
              return TextButton.icon(
                onPressed: _loadSavedRouteSuggestions,
                icon: const Icon(Icons.refresh),
                label: const Text('Retry loading saved routes'),
              );
            }

            final matches =
                (snapshot.data ?? const <TripPlan>[])
                    .where(
                      (plan) =>
                          plan.stops.length >= 2 &&
                          plan.stops.length <= 100 &&
                          plan.stops.every(
                            (stop) =>
                                stop.latitude != null && stop.longitude != null,
                          ) &&
                          _matchedLocationCount(plan) >= 2,
                    )
                    .toList()
                  ..sort(
                    (a, b) => _matchedLocationCount(
                      b,
                    ).compareTo(_matchedLocationCount(a)),
                  );

            if (matches.isEmpty) {
              return _suggestionMessage(
                Icons.explore_outlined,
                'No matching saved routes',
                'Keep exploring. You can build your own route directly on the map.',
              );
            }

            return Column(
              children: [
                for (final plan in matches.take(5)) _matchedRouteCard(plan),
              ],
            );
          },
        ),
        const SizedBox(height: 14),
        const Divider(color: Color(0xFFDCE9F7)),
        const SizedBox(height: 8),
        const Text(
          'Shared trip ideas',
          style: TextStyle(
            color: AuthBlue.navy,
            fontSize: 16,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Completed trips shared with you.',
          style: TextStyle(color: Color(0xFF64748B), fontSize: 12),
        ),
        const SizedBox(height: 10),
        FutureBuilder<List<SuggestedTripPlan>>(
          future: _sharedTripSuggestions,
          builder: (context, snapshot) {
            if (!widget.api.canShowPrivateData) {
              return const SizedBox.shrink();
            }

            if (snapshot.connectionState != ConnectionState.done) {
              return const LinearProgressIndicator(color: AuthBlue.blue);
            }

            if (snapshot.hasError) {
              return TextButton.icon(
                onPressed: _retrySharedSuggestions,
                icon: const Icon(Icons.refresh),
                label: const Text('Retry shared trips'),
              );
            }

            final trips = snapshot.data ?? const <SuggestedTripPlan>[];

            if (trips.isEmpty) {
              return _suggestionMessage(
                Icons.group_outlined,
                'No shared trips yet',
                'Shared completed trips will appear here when available.',
              );
            }

            return Column(
              children: [
                for (final trip in trips.take(5))
                  Card(
                    color: Colors.white,
                    elevation: 0,
                    shape: const RoundedRectangleBorder(
                      borderRadius: ImperialDesign.cardRadius,
                      side: BorderSide(
                        color: ImperialDesign.sapphire,
                        width: 1,
                      ),
                    ),
                    child: ListTile(
                      leading: const CircleAvatar(
                        backgroundColor: Color(0xFFE1EEFC),
                        child: Icon(Icons.route_rounded, color: AuthBlue.blue),
                      ),
                      title: Text(
                        trip.information.name,
                        style: const TextStyle(
                          color: AuthBlue.navy,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      subtitle: Text('${trip.stopCount} locations'),
                      trailing: const Icon(
                        Icons.arrow_forward_ios_rounded,
                        size: 16,
                        color: AuthBlue.blue,
                      ),
                      onTap: _busy
                          ? null
                          : () => Navigator.of(context).pushNamed<void>(
                              AppRoutes.suggestedTripDetails,
                              arguments: TripPlanRef(trip.id),
                            ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    ),
  );

  Widget _suggestionMessage(IconData icon, String title, String message) =>
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFEDF5FF),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: ImperialDesign.sapphire.withValues(alpha: 0.30),
          ),
        ),
        child: Row(
          children: [
            Icon(icon, size: 30, color: AuthBlue.blue),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: AuthBlue.navy,
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    message,
                    style: const TextStyle(
                      color: Color(0xFF64748B),
                      fontSize: 12,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _matchedRouteCard(TripPlan plan) {
    final ordered = [...plan.stops]..sort((a, b) => a.order.compareTo(b.order));

    final matches = _matchedLocationCount(plan);

    return Container(
      margin: const EdgeInsets.only(bottom: 11),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: ImperialDesign.cardRadius,
        border: Border.all(color: ImperialDesign.sapphire, width: 1.2),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1410469C),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: const Color(0xFFE4F1FF),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: ImperialDesign.sapphire),
                ),
                child: const Icon(
                  Icons.route_rounded,
                  color: AuthBlue.blue,
                  size: 26,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  plan.information.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AuthBlue.navy,
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 11),

          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: const Color(0xFFE9F8EF),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.check_circle_outline,
                  color: Color(0xFF16865C),
                  size: 20,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    '$matches nearby or matching locations',
                    style: const TextStyle(
                      color: Color(0xFF146C48),
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          if (ordered.isNotEmpty) ...[
            _suggestedEndpoint(
              'START',
              ordered.first.name,
              const Color(0xFF16865C),
            ),

            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Container(
                width: 2,
                height: 18,
                color: const Color(0xFFBDD8EF),
              ),
            ),

            _suggestedEndpoint(
              'DESTINATION',
              ordered.last.name,
              const Color(0xFFC74646),
            ),
          ],

          const SizedBox(height: 12),

          Row(
            children: [
              const Icon(
                Icons.location_on_outlined,
                color: AuthBlue.blue,
                size: 19,
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  '${ordered.length} saved locations',
                  style: const TextStyle(
                    color: Color(0xFF536A86),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          _TravellerImperialButton(
            child: FilledButton.icon(
              onPressed: _busy ? null : () => _applyMatchedRoute(plan),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF0866CC),
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(47),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: const BorderSide(
                    color: ImperialDesign.sapphire,
                    width: 1.3,
                  ),
                ),
                textStyle: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
              icon: const Icon(Icons.alt_route_rounded),
              label: const Text('Use this route'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _suggestedEndpoint(String label, String name, Color color) => Row(
    children: [
      Container(
        width: 14,
        height: 14,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 2),
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 10,
                fontWeight: FontWeight.w900,
                letterSpacing: .8,
              ),
            ),
            Text(
              name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AuthBlue.navy,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    ],
  );

  Widget _stepBanner() {
    final first = _step == _Step.information;

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 360;
        return Container(
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(40),
            border: Border.all(color: ImperialDesign.sapphire, width: 1.5),
            boxShadow: const [
              BoxShadow(
                color: Color(0x2610469C),
                blurRadius: 17,
                offset: Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 350),
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? 8 : 16,
                  vertical: compact ? 8 : 11,
                ),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFF1975D2),
                      Color(0xFF06469C),
                      Color(0xFF062B65),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(30),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x4410469C),
                      blurRadius: 10,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: Semantics(
                  label: first ? 'Step 1 of 2' : 'Step 2 of 2',
                  child: ExcludeSemantics(
                    child: Text(
                      compact
                          ? first
                                ? '1 / 2'
                                : '2 / 2'
                          : first
                          ? 'Step 1 of 2'
                          : 'Step 2 of 2',
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: compact ? 12 : 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(width: compact ? 7 : 12),
              Expanded(
                child: Text(
                  first ? 'Trip details' : 'Route and stops',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AuthBlue.navy,
                    fontSize: compact ? 13 : 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (!compact) ...[
                const SizedBox(
                  width: 49,
                  height: 36,
                  child: Stack(
                    children: [
                      Positioned(
                        left: 0,
                        bottom: 0,
                        child: Icon(
                          Icons.location_on_outlined,
                          size: 22,
                          color: Color(0xFF6197C9),
                        ),
                      ),
                      Center(
                        child: Icon(
                          Icons.more_horiz_rounded,
                          size: 22,
                          color: Color(0xFF6197C9),
                        ),
                      ),
                      Positioned(
                        right: 0,
                        top: 0,
                        child: Icon(
                          Icons.location_on_rounded,
                          size: 22,
                          color: AuthBlue.blue,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
              ],
            ],
          ),
        );
      },
    );
  }

  InputDecoration _premiumDecoration(String label, IconData icon) {
    final radius = BorderRadius.circular(14);

    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(
        color: Color(0xFF526B88),
        fontSize: 13,
        fontWeight: FontWeight.w600,
      ),
      floatingLabelStyle: const TextStyle(
        color: ImperialDesign.blue,
        fontWeight: FontWeight.w800,
      ),
      prefixIcon: Icon(icon, color: ImperialDesign.blue, size: 21),
      prefixIconConstraints: const BoxConstraints(minWidth: 39, minHeight: 42),
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: radius,
        borderSide: const BorderSide(color: ImperialDesign.sapphire),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: const BorderSide(color: ImperialDesign.sapphire, width: 1),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: const BorderSide(color: ImperialDesign.blue, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: const BorderSide(color: Color(0xFFD84343), width: 1.3),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: const BorderSide(color: Color(0xFFD84343), width: 2),
      ),
      errorMaxLines: 3,
    );
  }

  Widget _premiumInput({
    required String label,
    required IconData icon,
    required TextEditingController controller,
    required String? Function(String?) validator,
    TextInputType? keyboardType,
  }) => TextFormField(
    controller: controller,
    keyboardType: keyboardType,
    validator: validator,
    textInputAction: TextInputAction.next,
    style: const TextStyle(
      color: AuthBlue.navy,
      fontSize: 14,
      fontWeight: FontWeight.w600,
    ),
    decoration: _premiumDecoration(label, icon),
  );

  Widget _premiumCard({
    required IconData icon,
    required String title,
    required List<Widget> children,
    bool compact = false,
  }) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        borderRadius: ImperialDesign.cardRadius,
        boxShadow: [
          BoxShadow(
            color: Color(0x2006469C),
            blurRadius: 17,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: RoyalGoldEffect(
        mode: RoyalGoldMode.frame,
        child: Material(
          color: Colors.white,
          surfaceTintColor: Colors.transparent,
          borderRadius: ImperialDesign.cardRadius,
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: EdgeInsets.all(compact ? 10 : 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (compact)
                  Semantics(
                    header: true,
                    label: title,
                    child: const SizedBox.shrink(),
                  )
                else ...[
                  _TripSectionTitle(icon: icon, title: title),
                  const SizedBox(height: 14),
                ],
                ...children,
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _tripDetailsForm({bool compact = false}) => Form(
    key: _form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: compact ? 0 : 7),
        _premiumCard(
          icon: Icons.assignment_outlined,
          title: 'Trip basics',
          compact: compact,
          children: [
            _premiumInput(
              label: 'Trip name',
              icon: Icons.edit_outlined,
              controller: _name,
              validator: (value) => _requiredText(value, 200),
            ),
            const SizedBox(height: 10),
            if (compact) ...[
              _dateInput(
                label: 'Start date',
                controller: _start,
                isStart: true,
              ),
              const SizedBox(height: 8),
              _dateInput(label: 'End date', controller: _end, isStart: false),
            ] else
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _dateInput(
                      label: 'Start date',
                      controller: _start,
                      isStart: true,
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: _dateInput(
                      label: 'End date',
                      controller: _end,
                      isStart: false,
                    ),
                  ),
                ],
              ),
          ],
        ),
        const SizedBox(height: 13),
        _premiumCard(
          icon: Icons.groups_outlined,
          title: 'Traveller details',
          compact: compact,
          children: [
            _premiumInput(
              label: 'Budget (LKR)',
              icon: Icons.account_balance_wallet_outlined,
              controller: _budget,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              validator: (value) => parseTripBudget(value ?? '') == null
                  ? 'Enter a valid budget.'
                  : null,
            ),
            const SizedBox(height: 10),
            _premiumInput(
              label: 'Number of travellers',
              icon: Icons.people_outline,
              controller: _headcount,
              keyboardType: TextInputType.number,
              validator: (value) => parseTripHeadcount(value ?? '') == null
                  ? 'Enter a valid traveller count.'
                  : null,
            ),
            if (widget.plan == null) ...[
              const SizedBox(height: 12),
              compact
                  ? OutlinedButton(
                      onPressed: _openFriendPicker,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AuthBlue.blue,
                        backgroundColor: const Color(0xFFEAF3FF),
                        minimumSize: const Size.fromHeight(46),
                        side: const BorderSide(
                          color: ImperialDesign.sapphire,
                          width: 1.2,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        textStyle: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.person_add_alt_1_outlined, size: 21),
                          Text(
                            _selectedFriendIds.isEmpty
                                ? 'Add Friends (Optional)'
                                : 'Friends selected (${_selectedFriendIds.length})',
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    )
                  : OutlinedButton.icon(
                      onPressed: _openFriendPicker,
                      icon: const Icon(
                        Icons.person_add_alt_1_outlined,
                        size: 21,
                      ),
                      label: Text(
                        _selectedFriendIds.isEmpty
                            ? 'Add Friends (Optional)'
                            : 'Friends selected (${_selectedFriendIds.length})',
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AuthBlue.blue,
                        backgroundColor: const Color(0xFFEAF3FF),
                        minimumSize: const Size.fromHeight(46),
                        side: const BorderSide(
                          color: ImperialDesign.sapphire,
                          width: 1.2,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        textStyle: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ),
            ],
          ],
        ),
        const SizedBox(height: 12),
      ],
    ),
  );

  Widget _routeBuilder() => LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxHeight < 540;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.plan == null) ...[
            _sharedSuggestionSummary(compact),
            SizedBox(height: compact ? 4 : 7),
          ],
          Expanded(
            flex: compact ? 4 : 5,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: _TripRouteMap(
                stops: _orderedRouteStops,
                preview: _routePreview,
                onMapTap: _onRouteMapTap,
              ),
            ),
          ),
          const SizedBox(height: 5),
          Wrap(
            spacing: 4,
            children: [
              ChoiceChip(
                label: const Text('Start'),
                selected: _routeTarget == _RouteTarget.start,
                onSelected: (_) => _selectRouteTarget(_RouteTarget.start),
              ),
              ChoiceChip(
                label: const Text('End'),
                selected: _routeTarget == _RouteTarget.end,
                onSelected: (_) => _selectRouteTarget(_RouteTarget.end),
              ),
              ChoiceChip(
                label: const Text('Stop'),
                selected: _routeTarget == _RouteTarget.stop,
                onSelected: (_) => _selectRouteTarget(_RouteTarget.stop),
              ),
              TextButton.icon(
                onPressed: _searchPlaces,
                icon: const Icon(Icons.search, size: 17),
                label: const Text('Search place'),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _routeStart,
                  decoration: const InputDecoration(
                    labelText: 'Start place',
                    prefixIcon: Icon(Icons.trip_origin, size: 18),
                  ),
                  onTap: () => _selectRouteTarget(_RouteTarget.start),
                  onChanged: (_) => setState(() => _routePreview = null),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: TextField(
                  controller: _routeEnd,
                  decoration: const InputDecoration(
                    labelText: 'End place',
                    prefixIcon: Icon(Icons.flag_outlined, size: 18),
                  ),
                  onTap: () => _selectRouteTarget(_RouteTarget.end),
                  onChanged: (_) => setState(() => _routePreview = null),
                ),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _stop,
                  decoration: InputDecoration(
                    labelText: _editingStop == null
                        ? 'Add a stop'
                        : 'Edit stop',
                    prefixIcon: const Icon(
                      Icons.add_location_alt_outlined,
                      size: 18,
                    ),
                    errorText: _stopError,
                  ),
                  onTap: () => _selectRouteTarget(_RouteTarget.stop),
                ),
              ),
              IconButton(
                tooltip: 'Add stop',
                onPressed: _saveStop,
                icon: const Icon(Icons.add_circle, color: AuthBlue.blue),
              ),
              IconButton(
                tooltip: 'Preview route from backend',
                onPressed: _previewBusy ? null : _previewRoute,
                icon: _previewBusy
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.alt_route, color: AuthBlue.blue),
              ),
            ],
          ),
          if (_stops.isNotEmpty)
            SizedBox(
              height: compact ? 29 : 36,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (var i = 0; i < _stops.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(right: 5),
                      child: InputChip(
                        label: Text(
                          '${i + 1}. ${_stops[i].name}',
                          overflow: TextOverflow.ellipsis,
                        ),
                        onPressed: () => _editStop(_stops[i]),
                        onDeleted: () => _removeStop(_stops[i]),
                      ),
                    ),
                ],
              ),
            ),
          Row(
            children: [
              Expanded(
                child: TextButton.icon(
                  onPressed: _chooseSavedRoute,
                  icon: const Icon(Icons.bookmarks_outlined, size: 17),
                  label: const Text(
                    'Use my saved trip places',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              if (_routeMessage case final message?)
                Expanded(
                  flex: 2,
                  child: Text(
                    message,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 10, color: AuthBlue.navy),
                  ),
                ),
            ],
          ),
        ],
      );
    },
  );

  Widget _sharedSuggestionSummary(bool compact) => SizedBox(
    height: compact ? 72 : 82,
    child: AuthGlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: FutureBuilder<List<SuggestedTripPlan>>(
        future: _sharedTripSuggestions,
        builder: (context, snapshot) {
          final pending = snapshot.connectionState != ConnectionState.done;
          final failed = snapshot.hasError;
          final trips = snapshot.data ?? const <SuggestedTripPlan>[];
          final trip = trips.isEmpty ? null : trips.first;
          return Row(
            children: [
              const Icon(
                Icons.lightbulb_outline,
                color: AuthBlue.blue,
                size: 18,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Suggested trips',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AuthBlue.navy,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      pending
                          ? 'Loading trips shared with you…'
                          : failed
                          ? 'Could not load trip suggestions.'
                          : trip == null
                          ? 'No completed trips have been shared with you yet.'
                          : '${trip.information.name} · ${trip.stopCount} stops',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10,
                        color: AuthBlue.navy,
                      ),
                    ),
                  ],
                ),
              ),
              if (pending)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              else if (failed)
                IconButton(
                  tooltip: 'Retry shared-trip suggestions',
                  visualDensity: VisualDensity.compact,
                  onPressed: _retrySharedSuggestions,
                  icon: const Icon(Icons.refresh, size: 18),
                )
              else if (trip != null)
                IconButton(
                  tooltip: 'View shared trip',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => Navigator.of(context).pushNamed<void>(
                    AppRoutes.suggestedTripDetails,
                    arguments: TripPlanRef(trip.id),
                  ),
                  icon: const Icon(Icons.arrow_forward, size: 18),
                )
              else
                TextButton(
                  onPressed: () => Navigator.of(
                    context,
                  ).pushNamed<void>(AppRoutes.suggestedTrips),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                  ),
                  child: const Text('Browse', style: TextStyle(fontSize: 10)),
                ),
            ],
          );
        },
      ),
    ),
  );

  Widget _editor(BuildContext context) => PopScope<Object?>(
    canPop: !_busy && _step == _Step.information,
    onPopInvokedWithResult: (didPop, _) {
      if (didPop || _busy || _step == _Step.information) return;
      setState(() {
        _step = _step == _Step.review && widget.plan == null
            ? _Step.stops
            : _Step.information;
      });
    },
    child: TripContent(
      controller: widget.draft != null && _step == _Step.stops
          ? _stopsScroll
          : null,
      title: switch (_step) {
        _Step.information =>
          widget.plan == null ? 'Trip information' : 'Edit saved trip',
        _Step.stops => 'Trip stops',
        _Step.review => 'Review trip',
      },
      children: switch (_step) {
        _Step.information => _information(),
        _Step.stops => _editStops(),
        _Step.review => _review(),
      },
    ),
  );
}

class _TripRouteMap extends StatefulWidget {
  const _TripRouteMap({
    required this.stops,
    required this.preview,
    required this.onMapTap,
    this.cameraTopPadding = 36,
    this.cameraBottomPadding = 36,
  });

  final double cameraTopPadding;
  final double cameraBottomPadding;

  final List<TripStopDraft> stops;
  final TripRoutePreview? preview;
  final void Function(double latitude, double longitude) onMapTap;

  @override
  State<_TripRouteMap> createState() => _TripRouteMapState();
}

class _TripRouteMapState extends State<_TripRouteMap> {
  late final bool _configured = configureMapboxAccessToken();
  mapbox.MapboxMap? _map;
  mapbox.PointAnnotationManager? _points;
  mapbox.PolylineAnnotationManager? _line;
  bool _loading = true;
  bool _working = false;
  bool _redrawPending = false;
  String? _error;

  @override
  void didUpdateWidget(_TripRouteMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldStops = oldWidget.stops;
    final newStops = widget.stops;

    var stopsChanged = oldStops.length != newStops.length;

    if (!stopsChanged) {
      for (var i = 0; i < newStops.length; i++) {
        if (oldStops[i].latitude != newStops[i].latitude ||
            oldStops[i].longitude != newStops[i].longitude ||
            oldStops[i].name != newStops[i].name) {
          stopsChanged = true;
          break;
        }
      }
    }

    if (stopsChanged || oldWidget.preview != widget.preview) {
      _draw();
    }
  }

  Future<void> _initialize(mapbox.MapboxMap map) async {
    _map = map;
    try {
      _points = await map.annotations.createPointAnnotationManager();
      _line = await map.annotations.createPolylineAnnotationManager();
      map.addInteraction(
        mapbox.TapInteraction.onMap((event) {
          final position = event.point.coordinates;
          widget.onMapTap(position.lat.toDouble(), position.lng.toDouble());
        }),
      );
      if (!mounted) return;
      setState(() => _loading = false);
      await _draw();
    } on Exception {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Could not initialize the Mapbox route map.';
        });
      }
    }
  }

  Future<void> _draw() async {
    final points = _points;
    final line = _line;
    if (points == null || line == null) return;

    if (_working) {
      _redrawPending = true;
      return;
    }
    _working = true;
    try {
      await points.deleteAll();
      await line.deleteAll();
      final validStops = widget.stops
          .where((stop) => stop.latitude != null && stop.longitude != null)
          .toList(growable: false);
      if (validStops.isNotEmpty) {
        await points.createMulti([
          for (final (index, stop) in validStops.indexed)
            mapbox.PointAnnotationOptions(
              geometry: mapbox.Point(
                coordinates: mapbox.Position(
                  stop.longitude!.toDouble(),
                  stop.latitude!.toDouble(),
                ),
              ),
              textField: '${index + 1}',
              textSize: 15,
              textColor: const Color(0xFF14365B).toARGB32(),
              textHaloColor: Colors.white.toARGB32(),
              textHaloWidth: 2,
            ),
        ]);
      }
      final cameraMap = _map;

      if (cameraMap != null &&
          validStops.length == 1 &&
          widget.preview == null) {
        final stop = validStops.first;

        await cameraMap.setCamera(
          mapbox.CameraOptions(
            center: mapbox.Point(
              coordinates: mapbox.Position(
                stop.longitude!.toDouble(),
                stop.latitude!.toDouble(),
              ),
            ),
            zoom: 15,
          ),
        );
      }

      final route = widget.preview?.geometry;
      if (route != null && route.length >= 2) {
        await line.create(
          mapbox.PolylineAnnotationOptions(
            geometry: mapbox.LineString(
              coordinates: [
                for (final point in route)
                  mapbox.Position(point.longitude, point.latitude),
              ],
            ),
            lineColor: const Color(0xFF0876C9).toARGB32(),
            lineWidth: 5,
          ),
        );
        final map = _map;
        if (map != null) {
          await map.setCamera(
            await map.cameraForCoordinates(
              [
                for (final point in route)
                  mapbox.Point(
                    coordinates: mapbox.Position(
                      point.longitude,
                      point.latitude,
                    ),
                  ),
              ],
              mapbox.MbxEdgeInsets(
                top: widget.cameraTopPadding,
                left: 30,
                bottom: widget.cameraBottomPadding,
                right: 30,
              ),
              null,
              null,
            ),
          );
        }
      }
    } on Exception {
      if (mounted) setState(() => _error = 'Could not update the route map.');
    } finally {
      _working = false;

      if (mounted && _redrawPending) {
        _redrawPending = false;
        await _draw();
      }
    }
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      if (_configured)
        mapbox.MapWidget(
          key: ValueKey(_configured),
          styleUri: mapbox.MapboxStyles.MAPBOX_STREETS,
          viewport: mapbox.CameraViewportState(
            center: mapbox.Point(coordinates: mapbox.Position(80.7718, 7.8731)),
            zoom: 6.3,
          ),
          onMapCreated: _initialize,
          onMapLoadErrorListener: (_) {
            if (mounted) {
              setState(() {
                _loading = false;
                _error = 'Mapbox could not load the map.';
              });
            }
          },
        )
      else
        const ColoredBox(color: AuthBlue.mist),
      if (!_configured || _error != null)
        Center(
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                _error ?? 'Mapbox token is not configured for this build.',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        )
      else if (_loading)
        const Center(child: CircularProgressIndicator(color: AuthBlue.blue)),
    ],
  );
}

extension on TripStopDraft {
  String? get draftPinLabel => latitude == null || longitude == null
      ? null
      : 'Draft pin ${stopCoordinates(latitude!, longitude!)}';
}

class TripStopTile extends StatelessWidget {
  const TripStopTile({
    super.key,
    required this.name,
    required this.index,
    this.coordinates,
    this.moveUp,
    this.moveDown,
    this.remove,
    this.edit,
  });

  final String name;
  final int index;
  final String? coordinates;
  final VoidCallback? moveUp;
  final VoidCallback? moveDown;
  final VoidCallback? remove;
  final VoidCallback? edit;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Text('${index + 1}'),
    title: Text(name),
    subtitle: coordinates == null ? null : Text(coordinates!),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (edit != null)
          IconButton(
            tooltip: 'Edit $name',
            onPressed: edit,
            icon: const Icon(Icons.edit_outlined),
          ),
        IconButton(
          tooltip: 'Move $name up',
          onPressed: moveUp,
          icon: const Icon(Icons.arrow_upward),
        ),
        IconButton(
          tooltip: 'Move $name down',
          onPressed: moveDown,
          icon: const Icon(Icons.arrow_downward),
        ),
        IconButton(
          tooltip: 'Remove $name',
          onPressed: remove,
          icon: const Icon(Icons.remove_circle_outline),
        ),
      ],
    ),
  );
}

class _TripSectionTitle extends StatelessWidget {
  const _TripSectionTitle({required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 43,
        height: 43,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .86),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white),
          boxShadow: const [
            BoxShadow(
              color: Color(0x2010469C),
              blurRadius: 9,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Icon(icon, color: AuthBlue.blue, size: 25),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                color: AuthBlue.navy,
                fontSize: 18,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 5),
            Container(
              width: 42,
              height: 2,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [AuthBlue.gold, Colors.transparent],
                ),
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class _TripFollowingPicker extends StatefulWidget {
  const _TripFollowingPicker({
    required this.people,
    required this.initialSelection,
  });

  final List<FollowPerson> people;
  final Set<String> initialSelection;

  @override
  State<_TripFollowingPicker> createState() => _TripFollowingPickerState();
}

class _TripFollowingPickerState extends State<_TripFollowingPicker> {
  late final Set<String> _selected = {...widget.initialSelection};

  final TextEditingController _search = TextEditingController();

  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<FollowPerson> get _visiblePeople {
    final query = _query.trim().toLowerCase();

    return widget.people.where((person) {
      return person.name.toLowerCase().contains(query);
    }).toList();
  }

  List<FollowPerson> get _selectedPeople =>
      widget.people.where((person) => _selected.contains(person.id)).toList();

  void _toggle(FollowPerson person) {
    setState(() {
      if (_selected.contains(person.id)) {
        _selected.remove(person.id);
      } else {
        _selected.add(person.id);
      }
    });
  }

  String _initials(String name) {
    final words = name.trim().split(RegExp(r'\s+'));

    return words
        .where((word) => word.isNotEmpty)
        .take(2)
        .map((word) => String.fromCharCode(word.runes.first))
        .join()
        .toUpperCase();
  }

  Widget _avatar(
    FollowPerson person, {
    double size = 48,
    bool selected = false,
  }) => AnimatedContainer(
    duration: const Duration(milliseconds: 220),
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFF2F8FF), Color(0xFFC7E0FA)],
      ),
      border: Border.all(
        color: selected ? ImperialDesign.blue : ImperialDesign.sapphire,
        width: selected ? 2 : 1.5,
      ),
      boxShadow: const [
        BoxShadow(
          color: Color(0x1810469C),
          blurRadius: 8,
          offset: Offset(0, 3),
        ),
      ],
    ),
    alignment: Alignment.center,
    child: Text(
      _initials(person.name),
      style: TextStyle(
        color: AuthBlue.blue,
        fontSize: size * .32,
        fontWeight: FontWeight.w900,
      ),
    ),
  );

  Widget _header() => Row(
    children: [
      const SizedBox(width: 40),
      Expanded(
        child: Image.asset(
          'assets/images/branding/wayhunter_logo.png',
          height: 76,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.high,
          semanticLabel: 'WAYHUNTER',
        ),
      ),
      IconButton(
        tooltip: 'Close',
        onPressed: () => Navigator.of(context).pop(),
        icon: const Icon(Icons.close_rounded, color: AuthBlue.navy),
      ),
    ],
  );

  Widget _intro() => RoyalGoldEffect(
    mode: RoyalGoldMode.frame,
    child: DecoratedBox(
      decoration: const BoxDecoration(
        borderRadius: ImperialDesign.cardRadius,
        boxShadow: [
          BoxShadow(
            color: Color(0x2006469C),
            blurRadius: 18,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.white,
        surfaceTintColor: Colors.transparent,
        borderRadius: ImperialDesign.cardRadius,
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: const Color(0xFFEAF3FF),
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(color: ImperialDesign.sapphire),
                    ),
                    child: const Icon(
                      Icons.group_add_outlined,
                      color: ImperialDesign.blue,
                      size: 27,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Add travel buddies',
                          style: TextStyle(
                            color: ImperialDesign.navy,
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        SizedBox(height: 5),
                        Text(
                          'Great journeys are better together.',
                          style: TextStyle(
                            color: Color(0xFF526B88),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _search,
                onChanged: (value) => setState(() => _query = value),
                decoration: InputDecoration(
                  hintText: 'Search people you follow...',
                  hintStyle: const TextStyle(
                    color: Color(0xFF64748B),
                    fontSize: 13,
                  ),
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    color: ImperialDesign.blue,
                  ),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          onPressed: () {
                            _search.clear();
                            setState(() => _query = '');
                          },
                          icon: const Icon(Icons.close_rounded),
                        ),
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 13,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(
                      color: ImperialDesign.sapphire,
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(
                      color: ImperialDesign.blue,
                      width: 2,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _selectedSection() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          const Expanded(
            child: Text(
              'Selected friends',
              style: TextStyle(
                color: AuthBlue.navy,
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: ImperialDesign.cardRadius,
              border: Border.all(color: ImperialDesign.sapphire),
            ),
            child: Text(
              '${_selected.length} selected',
              style: const TextStyle(
                color: AuthBlue.blue,
                fontSize: 11,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 9),
      if (_selectedPeople.isEmpty)
        const Text(
          'Choose friends to join your adventure.',
          style: TextStyle(color: Color(0xFF64748B), fontSize: 12),
        )
      else
        SizedBox(
          height: 83,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _selectedPeople.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final person = _selectedPeople[index];

              return SizedBox(
                width: 67,
                child: Column(
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        _avatar(person, size: 51, selected: true),
                        Positioned(
                          right: -6,
                          top: -4,
                          child: GestureDetector(
                            onTap: () => _toggle(person),
                            child: Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: AuthBlue.navy,
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white),
                              ),
                              child: const Icon(
                                Icons.close,
                                size: 12,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      person.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AuthBlue.navy,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
    ],
  );

  Widget _emptyState() {
    final noFriends = widget.people.isEmpty;
    final animate = ImperialDesign.motionEnabled(context);

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0, end: 1),
          duration: animate ? const Duration(milliseconds: 550) : Duration.zero,
          curve: Curves.easeOutCubic,
          builder: (context, value, child) {
            return Opacity(
              opacity: value,
              child: Transform.translate(
                offset: Offset(0, 12 * (1 - value)),
                child: child,
              ),
            );
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              RoyalGoldEffect(
                mode: RoyalGoldMode.button,
                radius: 48,
                child: Container(
                  width: 96,
                  height: 96,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color(0xFFEAF3FF),
                    boxShadow: [
                      BoxShadow(
                        color: Color(0x2206469C),
                        blurRadius: 18,
                        offset: Offset(0, 5),
                      ),
                    ],
                  ),
                  child: Icon(
                    noFriends
                        ? Icons.group_outlined
                        : Icons.person_search_outlined,
                    color: ImperialDesign.blue,
                    size: 45,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                noFriends
                    ? 'Your adventure starts here'
                    : 'No matching friends',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: ImperialDesign.navy,
                  fontSize: 19,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 10),
              Container(
                width: 42,
                height: 2,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [ImperialDesign.blue, ImperialDesign.gold],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                noFriends
                    ? 'Follow people on WAYHUNTER to invite them on your next trip.'
                    : 'Try searching with a different name.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xFF526B88),
                  fontSize: 13,
                  height: 1.6,
                ),
              ),
              if (noFriends) ...[
                const SizedBox(height: 15),
                const Text(
                  'You can also enjoy this trip on your own.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: ImperialDesign.blue,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _friendTile(FollowPerson person) {
    final selected = _selected.contains(person.id);
    final animate = ImperialDesign.motionEnabled(context);

    return AnimatedContainer(
      duration: animate ? const Duration(milliseconds: 220) : Duration.zero,
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        color: selected ? const Color(0xFFEAF3FF) : Colors.white,
        borderRadius: ImperialDesign.cardRadius,
        border: Border.all(
          color: selected ? ImperialDesign.blue : ImperialDesign.sapphire,
          width: selected ? 1.8 : 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1406469C),
            blurRadius: 9,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: ImperialDesign.cardRadius,
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          shape: const RoundedRectangleBorder(
            borderRadius: ImperialDesign.cardRadius,
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 6,
          ),
          leading: _avatar(person, selected: selected),
          title: Text(
            person.name,
            style: const TextStyle(
              color: ImperialDesign.navy,
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
          subtitle: const Text(
            'Following',
            style: TextStyle(color: Color(0xFF64748B), fontSize: 11),
          ),
          trailing: AnimatedSwitcher(
            duration: animate
                ? const Duration(milliseconds: 180)
                : Duration.zero,
            child: Icon(
              selected
                  ? Icons.check_circle_rounded
                  : Icons.add_circle_outline_rounded,
              key: ValueKey(selected),
              color: selected ? ImperialDesign.blue : ImperialDesign.sapphire,
              size: 27,
            ),
          ),
          onTap: () => _toggle(person),
        ),
      ),
    );
  }

  Widget _continueButton() => SizedBox(
    width: double.infinity,
    child: RoyalGoldButton(
      label: _selected.isEmpty
          ? 'Continue without friends'
          : 'Add ${_selected.length} friends',
      onPressed: () => Navigator.of(context).pop(Set<String>.of(_selected)),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final visiblePeople = _visiblePeople;

    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;

    return FractionallySizedBox(
      heightFactor: 1.0,
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        child: AuthBlueBackground(
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!keyboardOpen) ...[_header(), const SizedBox(height: 8)],
                  _intro(),
                  const SizedBox(height: 15),
                  if (!keyboardOpen) ...[
                    _selectedSection(),
                    const SizedBox(height: 15),
                  ],
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'People you follow',
                          style: TextStyle(
                            color: AuthBlue.navy,
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      Text(
                        '${visiblePeople.length} people',
                        style: const TextStyle(
                          color: AuthBlue.blue,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 9),
                  Expanded(
                    child: AuthGlassCard(
                      padding: const EdgeInsets.all(9),
                      child: visiblePeople.isEmpty
                          ? _emptyState()
                          : ListView.separated(
                              keyboardDismissBehavior:
                                  ScrollViewKeyboardDismissBehavior.onDrag,
                              itemCount: visiblePeople.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 7),
                              itemBuilder: (context, index) =>
                                  _friendTile(visiblePeople[index]),
                            ),
                    ),
                  ),
                  if (!keyboardOpen) ...[
                    const SizedBox(height: 11),
                    const Row(
                      children: [
                        Icon(
                          Icons.info_outline_rounded,
                          color: AuthBlue.blue,
                          size: 18,
                        ),
                        SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            'Invitations are sent after your trip is saved.',
                            style: TextStyle(
                              color: Color(0xFF64748B),
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _continueButton(),
                    if (_selected.isNotEmpty)
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(<String>{}),
                        child: const Text(
                          'Skip for now',
                          style: TextStyle(
                            color: AuthBlue.blue,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PremiumTripNextButton extends StatelessWidget {
  const _PremiumTripNextButton({required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: RoyalGoldButton(
        label: 'Next \u00B7 Build Route',
        onPressed: onPressed,
      ),
    );
  }
}

class _JourneyAiPlanner extends StatefulWidget {
  const _JourneyAiPlanner({
    required this.services,
    required this.request,
    required this.tripName,
    required this.existingStops,
    required this.canShowPrivateData,
  });

  final FoundationServices services;
  final AiTripRequest request;
  final String tripName;
  final List<TripStopDraft> existingStops;
  final bool Function() canShowPrivateData;

  @override
  State<_JourneyAiPlanner> createState() => _JourneyAiPlannerState();
}

class _JourneyAiPlannerState extends State<_JourneyAiPlanner> {
  final _notes = TextEditingController();

  static const _interests = [
    'Nature',
    'Historical places',
    'Adventure',
    'Beaches',
    'Waterfalls',
    'Temples',
    'Food and culture',
    'Wildlife',
    'Relaxation',
    'Photography',
  ];

  final Set<String> _selected = {};

  late String _vehicle;
  late final Object _owner;

  bool _loading = false;
  String? _error;
  AiTripItinerary? _itinerary;

  bool get _sessionCurrent =>
      widget.canShowPrivateData() &&
      identical(_owner, widget.services.session.state) &&
      widget.services.session.accessToken != null &&
      !widget.services.session.currentSessionRejected;

  @override
  void initState() {
    super.initState();

    _owner = widget.services.session.state;

    _vehicle = widget.request.vehicleType.trim();

    if (_vehicle.isEmpty) {
      _vehicle = 'Not specified';
    }
  }

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<void> _generate() async {
    if (_loading || !_sessionCurrent) return;

    FocusScope.of(context).unfocus();

    final original = widget.request;

    final request = AiTripRequest(
      startLocation: original.startLocation,
      destination: original.destination,
      startDate: original.startDate,
      endDate: original.endDate,
      budgetLkr: original.budgetLkr,
      vehicleType: _vehicle,
      headcount: original.headcount,
      preferences: [
        if (original.preferences != null) original.preferences!,
        if (_selected.isNotEmpty) 'Travel interests: ${_selected.join(', ')}',
        if (_notes.text.trim().isNotEmpty)
          'Additional preferences: ${_notes.text.trim()}',
      ].join('\n'),
    );

    setState(() {
      _loading = true;
      _error = null;
      _itinerary = null;
    });

    try {
      final generator = AiTripGenerator(
        HttpAiTripGenerationSource(
          widget.services.api,
          widget.services.session,
        ),
      );

      final result = await generator.generate(request);

      if (!mounted || !_sessionCurrent) return;

      setState(() {
        _itinerary = result;
      });
    } on ApiException catch (error) {
      if (!mounted || !_sessionCurrent) return;

      setState(() {
        _error = switch (error.statusCode) {
          400 => 'Trip details were rejected. Check your preferences.',
          401 => 'Your session has expired. Sign in again.',
          403 => 'AI planning is unavailable for this account.',
          413 => 'Trip details are too long. Reduce your preferences.',
          429 => 'Daily AI usage limit reached.',
          502 => 'Gemini could not return a usable itinerary. Try again.',
          503 => 'AI provider unavailable. Check backend configuration.',
          504 => 'Gemini request timed out. Please retry.',
          _ =>
            error.kind == ApiError.timeout
                ? 'AI request timed out. Please retry.'
                : 'Could not generate your trip. Check your connection.',
        };
      });
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Widget _card(Widget child) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        borderRadius: ImperialDesign.cardRadius,
        boxShadow: [
          BoxShadow(
            color: Color(0x2006469C),
            blurRadius: 18,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: RoyalGoldEffect(
        mode: RoyalGoldMode.frame,
        child: Material(
          color: Colors.white,
          surfaceTintColor: Colors.transparent,
          borderRadius: ImperialDesign.cardRadius,
          clipBehavior: Clip.antiAlias,
          child: Padding(padding: const EdgeInsets.all(18), child: child),
        ),
      ),
    );
  }

  Widget _heading(String title) {
    return Row(
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: const Color(0xFFFFF3D4),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: ImperialDesign.sapphire.withValues(alpha: 0.35),
            ),
          ),
          child: const Icon(
            Icons.auto_awesome_rounded,
            color: ImperialDesign.darkGold,
            size: 24,
          ),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              color: ImperialDesign.navy,
              fontSize: 22,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
      ],
    );
  }

  Widget _primary(String title, VoidCallback? action, IconData icon) {
    final button = SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        onPressed: action,
        icon: Icon(
          icon,
          color: action == null
              ? const Color(0xFF64748B)
              : ImperialDesign.lightGold,
        ),
        label: Text(title),
        style: FilledButton.styleFrom(
          backgroundColor: ImperialDesign.deepBlue,
          foregroundColor: Colors.white,
          disabledBackgroundColor: const Color(0xFFDCE5F0),
          disabledForegroundColor: const Color(0xFF64748B),
          minimumSize: const Size.fromHeight(56),
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          side: BorderSide.none,
        ),
      ),
    );

    if (action == null) return button;

    return RoyalGoldEffect(
      mode: RoyalGoldMode.button,
      radius: 14,
      child: button,
    );
  }

  Widget _premiumTripSummary() {
    final request = widget.request;

    final firstDate = DateTime.utc(
      request.startDate.year,
      request.startDate.month,
      request.startDate.day,
    );

    final lastDate = DateTime.utc(
      request.endDate.year,
      request.endDate.month,
      request.endDate.day,
    );

    final days = lastDate.difference(firstDate).inDays + 1;

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: !ImperialDesign.motionEnabled(context)
          ? Duration.zero
          : const Duration(milliseconds: 450),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) {
        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, 12 * (1 - value)),
            child: child,
          ),
        );
      },
      child: _card(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE5F1FF),
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: const Icon(
                    Icons.luggage_rounded,
                    color: AuthBlue.blue,
                    size: 28,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'YOUR ADVENTURE',
                        style: TextStyle(
                          color: Color(0xFF64748B),
                          fontSize: 11,
                          letterSpacing: 1.2,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        widget.tripName,
                        style: const TextStyle(
                          color: AuthBlue.navy,
                          fontSize: 25,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.check_circle_rounded,
                  color: Color(0xFF16865C),
                  size: 25,
                ),
              ],
            ),

            const SizedBox(height: 14),
            const Divider(color: Color(0xFFDFEAF6)),
            const SizedBox(height: 10),

            Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: const Color(0xFFF4F9FF),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: ImperialDesign.sapphire),
              ),
              child: Column(
                children: [
                  _premiumEndpoint(request.startLocation, true),

                  Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 17),
                      child: Column(
                        children: [
                          for (var i = 0; i < 4; i++)
                            Container(
                              width: 3,
                              height: 4,
                              margin: const EdgeInsets.symmetric(vertical: 2),
                              decoration: BoxDecoration(
                                color: AuthBlue.gold,
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),

                  _premiumEndpoint(request.destination, false),
                ],
              ),
            ),

            const SizedBox(height: 12),

            Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: const Color(0xFFF4F9FF),
                borderRadius: BorderRadius.circular(17),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.calendar_month_outlined,
                    color: AuthBlue.blue,
                    size: 29,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Travel dates',
                          style: TextStyle(
                            color: Color(0xFF64748B),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          '${tripDate(request.startDate)}\n'
                          '${tripDate(request.endDate)}',
                          style: const TextStyle(
                            color: AuthBlue.navy,
                            fontSize: 16,
                            height: 1.4,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(color: ImperialDesign.sapphire),
                    ),
                    child: Text(
                      '$days Days',
                      style: const TextStyle(
                        color: AuthBlue.blue,
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _premiumSummaryTile(
                    icon: Icons.account_balance_wallet_outlined,
                    label: 'Trip budget',
                    value: _formatAiMoney(request.budgetLkr),
                    unit: 'LKR',
                    gold: false,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _premiumSummaryTile(
                    icon: Icons.groups_outlined,
                    label: 'Travellers',
                    value: request.headcount.toString().padLeft(2, '0'),
                    unit: 'People',
                    gold: true,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 15),

            const Row(
              children: [
                Icon(
                  Icons.verified_rounded,
                  color: Color(0xFF16865C),
                  size: 19,
                ),
                SizedBox(width: 7),
                Expanded(
                  child: Text(
                    'Trip details automatically imported',
                    style: TextStyle(
                      color: Color(0xFF16865C),
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _formatAiMoney(num amount) {
    final parts = amount.toString().split('.');

    final whole = parts.first.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );

    if (parts.length < 2 || parts[1] == '0') {
      return whole;
    }

    return '$whole.${parts[1]}';
  }

  Widget _premiumEndpoint(String raw, bool start) {
    return _JourneyLocationName(
      key: ValueKey('ai-endpoint-$start-$raw'),
      raw: raw,
      start: start,
    );
  }

  Widget _premiumSummaryTile({
    required IconData icon,
    required String label,
    required String value,
    required String unit,
    required bool gold,
  }) {
    final accent = gold ? ImperialDesign.darkGold : ImperialDesign.blue;

    return Container(
      constraints: const BoxConstraints(minHeight: 144),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: ImperialDesign.cardRadius,
        border: Border.all(color: ImperialDesign.sapphire, width: 1.1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1406469C),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 37,
            height: 37,
            decoration: BoxDecoration(
              color: gold ? const Color(0xFFFFF3D4) : const Color(0xFFEAF3FF),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, color: accent, size: 23),
          ),
          const SizedBox(height: 10),
          Text(
            label,
            style: const TextStyle(
              color: Color(0xFF526B88),
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: const TextStyle(
                color: ImperialDesign.navy,
                fontSize: 25,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            unit,
            style: TextStyle(
              color: accent,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _premiumAiActionCard() {
    return _imperialResultCard(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              RoyalGoldEffect(
                mode: RoyalGoldMode.logo,
                child: Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF3D4),
                    borderRadius: BorderRadius.circular(15),
                    border: Border.all(color: ImperialDesign.sapphire),
                  ),
                  child: const Icon(
                    Icons.auto_awesome_rounded,
                    color: ImperialDesign.darkGold,
                    size: 32,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Your AI plan is ready!',
                      style: TextStyle(
                        color: ImperialDesign.navy,
                        fontSize: 21,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    SizedBox(height: 7),
                    Text(
                      'Successfully generated',
                      style: TextStyle(
                        color: Color(0xFF16865C),
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 18),
          const Divider(color: Color(0xFFDCE9F7), height: 1),
          const SizedBox(height: 17),

          const Text(
            'Ready for your next adventure?',
            style: TextStyle(
              color: ImperialDesign.navy,
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),

          const SizedBox(height: 15),

          _imperialAiActionStep(
            1,
            Icons.location_on_outlined,
            'Review recommended places',
          ),

          _imperialAiActionStep(
            2,
            Icons.map_outlined,
            'Confirm locations on Mapbox',
          ),

          _imperialAiActionStep(
            3,
            Icons.route_rounded,
            'Build your adventure route',
          ),

          const SizedBox(height: 10),

          Container(
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: const Color(0xFFEDF5FF),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: const Color(0xFFD0E4F8)),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  color: ImperialDesign.blue,
                  size: 20,
                ),
                SizedBox(width: 9),
                Expanded(
                  child: Text(
                    'Only the locations you confirm '
                    'will be included in your journey.',
                    style: TextStyle(
                      color: Color(0xFF526B88),
                      fontSize: 12,
                      height: 1.6,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          RoyalGoldButton(
            label: 'Apply AI Route',
            onPressed: _reviewAiLocations,
          ),

          const SizedBox(height: 12),

          OutlinedButton.icon(
            onPressed: () {
              setState(() {
                _itinerary = null;
                _error = null;
              });
            },
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Change preferences'),
            style: OutlinedButton.styleFrom(
              foregroundColor: ImperialDesign.blue,
              backgroundColor: const Color(0xFFEAF3FF),
              minimumSize: const Size.fromHeight(52),
              textStyle: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
              side: const BorderSide(
                color: ImperialDesign.sapphire,
                width: 1.1,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),

          const SizedBox(height: 8),

          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text(
              'Back to manual planning',
              style: TextStyle(
                color: ImperialDesign.blue,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _imperialAiActionStep(int number, IconData icon, String label) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: const Color(0xFFF4F9FF),
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: const Color(0xFFDCE9F7)),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: const Color(0xFFE2EEFF),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: ImperialDesign.blue, size: 23),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  color: ImperialDesign.navy,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '0$number',
              style: const TextStyle(
                color: ImperialDesign.darkGold,
                fontSize: 13,
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ),
      ),
    );
  }

  IconData _imperialInterestIcon(String interest) {
    return switch (interest) {
      'Nature' => Icons.forest_outlined,
      'Historical places' => Icons.account_balance_outlined,
      'Adventure' => Icons.landscape_outlined,
      'Beaches' => Icons.beach_access_outlined,
      'Waterfalls' => Icons.water_drop_outlined,
      'Temples' => Icons.temple_buddhist_outlined,
      'Food and culture' => Icons.restaurant_outlined,
      'Wildlife' => Icons.pets_outlined,
      'Relaxation' => Icons.self_improvement_rounded,
      'Photography' => Icons.photo_camera_outlined,
      _ => Icons.explore_outlined,
    };
  }

  List<Widget> _preferences() {
    return [
      _premiumTripSummary(),

      const SizedBox(height: 14),

      _card(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _heading('Travel preferences'),
            const SizedBox(height: 13),

            const Text(
              'What would you like to explore?',
              style: TextStyle(
                color: AuthBlue.navy,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),

            const SizedBox(height: 10),

            Wrap(
              spacing: 9,
              runSpacing: 10,
              children: [
                for (final interest in _interests)
                  FilterChip(
                    avatar: Icon(
                      _selected.contains(interest)
                          ? Icons.check_rounded
                          : _imperialInterestIcon(interest),
                      color: _selected.contains(interest)
                          ? ImperialDesign.lightGold
                          : ImperialDesign.blue,
                      size: 17,
                    ),
                    showCheckmark: false,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 9,
                    ),
                    label: Text(interest),
                    selected: _selected.contains(interest),
                    selectedColor: ImperialDesign.blue,
                    backgroundColor: const Color(0xFFF4F9FF),
                    disabledColor: const Color(0xFFE5EDF6),
                    labelStyle: TextStyle(
                      color: _selected.contains(interest)
                          ? Colors.white
                          : ImperialDesign.navy,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    side: BorderSide(
                      color: _selected.contains(interest)
                          ? ImperialDesign.blue
                          : ImperialDesign.sapphire,
                    ),
                    onSelected: _loading
                        ? null
                        : (selected) {
                            setState(() {
                              if (selected) {
                                _selected.add(interest);
                              } else {
                                _selected.remove(interest);
                              }
                            });
                          },
                  ),
              ],
            ),

            const SizedBox(height: 18),

            Text(
              '${_selected.length} interests selected',
              style: const TextStyle(
                color: ImperialDesign.blue,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _notes,
              style: const TextStyle(fontSize: 17, color: AuthBlue.navy),
              enabled: !_loading,
              maxLines: 4,
              maxLength: 300,
              decoration: InputDecoration(
                labelText: 'Additional preferences',
                hintText: 'Example: scenic places, food stops and waterfalls',
                filled: true,
                fillColor: Colors.white,
                alignLabelWithHint: true,
                contentPadding: const EdgeInsets.all(15),
                labelStyle: const TextStyle(
                  color: Color(0xFF526B88),
                  fontSize: 13,
                ),
                floatingLabelStyle: const TextStyle(
                  color: ImperialDesign.blue,
                  fontWeight: FontWeight.w800,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: ImperialDesign.sapphire),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(
                    color: ImperialDesign.blue,
                    width: 2,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),

      const SizedBox(height: 15),

      if (_error != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(
            _error!,
            style: const TextStyle(
              color: Color(0xFFB42335),
              fontWeight: FontWeight.w700,
            ),
          ),
        ),

      if (_loading)
        _card(
          const Column(
            children: [
              ImperialLoadingIndicator(size: 44),
              SizedBox(height: 15),
              Text(
                'Gemini is planning your adventure...',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AuthBlue.navy,
                  fontWeight: FontWeight.w800,
                ),
              ),
              SizedBox(height: 8),
              Text(
                'Finding places, travel times and estimated costs.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        )
      else
        _primary(
          'Generate AI Trip Plan',
          _generate,
          Icons.auto_awesome_rounded,
        ),
    ];
  }

  Future<void> _reviewAiLocations() async {
    final itinerary = _itinerary;

    if (itinerary == null || !_sessionCurrent || _loading) {
      return;
    }

    final names = <String>[];
    final seen = <String>{};

    for (final day in itinerary.days) {
      for (final stop in day.stops) {
        final name = stop.placeName.trim();

        if (TripStopDraft.isValidName(name) && seen.add(name.toLowerCase())) {
          names.add(name);
        }
      }
    }

    final selected = await Navigator.of(context).push<List<TripStopDraft>>(
      MaterialPageRoute<List<TripStopDraft>>(
        builder: (_) => _AiRouteLocationReview(
          names: names,
          existingStops: widget.existingStops,
          sessionCurrent: () => mounted && _sessionCurrent,
        ),
      ),
    );

    if (!mounted || !_sessionCurrent || selected == null || selected.isEmpty) {
      return;
    }

    Navigator.of(context).pop(selected);
  }

  Widget _imperialResultCard(Widget child) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        borderRadius: ImperialDesign.cardRadius,
        boxShadow: [
          BoxShadow(
            color: Color(0x2006469C),
            blurRadius: 17,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: RoyalGoldEffect(
        mode: RoyalGoldMode.frame,
        child: Material(
          color: Colors.white,
          surfaceTintColor: Colors.transparent,
          borderRadius: ImperialDesign.cardRadius,
          clipBehavior: Clip.antiAlias,
          child: Padding(padding: const EdgeInsets.all(17), child: child),
        ),
      ),
    );
  }

  Widget _imperialResultReveal(Widget child, {int order = 0}) {
    final animate = ImperialDesign.motionEnabled(context);

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: animate
          ? Duration(milliseconds: 350 + (order > 6 ? 6 : order) * 70)
          : Duration.zero,
      curve: Curves.easeOutCubic,
      child: child,
      builder: (context, value, child) {
        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, 15 * (1 - value)),
            child: child,
          ),
        );
      },
    );
  }

  String _imperialResultMoney(num amount) {
    final parts = amount.toStringAsFixed(2).split('.');
    final integer = parts.first;
    final negative = integer.startsWith('-');
    final digits = negative ? integer.substring(1) : integer;

    final buffer = StringBuffer();

    if (negative) buffer.write('-');

    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) {
        buffer.write(',');
      }
      buffer.write(digits[i]);
    }

    if (parts.last != '00') {
      buffer.write('.${parts.last}');
    }

    return buffer.toString();
  }

  Widget _imperialSummaryAmount(String label, num amount, IconData icon) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, color: ImperialDesign.lightGold, size: 18),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  color: Color(0xFFD5E8FF),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 9),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            _imperialResultMoney(amount),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 27,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'LKR',
          style: TextStyle(
            color: ImperialDesign.lightGold,
            fontSize: 11,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.2,
          ),
        ),
      ],
    );
  }

  Widget _imperialAiSummary(AiTripItinerary itinerary) {
    final budget = widget.request.budgetLkr;
    final total = itinerary.estimatedTotalCostLkr;
    final withinBudget = total <= budget;

    return _imperialResultReveal(
      RoyalGoldEffect(
        mode: RoyalGoldMode.frame,
        child: Container(
          padding: const EdgeInsets.all(19),
          decoration: const BoxDecoration(
            borderRadius: ImperialDesign.cardRadius,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF071B46), Color(0xFF06469C), Color(0xFF146BC0)],
            ),
            boxShadow: [
              BoxShadow(
                color: Color(0x3506469C),
                blurRadius: 22,
                offset: Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Row(
                children: [
                  Icon(
                    Icons.auto_awesome_rounded,
                    color: ImperialDesign.lightGold,
                    size: 23,
                  ),
                  SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      'YOUR AI ADVENTURE',
                      style: TextStyle(
                        color: ImperialDesign.lightGold,
                        fontSize: 12,
                        letterSpacing: 1.4,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 15),
              Text(
                widget.tripName,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 29,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(color: Colors.white24),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.calendar_month_outlined,
                        color: ImperialDesign.lightGold,
                        size: 17,
                      ),
                      const SizedBox(width: 7),
                      Text(
                        '${itinerary.days.length} day itinerary',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              const Divider(color: Colors.white24),
              const SizedBox(height: 13),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _imperialSummaryAmount(
                      'AI estimated total',
                      total,
                      Icons.account_balance_wallet_outlined,
                    ),
                  ),
                  Container(width: 1, height: 78, color: Colors.white24),
                  const SizedBox(width: 13),
                  Expanded(
                    child: _imperialSummaryAmount(
                      'Your budget',
                      budget,
                      Icons.savings_outlined,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: withinBudget
                      ? const Color(0xFFE7F6ED)
                      : const Color(0xFFFFEBEB),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(
                      withinBudget
                          ? Icons.check_circle_rounded
                          : Icons.warning_amber_rounded,
                      color: withinBudget
                          ? const Color(0xFF16865C)
                          : const Color(0xFFB42335),
                      size: 21,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        withinBudget
                            ? 'Estimated within your budget'
                            : 'Estimated cost exceeds your budget',
                        style: TextStyle(
                          color: withinBudget
                              ? const Color(0xFF16865C)
                              : const Color(0xFFB42335),
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 13),
              const Text(
                'AI costs and arrival times are estimates. '
                'Review them before travelling.',
                style: TextStyle(
                  color: Color(0xFFD5E8FF),
                  fontSize: 11,
                  height: 1.6,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _imperialItineraryStop({
    required int index,
    required String name,
    required num cost,
    required bool last,
    String? arrival,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 35,
              child: Column(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFFEAF3FF),
                      border: Border.all(color: ImperialDesign.sapphire),
                    ),
                    child: Text(
                      '${index + 1}',
                      style: const TextStyle(
                        color: ImperialDesign.blue,
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  if (!last)
                    Expanded(
                      child: Container(
                        width: 1.5,
                        margin: const EdgeInsets.symmetric(vertical: 5),
                        color: const Color(0xFFB8D5F3),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: const Color(0xFFF4F9FF),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: const Color(0xFFD5E6F8)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'STOP ${index + 1}',
                      style: const TextStyle(
                        color: ImperialDesign.blue,
                        fontSize: 10,
                        letterSpacing: 1.2,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      name,
                      style: const TextStyle(
                        color: ImperialDesign.navy,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        height: 1.3,
                      ),
                    ),
                    if (arrival != null && arrival.isNotEmpty) ...[
                      const SizedBox(height: 9),
                      Row(
                        children: [
                          const Icon(
                            Icons.schedule_rounded,
                            color: ImperialDesign.blue,
                            size: 15,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Arrival: $arrival',
                              style: const TextStyle(
                                color: Color(0xFF526B88),
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        const Icon(
                          Icons.payments_outlined,
                          color: ImperialDesign.darkGold,
                          size: 17,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Estimated LKR '
                            '${_imperialResultMoney(cost)}',
                            style: const TextStyle(
                              color: ImperialDesign.navy,
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _review(AiTripItinerary itinerary) {
    return [
      _imperialAiSummary(itinerary),

      const SizedBox(height: 20),

      const Row(
        children: [
          Icon(Icons.route_rounded, color: ImperialDesign.blue, size: 24),
          SizedBox(width: 9),
          Expanded(
            child: Text(
              'Your daily itinerary',
              style: TextStyle(
                color: ImperialDesign.navy,
                fontSize: 21,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),

      const SizedBox(height: 13),

      for (var i = 0; i < itinerary.days.length; i++) ...[
        _imperialResultReveal(
          _imperialResultCard(
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 61,
                      height: 61,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFF146BC0), Color(0xFF081B40)],
                        ),
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(color: ImperialDesign.sapphire),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Text(
                            'DAY',
                            style: TextStyle(
                              color: ImperialDesign.lightGold,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1,
                            ),
                          ),
                          Text(
                            '${i + 1}'.padLeft(2, '0'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 25,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 13),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            MaterialLocalizations.of(
                              context,
                            ).formatMediumDate(itinerary.days[i].date),
                            style: const TextStyle(
                              color: ImperialDesign.navy,
                              fontSize: 19,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            '${itinerary.days[i].stops.length}'
                            ' recommended places',
                            style: const TextStyle(
                              color: Color(0xFF526B88),
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 15),
                const Divider(color: Color(0xFFDCE9F7), height: 1),
                const SizedBox(height: 17),
                if (itinerary.days[i].stops.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text(
                      'No recommended places for this day.',
                      style: TextStyle(color: Color(0xFF64748B), fontSize: 13),
                    ),
                  ),
                for (var j = 0; j < itinerary.days[i].stops.length; j++)
                  _imperialItineraryStop(
                    index: j,
                    name: itinerary.days[i].stops[j].placeName,
                    cost: itinerary.days[i].stops[j].estimatedCostLkr,
                    arrival: itinerary.days[i].stops[j].arrivalTime?.toString(),
                    last: j == itinerary.days[i].stops.length - 1,
                  ),
              ],
            ),
          ),
          order: i + 1,
        ),
        const SizedBox(height: 14),
      ],

      _imperialResultReveal(
        _premiumAiActionCard(),
        order: itinerary.days.length + 1,
      ),

      const SizedBox(height: 12),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.services.session,
      builder: (context, _) {
        return Scaffold(
          backgroundColor: const Color(0xFFF0F7FF),
          body: AuthBlueBackground(
            child: SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(10),
                    child: Row(
                      children: [
                        IconButton(
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(
                            Icons.arrow_back_rounded,
                            color: AuthBlue.blue,
                          ),
                        ),
                        Expanded(
                          child: Column(
                            children: [
                              Image.asset(
                                'assets/images/branding/wayhunter_logo.png',
                                height: 100,
                                fit: BoxFit.contain,
                                filterQuality: FilterQuality.high,
                              ),
                              const Text(
                                'AI Trip Planner',
                                style: TextStyle(
                                  color: AuthBlue.navy,
                                  fontSize: 29,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 48),
                      ],
                    ),
                  ),

                  Expanded(
                    child: !_sessionCurrent
                        ? const Center(
                            child: Text('Sign in again to use AI planning.'),
                          )
                        : ListView(
                            key: ValueKey(_itinerary != null),
                            padding: const EdgeInsets.fromLTRB(14, 8, 14, 26),
                            children: _itinerary == null
                                ? _preferences()
                                : _review(_itinerary!),
                          ),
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

class _AiRouteLocationReview extends StatefulWidget {
  const _AiRouteLocationReview({
    required this.names,
    required this.existingStops,
    required this.sessionCurrent,
  });

  final List<String> names;
  final List<TripStopDraft> existingStops;
  final bool Function() sessionCurrent;

  @override
  State<_AiRouteLocationReview> createState() => _AiRouteLocationReviewState();
}

class _AiRouteLocationReviewState extends State<_AiRouteLocationReview> {
  final Map<String, TripStopDraft> _confirmed = {};

  bool _opening = false;

  int get _capacity {
    final remaining = 25 - widget.existingStops.length;
    return remaining < 0 ? 0 : remaining;
  }

  bool _alreadyAdded(String name) {
    return widget.existingStops.any(
      (point) => point.name.trim().toLowerCase() == name.trim().toLowerCase(),
    );
  }

  Future<void> _pick(String name) async {
    if (_opening || !widget.sessionCurrent()) return;

    if (!_confirmed.containsKey(name) && _confirmed.length >= _capacity) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Maximum route preview locations reached.'),
        ),
      );
      return;
    }

    setState(() => _opening = true);

    try {
      final selected = await Navigator.of(context).push<TripStopDraft>(
        MaterialPageRoute<TripStopDraft>(
          builder: (_) => _AiMapStopPicker(
            name: name,
            initial: _confirmed[name],
            sessionCurrent: widget.sessionCurrent,
          ),
        ),
      );

      if (!mounted || selected == null || !widget.sessionCurrent()) {
        return;
      }

      setState(() {
        _confirmed[name] = selected;
      });
    } finally {
      if (mounted) {
        setState(() => _opening = false);
      }
    }
  }

  Future<void> _apply() async {
    if (_confirmed.isEmpty || !widget.sessionCurrent()) {
      return;
    }

    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        title: const Text(
          'Apply AI Route?',
          style: TextStyle(color: AuthBlue.navy, fontWeight: FontWeight.w900),
        ),
        content: Text(
          'Add ${_confirmed.length} confirmed locations '
          'to your current journey? '
          'Unconfirmed suggestions will not be added.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          _TravellerImperialButton(
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AuthBlue.blue,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Apply route'),
            ),
          ),
        ],
      ),
    );

    if (!mounted || accepted != true || !widget.sessionCurrent()) {
      return;
    }

    Navigator.of(
      context,
    ).pop([for (final name in widget.names) ?_confirmed[name]]);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF1F8FF),
      body: AuthBlueBackground(
        child: SafeArea(
          child: Column(
            children: [
              Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(
                      Icons.arrow_back_rounded,
                      color: AuthBlue.blue,
                    ),
                  ),
                  Expanded(
                    child: Column(
                      children: [
                        Image.asset(
                          'assets/images/branding/wayhunter_logo.png',
                          height: 95,
                          fit: BoxFit.contain,
                          filterQuality: FilterQuality.high,
                        ),
                        const Text(
                          'Review AI Route',
                          style: TextStyle(
                            color: AuthBlue.navy,
                            fontSize: 25,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 48),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(14),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: ImperialDesign.cardRadius,
                        border: Border.all(color: ImperialDesign.sapphire),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${_confirmed.length} confirmed locations',
                            style: const TextStyle(
                              color: AuthBlue.blue,
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Find suggested places automatically on Mapbox. Only '
                            'the locations you confirm will be added.',
                            style: TextStyle(
                              color: AuthBlue.navy,
                              fontSize: 15,
                              height: 1.5,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Available new stops: $_capacity',
                            style: const TextStyle(
                              color: Color(0xFF64748B),
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 15),
                    for (var i = 0; i < widget.names.length; i++)
                      _locationCard(widget.names[i], i),
                  ],
                ),
              ),
              Container(
                color: Colors.white,
                padding: const EdgeInsets.all(14),
                child: SizedBox(
                  width: double.infinity,
                  child: _TravellerImperialButton(
                    child: FilledButton.icon(
                      onPressed: _confirmed.isEmpty || _opening ? null : _apply,
                      icon: const Icon(Icons.route_rounded),
                      label: Text('Apply ${_confirmed.length} AI Locations'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AuthBlue.blue,
                        foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(58),
                        textStyle: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(17),
                          side: const BorderSide(
                            color: ImperialDesign.sapphire,
                            width: 1.5,
                          ),
                        ),
                      ),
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

  Widget _locationCard(String name, int index) {
    final confirmed = _confirmed[name];
    final existing = _alreadyAdded(name);
    final ready = confirmed != null || existing;

    final color = ready ? const Color(0xFF16865C) : AuthBlue.blue;

    return Container(
      margin: const EdgeInsets.only(bottom: 11),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: ImperialDesign.cardRadius,
        border: Border.all(
          color: ready ? const Color(0xFF92D1BA) : const Color(0xFFC9DDF2),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 39,
            height: 39,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withValues(alpha: .10),
            ),
            child: Center(
              child: ready
                  ? Icon(Icons.check_rounded, color: color)
                  : Text(
                      '${index + 1}',
                      style: TextStyle(
                        color: color,
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: const TextStyle(
                    color: AuthBlue.navy,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  existing
                      ? 'Already in your journey'
                      : confirmed == null
                      ? 'Tap to find location automatically'
                      : 'Map location confirmed',
                  style: TextStyle(
                    color: color,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (confirmed != null)
                  Text(
                    '${confirmed.latitude!.toStringAsFixed(5)}, '
                    '${confirmed.longitude!.toStringAsFixed(5)}',
                    style: const TextStyle(
                      color: Color(0xFF64748B),
                      fontSize: 12,
                    ),
                  ),
                if (!existing)
                  TextButton.icon(
                    onPressed: _opening ? null : () => _pick(name),
                    icon: const Icon(Icons.map_outlined, size: 19),
                    label: Text(
                      confirmed == null ? 'Find on map' : 'Change location',
                    ),
                    style: TextButton.styleFrom(foregroundColor: AuthBlue.blue),
                  ),
              ],
            ),
          ),
          if (confirmed != null)
            IconButton(
              tooltip: 'Remove confirmation',
              onPressed: () {
                setState(() => _confirmed.remove(name));
              },
              icon: const Icon(Icons.close_rounded, color: Color(0xFFC74646)),
            ),
        ],
      ),
    );
  }
}

class _AiMapStopPicker extends StatefulWidget {
  const _AiMapStopPicker({
    required this.name,
    required this.sessionCurrent,
    this.initial,
  });

  final String name;
  final TripStopDraft? initial;
  final bool Function() sessionCurrent;

  @override
  State<_AiMapStopPicker> createState() => _AiMapStopPickerState();
}

class _AiMapStopPickerState extends State<_AiMapStopPicker> {
  late TripStopDraft? _selected = widget.initial;

  late final TextEditingController _searchController;

  TripStopDraft? _suggestedArea;

  HttpClient? _client;

  bool _searching = false;

  int _revision = 0;

  String? _areaName;

  String _message = 'Finding your location...';

  bool get _current => mounted && widget.sessionCurrent();

  @override
  void initState() {
    super.initState();

    _searchController = TextEditingController(
      text: widget.name.replaceAll(RegExp(r'\([^)]*\)'), '').trim(),
    );

    if (_selected == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_current) {
          _findLocation();
        }
      });
    } else {
      _message = 'Previously confirmed location.';
    }
  }

  Future<List<Map<String, dynamic>>> _search(
    String query,
    HttpClient client,
  ) async {
    const token = String.fromEnvironment('WAYHUNTER_MAPBOX_PUBLIC_TOKEN');

    if (!token.startsWith('pk.')) {
      throw StateError('Mapbox token unavailable.');
    }

    final uri = Uri.https('api.mapbox.com', '/search/geocode/v6/forward', {
      'q': query,
      'country': 'lk',
      'language': 'en',
      'autocomplete': 'false',
      'limit': '5',
      'permanent': 'false',
      'access_token': token,
    });

    final request = await client
        .getUrl(uri)
        .timeout(const Duration(seconds: 10));

    request.followRedirects = false;

    final response = await request.close().timeout(const Duration(seconds: 10));

    if (response.statusCode != 200) {
      throw StateError('Search unavailable.');
    }

    final body = await response
        .transform(utf8.decoder)
        .join()
        .timeout(const Duration(seconds: 10));

    final data = jsonDecode(body);

    if (data is! Map<String, dynamic>) {
      return [];
    }

    final features = data['features'];

    if (features is! List) {
      return [];
    }

    return features.whereType<Map<String, dynamic>>().toList();
  }

  String _normalize(String value) {
    return value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9 ]'), '').trim();
  }

  Future<void> _findLocation() async {
    if (!_current || _searching) return;

    final query = _searchController.text.trim();

    if (query.isEmpty || query.length > 256) return;

    FocusScope.of(context).unfocus();

    final revision = ++_revision;

    _client?.close(force: true);

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);

    _client = client;

    setState(() {
      _searching = true;
      _message = 'Searching location on Mapbox...';
    });

    try {
      var results = await _search(query, client);

      if (!_current || revision != _revision) {
        return;
      }

      final words = query.split(RegExp(r'\s+'));

      if (results.isEmpty && words.length > 1) {
        results = await _search(words.first, client);
      }

      if (!_current || revision != _revision) {
        return;
      }

      TripStopDraft? candidate;
      String? matchedName;
      bool nameMatches = false;

      for (final feature in results) {
        final geometry = feature['geometry'];
        final properties = feature['properties'];

        if (geometry is! Map || properties is! Map) {
          continue;
        }

        final coordinates = geometry['coordinates'];

        if (coordinates is! List ||
            coordinates.length < 2 ||
            coordinates[0] is! num ||
            coordinates[1] is! num) {
          continue;
        }

        final longitude = (coordinates[0] as num).toDouble();

        final latitude = (coordinates[1] as num).toDouble();

        if (!latitude.isFinite ||
            !longitude.isFinite ||
            latitude.abs() > 90 ||
            longitude.abs() > 180) {
          continue;
        }

        final name = properties['name'];

        if (name is! String || name.trim().isEmpty) {
          continue;
        }

        final matches = _normalize(name) == _normalize(query);

        if (candidate == null || matches) {
          candidate = TripStopDraft(
            name,
            latitude: latitude,
            longitude: longitude,
          );

          matchedName = name;
          nameMatches = matches;
        }

        if (matches) break;
      }

      setState(() {
        if (candidate == null) {
          _message =
              'Location not found. Search a nearby town or choose manually.';
          return;
        }

        _suggestedArea = candidate;
        _areaName = matchedName;
        _selected = null;

        _message = nameMatches
            ? 'Matching area found. Tap the correct location on the map.'
            : 'Nearby area found. Check and tap the actual attraction.';
      });
    } catch (_) {
      if (_current && revision == _revision) {
        setState(() {
          _message = 'Search unavailable. Choose the location manually.';
        });
      }
    } finally {
      client.close(force: true);

      if (mounted && revision == _revision) {
        _client = null;

        setState(() {
          _searching = false;
        });
      }
    }
  }

  void _selectPoint(double latitude, double longitude) {
    if (!_current ||
        _searching ||
        !latitude.isFinite ||
        !longitude.isFinite ||
        latitude.abs() > 90 ||
        longitude.abs() > 180) {
      return;
    }

    setState(() {
      _selected = TripStopDraft(
        widget.name,
        latitude: latitude,
        longitude: longitude,
      );

      _message = 'Location selected. Confirm if the pin is correct.';
    });
  }

  @override
  void dispose() {
    _revision++;
    _client?.close(force: true);
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final point = _selected;

    final mapPoint = point ?? _suggestedArea;

    if (!widget.sessionCurrent()) {
      return Scaffold(
        appBar: AppBar(title: const Text('Confirm AI location')),
        body: const Center(child: Text('Sign in again to continue.')),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF1F8FF),
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: AuthBlue.navy,
        title: const Text(
          'Confirm AI location',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Container(
              margin: const EdgeInsets.all(12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: ImperialDesign.cardRadius,
                border: Border.all(color: ImperialDesign.sapphire),
              ),
              child: Column(
                children: [
                  const Icon(
                    Icons.location_on_rounded,
                    color: AuthBlue.gold,
                    size: 30,
                  ),
                  const SizedBox(height: 5),
                  Text(
                    widget.name,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AuthBlue.navy,
                      fontSize: 19,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _searchController,
                    enabled: !_searching,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _findLocation(),
                    decoration: InputDecoration(
                      hintText: 'Search place or nearby town',
                      prefixIcon: const Icon(
                        Icons.search_rounded,
                        color: AuthBlue.blue,
                      ),
                      suffixIcon: IconButton(
                        tooltip: 'Find location',
                        onPressed: _searching ? null : _findLocation,
                        icon: const Icon(
                          Icons.arrow_forward_rounded,
                          color: AuthBlue.blue,
                        ),
                      ),
                      filled: true,
                      fillColor: const Color(0xFFF1F8FF),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                  if (_searching) ...[
                    const SizedBox(height: 9),
                    const LinearProgressIndicator(color: AuthBlue.gold),
                  ],
                  if (_areaName != null) ...[
                    const SizedBox(height: 9),
                    Text(
                      'Map reference: $_areaName',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AuthBlue.blue,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ],
              ),
            ),

            Expanded(
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(23),
                ),
                child: _TripRouteMap(
                  stops: [?mapPoint],
                  preview: null,
                  onMapTap: _selectPoint,
                ),
              ),
            ),

            Container(
              padding: const EdgeInsets.all(14),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        point != null
                            ? Icons.check_circle_rounded
                            : Icons.info_outline_rounded,
                        color: point != null
                            ? const Color(0xFF16865C)
                            : AuthBlue.blue,
                        size: 25,
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          _message,
                          style: const TextStyle(
                            color: AuthBlue.navy,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _TravellerImperialButton(
                    child: FilledButton.icon(
                      onPressed: point == null || _searching
                          ? null
                          : () {
                              if (_current) {
                                Navigator.of(context).pop(point);
                              }
                            },
                      icon: const Icon(Icons.check_circle_outline),
                      label: const Text('Confirm this location'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AuthBlue.blue,
                        foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(55),
                        textStyle: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(15),
                          side: const BorderSide(
                            color: ImperialDesign.sapphire,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _JourneyLocationName extends StatefulWidget {
  const _JourneyLocationName({
    super.key,
    required this.raw,
    required this.start,
  });

  final String raw;
  final bool start;

  @override
  State<_JourneyLocationName> createState() => _JourneyLocationNameState();
}

class _JourneyLocationNameState extends State<_JourneyLocationName> {
  String? _resolvedName;
  bool _loadingName = false;
  HttpClient? _client;
  int _generation = 0;

  String get _fallback =>
      widget.start ? 'Selected starting location' : 'Selected destination';

  @override
  void initState() {
    super.initState();
    _prepareName();
  }

  @override
  void didUpdateWidget(covariant _JourneyLocationName oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.raw != widget.raw || oldWidget.start != widget.start) {
      _prepareName();
    }
  }

  void _prepareName() {
    _generation++;
    _client?.close(force: true);
    _client = null;
    _loadingName = false;
    _resolvedName = null;

    final raw = widget.raw.trim();

    final match = RegExp(
      r'\((-?\d+(?:\.\d+)?),\s*(-?\d+(?:\.\d+)?)\)$',
    ).firstMatch(raw);

    final cleaned = raw
        .replaceFirst(RegExp(r'\s*\(-?\d+(?:\.\d+)?,\s*-?\d+(?:\.\d+)?\)$'), '')
        .replaceFirst(RegExp(r'^(Start|End|Stop)\s*-\s*'), '')
        .trim();

    final coordinateOnly = RegExp(
      r'^-?\d+(?:\.\d+)?\s*,\s*-?\d+(?:\.\d+)?$',
    ).hasMatch(cleaned);

    if (cleaned.isNotEmpty &&
        !coordinateOnly &&
        cleaned != 'Start location' &&
        cleaned != 'End location') {
      _resolvedName = cleaned;
      return;
    }

    final coordinateMatch =
        match ??
        RegExp(r'^(-?\d+(?:\.\d+)?),\s*(-?\d+(?:\.\d+)?)$').firstMatch(cleaned);

    if (coordinateMatch == null) return;

    final lat = double.tryParse(coordinateMatch.group(1) ?? '');

    final lon = double.tryParse(coordinateMatch.group(2) ?? '');

    if (lat == null ||
        lon == null ||
        !lat.isFinite ||
        !lon.isFinite ||
        lat.abs() > 90 ||
        lon.abs() > 180) {
      return;
    }

    _resolveName(lat, lon);
  }

  Future<void> _resolveName(double latitude, double longitude) async {
    const token = String.fromEnvironment('WAYHUNTER_MAPBOX_PUBLIC_TOKEN');

    if (!token.startsWith('pk.')) return;

    final generation = _generation;

    _loadingName = true;

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);

    _client = client;

    final uri = Uri.https('api.mapbox.com', '/search/geocode/v6/reverse', {
      'latitude': latitude.toString(),
      'longitude': longitude.toString(),
      'access_token': token,
      'country': 'lk',
      'language': 'en',
      'types': 'place,locality,neighborhood,district',
      'permanent': 'false',
    });

    try {
      final request = await client
          .getUrl(uri)
          .timeout(const Duration(seconds: 10));

      request.followRedirects = false;

      final response = await request.close().timeout(
        const Duration(seconds: 10),
      );

      if (response.statusCode != 200) return;

      final body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 10));

      final decoded = jsonDecode(body);

      if (decoded is! Map<String, dynamic>) return;

      final features = decoded['features'];

      if (features is! List || features.isEmpty) {
        return;
      }

      String? name;

      for (final feature in features) {
        if (feature is! Map) continue;

        final properties = feature['properties'];

        if (properties is! Map) continue;

        final type = properties['feature_type'];

        if (type != 'place' &&
            type != 'locality' &&
            type != 'neighborhood' &&
            type != 'district') {
          continue;
        }

        final value = properties['name'];

        if (value is String && value.trim().isNotEmpty) {
          name = value.trim();
          break;
        }
      }

      if (!mounted || generation != _generation) {
        return;
      }

      if (name != null) {
        setState(() {
          _resolvedName = name;
        });
      }
    } catch (_) {
      // Keep an honest fallback if geocoding is unavailable.
      // Never log the access token or request URL.
    } finally {
      client.close(force: true);

      if (mounted && generation == _generation) {
        _client = null;

        setState(() {
          _loadingName = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _generation++;
    _client?.close(force: true);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.start
        ? const Color(0xFF16865C)
        : const Color(0xFFC74646);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 37,
          height: 37,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
          child: Icon(
            widget.start ? Icons.trip_origin_rounded : Icons.flag_rounded,
            color: Colors.white,
            size: 20,
          ),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.start ? 'STARTING POINT' : 'DESTINATION',
                style: TextStyle(
                  color: color,
                  fontSize: 11,
                  letterSpacing: .7,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                _resolvedName ??
                    (_loadingName ? 'Finding location...' : _fallback),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AuthBlue.navy,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (_loadingName) ...[
                const SizedBox(height: 6),
                const LinearProgressIndicator(
                  color: AuthBlue.gold,
                  minHeight: 2,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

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
