import 'package:flutter/material.dart';
import 'package:wayhunter_mobile/core/auth/session_controller.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_controls.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_page.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_states.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_surface.dart';
import 'package:wayhunter_mobile/features/traveller/planning/data/ai_trip_generator.dart';
import 'package:wayhunter_mobile/features/traveller/planning/data/trip_plans_api.dart';
import 'package:wayhunter_mobile/features/traveller/planning/domain/ai_trip_itinerary.dart';
import 'package:wayhunter_mobile/features/traveller/planning/domain/trip_plan.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/trip_editor.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/trip_plan_widgets.dart';

const aiTripPlanningRoute = 'traveller.aiTripPlanning';

enum _Input {
  startLocation,
  destination,
  startDate,
  endDate,
  budget,
  vehicle,
  group,
  preferences,
}

class AiTripPlanningScreen extends StatefulWidget {
  const AiTripPlanningScreen({
    super.key,
    required this.session,
    required this.generator,
    required this.plans,
  });

  final SessionController session;
  final AiTripGenerator generator;
  final TripPlansApi plans;

  @override
  State<AiTripPlanningScreen> createState() => _AiTripPlanningScreenState();
}

class _AiTripPlanningScreenState extends State<AiTripPlanningScreen> {
  final _form = GlobalKey<FormState>();
  final _fields = {
    for (final field in _Input.values) field: TextEditingController(),
  };
  late final SessionController _session;
  late final SessionState _owner;
  bool _pending = false;
  ApiException? _error;
  ({AiTripRequest request, AiTripItinerary itinerary})? _suggestion;

  bool get _sessionCurrent =>
      identical(_session, widget.session) &&
      identical(_owner, _session.state) &&
      _owner.status == SessionStatus.authenticated &&
      _session.accessToken != null &&
      !_session.currentSessionRejected;

  bool get _canAct =>
      mounted && _sessionCurrent && ModalRoute.of(context)?.isCurrent == true;

  String _value(_Input field) => _fields[field]!.text.trim();
  DateTime? get _startDate {
    final text = _value(_Input.startDate);
    return text == '0001-01-01' ? null : parseTripDate(text);
  }

  @override
  void initState() {
    super.initState();
    _session = widget.session;
    _owner = _session.state;
  }

