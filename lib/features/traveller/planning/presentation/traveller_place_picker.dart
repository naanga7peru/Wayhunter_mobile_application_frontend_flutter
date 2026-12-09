import 'package:flutter/material.dart';
import 'package:wayhunter_mobile/app/bootstrap/foundation_services.dart';
import 'package:wayhunter_mobile/app/router/app_routes.dart';
import 'package:wayhunter_mobile/core/auth/session_controller.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/network/session_api.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_controls.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_page.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_states.dart';
import 'package:wayhunter_mobile/features/traveller/planning/data/traveller_places_api.dart';
import 'package:wayhunter_mobile/features/traveller/planning/domain/traveller_place.dart';
import 'package:wayhunter_mobile/features/traveller/planning/domain/trip_plan.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/trip_plan_widgets.dart';

const travellerPlaceDetailsRoute = 'traveller.places.details';

Future<TripStopDraft?> pickTravellerPlace(BuildContext context) async {
  final session = FoundationServices.of(context).session;
  final owner = session.state;
  FocusScope.of(context).unfocus();
  final stop = await Navigator.of(
    context,
  ).pushNamed<TripStopDraft>(AppRoutes.addPlace);
  return context.mounted &&
          ModalRoute.of(context)?.isCurrent == true &&
          identical(owner, session.state) &&
          !session.currentSessionRejected
      ? stop
      : null;
}

class TravellerPlacePicker extends StatefulWidget {
  const TravellerPlacePicker({
    super.key,
    required this.client,
    required this.session,
    this.initialPlaceId,
    this.canSelectStop = true,
  });

  final ApiClient client;
  final SessionController session;
  final String? initialPlaceId;
  final bool canSelectStop;

  @override
  State<TravellerPlacePicker> createState() => _TravellerPlacePickerState();
}

class _TravellerPlacePickerState extends State<TravellerPlacePicker> {
  late final _api = TravellerPlacesApi(
    SessionApi(widget.client, widget.session),
  );

  bool get _canUse =>
      mounted && _api.isCurrent && !widget.session.currentSessionRejected;

  Widget _sessionView(Widget child) => ListenableBuilder(
    listenable: widget.session,
    builder: (_, _) => _canUse ? child : const _PlaceSessionExpired(),
  );

  Future<void> _openDetails(TravellerPlace place) async {
    if (!_canUse || ModalRoute.of(context)?.isCurrent != true) return;
    final stop = await Navigator.of(context).push<TripStopDraft>(
      MaterialPageRoute(
        builder: (_) => WayhunterPageScaffold(
          appBar: AppBar(),
          body: _sessionView(
            _PlaceDetails(
              api: _api,
              id: place.id,
              canUse: () => _canUse,
              temporaryPlace: place.id.startsWith('mbt_') ? place : null,
            ),
          ),
        ),
      ),
    );
    if (mounted &&
        _canUse &&
        stop != null &&
        ModalRoute.of(context)?.isCurrent == true) {
      Navigator.of(context).pop(stop);
    }
  }

  @override
  Widget build(BuildContext context) =>
      _sessionView(switch (widget.initialPlaceId) {
        final id? => _PlaceDetails(
          api: _api,
          id: id,
          canUse: () => _canUse,
          canSelectStop: widget.canSelectStop,
        ),
        null => _PlaceSearch(api: _api, openDetails: _openDetails),
      });
}

class _PlaceSearch extends StatefulWidget {
  const _PlaceSearch({required this.api, required this.openDetails});

  final TravellerPlacesApi api;
  final ValueChanged<TravellerPlace> openDetails;

  @override
  State<_PlaceSearch> createState() => _PlaceSearchState();
}

class _PlaceSearchState extends State<_PlaceSearch> {
  final _query = TextEditingController();
  Future<List<TravellerPlace>>? _results;
  String? _inputError;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _search() {
    final query = _query.text.trim();
    if (!TravellerPlace.isValidQuery(query)) {
      setState(() => _inputError = 'Enter a search term up to 200 characters.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _inputError = null;
      // A fast failure can arrive before FutureBuilder subscribes.
      _results = widget.api.search(query)..ignore();
    });
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<TravellerPlace>>(
    future: _results,
    builder: (_, snapshot) {
      final done = snapshot.connectionState == ConnectionState.done;
      if (snapshot.error case ApiException(
        kind: ApiError.unauthorized,
      ) when done) {
        return const _PlaceSessionExpired();
      }
      final loading = snapshot.connectionState == ConnectionState.waiting;
      return TripContent(
        title: 'Search places',
        children: [
          TextField(
            controller: _query,
            textInputAction: TextInputAction.search,
            onSubmitted: loading ? null : (_) => _search(),
            onChanged: (_) => setState(() {
              _inputError = null;
              _results = null;
            }),
            decoration: InputDecoration(
              labelText: 'Place name',
              errorText: _inputError,
            ),
          ),
          WayhunterButton.primary(
            label: 'Search',
            onPressed: loading ? null : _search,
          ),
          if (loading)
            const WayhunterLoadingView(label: 'Searching places')
          else if (done && snapshot.hasError)
            _PlaceReadError(error: snapshot.error, retry: _search)
          else if (done && snapshot.requireData.isEmpty)
            const WayhunterEmptyView(title: 'No places found')
          else if (done)
            for (final place in snapshot.requireData)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(place.name),
                subtitle: Text(place.provider),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => widget.openDetails(place),
              ),
        ],
      );
    },
  );
}

