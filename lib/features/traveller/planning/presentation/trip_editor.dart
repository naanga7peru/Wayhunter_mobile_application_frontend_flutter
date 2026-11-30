import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:wayhunter_mobile/app/bootstrap/foundation_services.dart';
import 'package:wayhunter_mobile/app/router/app_routes.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_controls.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_states.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_surface.dart';
import 'package:wayhunter_mobile/features/friends/presentation/friends_screen.dart';
import 'package:wayhunter_mobile/features/traveller/planning/data/trip_plans_api.dart';
import 'package:wayhunter_mobile/features/traveller/planning/domain/trip_plan.dart';
import 'package:wayhunter_mobile/features/traveller/planning/domain/travel_districts.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/traveller_location_picker.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/traveller_place_picker.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/trip_plan_widgets.dart';
import 'package:wayhunter_mobile/shared/domain/models/navigation_refs.dart';

const myTripPlansRoute = 'traveller.myPlans';
const createTripRoute = 'traveller.createTrip';

enum _Step { information, stops, review }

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
  late final _stops = <TripStopDraft>[...?widget.draft?.stops];
  final _stopsScroll = ScrollController();
  late final _initialInfo =
      widget.plan?.information ?? widget.draft?.information;
  late String? _primaryDistrictCode =
      widget.plan?.information.primaryDistrictCode;
  bool _primaryDistrictChanged = false;
  late final _name = TextEditingController(text: _initialInfo?.name);
  late final _vehicle = TextEditingController(text: _initialInfo?.vehicle);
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
  _Step _step = _Step.information;
  TripInformation? _info;
  bool _busy = false;
  bool _reloadRequired = false;
  bool _uncertainCreate = false;
  String? _error;
  String? _stopError;
  String? _draftReviewError;
  LatLng? _stopLocation;
  TripStopDraft? _selectedPlace;
  TripStopDraft? _editingStop;

  num? get _latitude => _stopLocation?.latitude ?? _selectedPlace?.latitude;
  num? get _longitude => _stopLocation?.longitude ?? _selectedPlace?.longitude;

  @override
  void dispose() {
    _stopsScroll.dispose();
    for (final controller in [
      _name,
      _vehicle,
      _budget,
      _headcount,
      _start,
      _end,
      _stop,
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
        start: parseTripDate(_start.text.trim())!,
        end: parseTripDate(_end.text.trim())!,
        budget: parseTripBudget(_budget.text)!,
        vehicle: _vehicle.text.trim(),
        headcount: parseTripHeadcount(_headcount.text)!,
        primaryDistrictCode: _primaryDistrictCode,
        primaryDistrictChanged: _primaryDistrictChanged,
      );
      _step = widget.plan == null ? _Step.stops : _Step.review;
    });
  }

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
      _stop.text = stop.name;
      _stopLocation = null;
      _selectedPlace = stop;
      _stopError = null;
    });
  }

  void _moveStop(int from, int to) =>
      setState(() => _stops.insert(to, _stops.removeAt(from)));

  Future<void> _save() async {
    if (_busy || _reloadRequired || _uncertainCreate) return;
    final plan = widget.plan;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final saved = plan == null
          ? await widget.api.create(_info!, _stops)
          : await widget.api.update(plan, _info!);
      if (!mounted || !widget.api.canShowPrivateData) return;
      if (plan == null) {
        Navigator.of(context).pushReplacementNamed<void, void>(
          AppRoutes.tripPlan,
          arguments: TripPlanRef(saved.id),
        );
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
      message: 'Continue only if the trip is missing from My Plans. The previous request may have saved it.',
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
          WayhunterTextField(
            label: 'Start date',
            hint: 'YYYY-MM-DD',
            controller: _start,
            validator: (value) => parseTripDate(value?.trim() ?? '') == null
                ? 'Enter a valid start date.'
                : null,
          ),
          WayhunterTextField(
            label: 'End date',
            hint: 'YYYY-MM-DD',
            controller: _end,
            validator: (value) {
              final end = parseTripDate(value?.trim() ?? '');
              final start = parseTripDate(_start.text.trim());
              if (end == null) return 'Enter a valid end date.';
              if (start != null && end.isBefore(start)) {
                return 'End date must be on or after start date.';
              }
              return null;
            },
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
            label: 'Vehicle type',
            controller: _vehicle,
            validator: (value) => _requiredText(value, 100),
          ),
          WayhunterTextField(
            label: 'Group size',
            controller: _headcount,
            keyboardType: TextInputType.number,
            validator: (value) => parseTripHeadcount(value ?? '') == null
                ? 'Enter a valid group size of at least 1.'
                : null,
          ),
          DropdownButtonFormField<String>(
            initialValue: _primaryDistrictCode ?? '',
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Primary district (optional)',
              helperText: 'Choose the main destination for the whole trip.',
            ),
            items: [
              const DropdownMenuItem(value: '', child: Text('Unspecified')),
              if (_primaryDistrictCode case final code?
                  when !travelDistricts.containsKey(code))
                DropdownMenuItem(
                  value: code,
                  child: Text('Saved district ($code)'),
                ),
              for (final district in travelDistricts.entries)
                DropdownMenuItem(
                  value: district.key,
                  child: Text(district.value),
                ),
            ],
            onChanged: (value) => setState(() {
              _primaryDistrictCode = value == '' ? null : value;
              _primaryDistrictChanged = true;
            }),
          ),
          WayhunterButton.primary(label: 'Continue', onPressed: _continue),
          if (widget.plan == null)
            WayhunterButton.secondary(
              label: 'Add Friends',
              onPressed: () => const AppDestination(friendsRoute).open(context),
            ),
        ],
      ),
    ),
  ];

  List<Widget> _editStops() => [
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
    WayhunterButton.primary(label: 'Review trip', onPressed: _reviewStops),
    WayhunterButton.secondary(
      label: 'Back to trip information',
      onPressed: () => setState(() => _step = _Step.information),
    ),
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
  Widget build(BuildContext context) =>
      widget.plan == null && widget.draft == null
      ? _editor(context)
      : TripAccountView(api: widget.api, builder: _editor);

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