  @override
  void dispose() {
    for (final controller in _fields.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _generate() async {
    if (_pending || !_canAct || !_form.currentState!.validate()) return;
    final preferences = _value(_Input.preferences);
    final request = AiTripRequest(
      startLocation: _value(_Input.startLocation),
      destination: _value(_Input.destination),
      startDate: _startDate!,
      endDate: parseTripDate(_value(_Input.endDate))!,
      budgetLkr: parseTripBudget(_value(_Input.budget))!,
      vehicleType: _value(_Input.vehicle),
      headcount: parseTripHeadcount(_value(_Input.group))!,
      preferences: preferences.isEmpty ? null : preferences,
    );
    FocusScope.of(context).unfocus();
    setState(() {
      _pending = true;
      _error = null;
    });
    try {
      final itinerary = await widget.generator.generate(request);
      if (_canAct) {
        setState(() => _suggestion = (request: request, itinerary: itinerary));
      }
    } on ApiException catch (error) {
      if (_canAct) setState(() => _error = error);
    } finally {
      if (mounted && _sessionCurrent) setState(() => _pending = false);
    }
  }

  void _discard() => setState(() => _suggestion = null);

  void _edit(AiTripRequest request, AiTripItinerary itinerary) {
    if (!_canAct) return;
    final draft = itinerary.toDraft(request);
    final plans = widget.plans;
    Navigator.of(context).pushReplacement<void, void>(
      MaterialPageRoute(
        builder: (_) => WayhunterPageScaffold(
          appBar: AppBar(),
          body: TripEditor(api: plans, draft: draft),
        ),
      ),
    );
  }

  WayhunterTextField _field(
    _Input input,
    String label, {
    String? hint,
    String? Function(String value)? validate,
    TextInputType? keyboard,
  }) => WayhunterTextField(
    label: label,
    hint: hint,
    controller: _fields[input],
    keyboardType: keyboard,
    enabled: !_pending,
    validator: validate == null ? null : (_) => validate(_value(input)),
    onChanged: (_) {
      if (_error != null) setState(() => _error = null);
    },
  );

  Widget _preferences() => TripContent(
    title: 'AI Trip Planning',
    children: [
      if (widget.generator.source.isPreview)
        const Text('Mock preview. Generate Trip uses a local sample.'),
      Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            _field(
              _Input.startLocation,
              'Start location',
              validate: (value) =>
                  value.isEmpty ? 'Enter a start location.' : null,
            ),
            _field(
              _Input.destination,
              'Destination',
              validate: (value) =>
                  value.isEmpty ? 'Enter a destination.' : null,
            ),
            _field(
              _Input.startDate,
              'Start date',
              hint: 'YYYY-MM-DD',
              validate: (_) =>
                  _startDate == null ? 'Enter a valid start date.' : null,
            ),
            _field(
              _Input.endDate,
              'End date',
              hint: 'YYYY-MM-DD',
              validate: (value) {
                final end = parseTripDate(value);
                final start = _startDate;
                if (end == null) return 'Enter a valid end date.';
                if (start != null && end.isBefore(start)) {
                  return 'End date must be on or after start date.';
                }
                return null;
              },
            ),
            _field(
              _Input.budget,
              'Budget (LKR)',
              keyboard: const TextInputType.numberWithOptions(decimal: true),
              validate: (value) => parseTripBudget(value) == null
                  ? 'Enter a nonnegative amount with up to two decimal places.'
                  : null,
            ),
            _field(
              _Input.vehicle,
              'Vehicle type',
              validate: (value) => value.isEmpty || value.length > 100
                  ? 'Enter a vehicle type up to 100 characters.'
                  : null,
            ),
            _field(
              _Input.group,
              'Group size',
              keyboard: TextInputType.number,
              validate: (value) => parseTripHeadcount(value) == null
                  ? 'Enter a valid group size of at least 1.'
                  : null,
            ),
            _field(_Input.preferences, 'Preferences (optional)'),
            if (_pending) const WayhunterLoadingView(label: 'Generating trip'),
            if (_error case final error?)
              _generationError(error)
            else
              WayhunterButton.primary(
                label: 'Generate Trip',
                onPressed: _pending ? null : _generate,
              ),
          ],
        ),
      ),
    ],
  );

  Widget _generationError(ApiException error) {
    final (title, message, canRetry) = switch (error) {
      ApiException(statusCode: 429) => (
        'Daily AI limit reached',
        'Try again after the daily limit resets.',
        false,
      ),
      ApiException(statusCode: 503) ||
      ApiException(kind: ApiError.unavailable) => (
        'AI provider unavailable',
        'You can retry or create a trip manually.',
        true,
      ),
      ApiException(statusCode: 504) || ApiException(kind: ApiError.timeout) => (
        'Generation timed out',
        'Wait a moment and try again.',
        true,
      ),
      ApiException(kind: ApiError.network) => (
        'Connection interrupted',
        'Check your connection and try again.',
        true,
      ),
      ApiException(statusCode: 502) ||
      ApiException(kind: ApiError.invalidResponse) => (
        'No usable suggestion',
        'Try generating again or adjust your preferences.',
        true,
      ),
      ApiException(statusCode: 413) => (
        'Trip details are too long',
        'Shorten your locations or preferences.',
        false,
      ),
      ApiException(statusCode: 400) ||
      ApiException(kind: ApiError.rejected) => (
        'Trip preferences were rejected',
        'Check your entries and try again.',
        false,
      ),
      ApiException(kind: ApiError.forbidden) => (
        'AI planning is unavailable for this account',
        null,
        false,
      ),
      _ => ('Could not generate a trip', null, true),
    };
    return canRetry
        ? WayhunterErrorView(title: title, message: message, onRetry: _generate)
        : WayhunterUnavailableView(title: title, message: message);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.session,
    builder: (_, _) {
      if (!_sessionCurrent || _error?.kind == ApiError.unauthorized) {
        return const WayhunterUnavailableView(
          title: 'Session expired',
          message: 'Sign in again to use AI trip planning.',
        );
      }
      final suggestion = _suggestion;
      if (suggestion == null) return _preferences();
      return PopScope<void>(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _discard();
        },
        child: _AiTripReview(
          request: suggestion.request,
          itinerary: suggestion.itinerary,
          isPreview: widget.generator.source.isPreview,
          edit: () => _edit(suggestion.request, suggestion.itinerary),
          discard: _discard,
        ),
      );
    },
  );
}

class _AiTripReview extends StatelessWidget {
  const _AiTripReview({
    required this.request,
    required this.itinerary,
    required this.isPreview,
    required this.edit,
    required this.discard,
  });

  final AiTripRequest request;
  final AiTripItinerary itinerary;
  final bool isPreview;
  final VoidCallback edit;
  final VoidCallback discard;

  @override
  Widget build(BuildContext context) => TripContent(
    title: 'Review AI suggestion',
    children: [
      if (isPreview) const Text('Mock preview'),
      Text('${request.startLocation} → ${request.destination}'),
      Text('Estimated total LKR ${itinerary.estimatedTotalCostLkr}'),
      const Text(
        'Review the suggested stops and confirm their locations in the trip editor.',
      ),
      for (final day in itinerary.days)
        WayhunterSurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tripDate(day.date),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              for (final stop in day.stops)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(stop.placeName),
                  subtitle: Text(
                    [
                      if (stop.arrivalTime case final time?) 'Arrival $time',
                      'Estimated LKR ${stop.estimatedCostLkr}',
                    ].join(' · '),
                  ),
                ),
            ],
          ),
        ),
      WayhunterButton.primary(label: 'Review and edit', onPressed: edit),
      WayhunterButton.secondary(
        label: 'Discard suggestion',
        onPressed: discard,
      ),
    ],
  );
}