class _PlaceDetails extends StatefulWidget {
  const _PlaceDetails({
    required this.api,
    required this.id,
    required this.canUse,
    this.canSelectStop = true,
    this.temporaryPlace,
  });

  final TravellerPlacesApi api;
  final String id;
  final bool Function() canUse;
  final bool canSelectStop;
  final TravellerPlace? temporaryPlace;

  @override
  State<_PlaceDetails> createState() => _PlaceDetailsState();
}

class _PlaceDetailsState extends State<_PlaceDetails> {
  late Future<TravellerPlace> _details = widget.temporaryPlace == null
      ? widget.api.details(widget.id)
      : Future.value(widget.temporaryPlace);

  @override
  Widget build(BuildContext context) => FutureBuilder<TravellerPlace>(
    future: _details,
    builder: (_, snapshot) => TripContent(
      title: 'Place details',
      children: [
        if (snapshot.connectionState != ConnectionState.done)
          const WayhunterLoadingView(label: 'Loading place details')
        else if (snapshot.hasError)
          _PlaceReadError(
            error: snapshot.error,
            retry: () => setState(() {
              _details = widget.api.details(widget.id)..ignore();
            }),
          )
        else
          ..._place(snapshot.requireData),
      ],
    ),
  );

  List<Widget> _place(TravellerPlace place) {
    final stop = place.stopDraft;
    return [
      Text(place.name, style: Theme.of(context).textTheme.titleLarge),
      Text(place.provider),
      Text(place.isVerified ? 'Verified place' : 'Unverified place'),
      Text([place.latitude, place.longitude].join(', ')),
      if (widget.canSelectStop)
        WayhunterButton.primary(
          label: 'Use this place',
          onPressed: stop == null
              ? null
              : () {
                  if (widget.canUse() &&
                      ModalRoute.of(context)?.isCurrent == true) {
                    Navigator.of(context).pop(stop);
                  }
                },
        ),
      if (widget.canSelectStop && stop == null)
        const Text(
          'This place exceeds the trip stop limits. Enter a stop manually.',
        ),
    ];
  }
}

class _PlaceSessionExpired extends StatelessWidget {
  const _PlaceSessionExpired();

  @override
  Widget build(BuildContext context) => const WayhunterUnavailableView(
    title: 'Session expired',
    message: 'Sign in again to search for places.',
  );
}

class _PlaceReadError extends StatelessWidget {
  const _PlaceReadError({required this.error, required this.retry});

  final Object? error;
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) => switch (error) {
    ApiException(kind: ApiError.unauthorized) => const _PlaceSessionExpired(),
    ApiException(statusCode: 503) ||
    ApiException(kind: ApiError.unavailable) => WayhunterUnavailableView(
      title: 'Place provider unavailable',
      message: 'Go back to enter a stop manually or choose a map pin.',
      action: WayhunterButton.secondary(label: 'Retry', onPressed: retry),
    ),
    ApiException(statusCode: 429) => const WayhunterUnavailableView(
      title: 'Daily place lookup limit reached',
      message: 'Go back to enter a stop manually or choose a map pin.',
    ),
    ApiException(kind: ApiError.notFound) => const WayhunterUnavailableView(
      title: 'Place unavailable',
    ),
    ApiException(kind: ApiError.forbidden) => const WayhunterUnavailableView(
      title: 'Place lookup is unavailable for this account',
    ),
    _ => WayhunterErrorView(
      title: 'Could not load places',
      message: switch (error) {
        ApiException(kind: ApiError.network || ApiError.timeout) =>
          'Check your connection and try again.',
        ApiException(kind: ApiError.invalidResponse) =>
          'Wayhunter returned invalid place data.',
        _ => null,
      },
      onRetry: retry,
    ),
  };
}
