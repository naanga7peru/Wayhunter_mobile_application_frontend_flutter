import 'package:flutter/material.dart';
import 'package:wayhunter_mobile/app/router/app_routes.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_controls.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_states.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_surface.dart';
import 'package:wayhunter_mobile/features/traveller/planning/data/suggested_trips_api.dart';
import 'package:wayhunter_mobile/features/traveller/planning/domain/suggested_trip_plan.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/trip_editor.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/trip_plan_widgets.dart';
import 'package:wayhunter_mobile/shared/domain/models/navigation_refs.dart';

const suggestedTripsRoute = AppRoutes.suggestedTrips;
const suggestedTripDetailsRoute = AppRoutes.suggestedTripDetails;

class SuggestedTripsScreen extends StatefulWidget {
  const SuggestedTripsScreen({super.key, required this.api});

  final SuggestedTripsApi api;

  @override
  State<SuggestedTripsScreen> createState() => _SuggestedTripsScreenState();
}

class _SuggestedTripsScreenState extends State<SuggestedTripsScreen> {
  Future<List<SuggestedTripPlan>>? _trips;

  @override
  Widget build(BuildContext context) => _SuggestedTripRead(
    future: _trips ??= widget.api.list(),
    loadingLabel: 'Loading suggested trips',
    errorTitle: 'Could not load suggested trips',
    onRetry: () => setState(() {
      _trips = null;
    }),
    content: (trips) => TripContent(
      title: 'Suggested Trips',
      children: [
        if (trips.isEmpty)
          const WayhunterEmptyView(
            title: 'No suggested trips yet',
            message:
                'Eligible completed trips shared with you will appear here.',
          ),
        for (final trip in trips)
          WayhunterSurfaceCard(
            onTap: () => Navigator.of(context).pushNamed<void>(
              suggestedTripDetailsRoute,
              arguments: TripPlanRef(trip.id),
            ),
            child: _SuggestedTripPreview(trip: trip),
          ),
      ],
    ),
  );
}

class SuggestedTripDetailsScreen extends StatefulWidget {
  const SuggestedTripDetailsScreen({
    super.key,
    required this.api,
    required this.reference,
  });

  final SuggestedTripsApi api;
  final TripPlanRef reference;

  @override
  State<SuggestedTripDetailsScreen> createState() =>
      _SuggestedTripDetailsScreenState();
}

class _SuggestedTripDetailsScreenState
    extends State<SuggestedTripDetailsScreen> {
  Future<SuggestedTripPlan>? _trip;

  @override
  Widget build(BuildContext context) => _SuggestedTripRead(
    future: _trip ??= widget.api.get(widget.reference.id),
    loadingLabel: 'Loading suggested trip details',
    errorTitle: 'Could not load suggested trip details',
    onRetry: () => setState(() {
      _trip = null;
    }),
    content: (trip) => TripContent(
      title: 'Suggested Trip Details',
      children: [
        WayhunterSurfaceCard(child: _SuggestedTripPreview(trip: trip)),
        WayhunterSurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              Text(
                'Saving this suggestion is unavailable',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const Text('Stop details are unavailable in this preview.'),
              WayhunterButton.secondary(
                label: 'Create a new trip',
                onPressed: () =>
                    Navigator.of(context).pushNamed<void>(createTripRoute),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _SuggestedTripPreview extends StatelessWidget {
  const _SuggestedTripPreview({required this.trip});

  final SuggestedTripPlan trip;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      TripSummary(info: trip.information),
      Text('${trip.stopCount} ${trip.stopCount == 1 ? 'stop' : 'stops'}'),
      Text(
        'Completed ${MaterialLocalizations.of(context).formatMediumDate(trip.completedAtUtc.toLocal())}',
      ),
    ],
  );
}

class _SuggestedTripRead<T> extends StatelessWidget {
  const _SuggestedTripRead({
    required this.future,
    required this.loadingLabel,
    required this.errorTitle,
    required this.onRetry,
    required this.content,
  });

  final Future<T> future;
  final String loadingLabel;
  final String errorTitle;
  final VoidCallback onRetry;
  final Widget Function(T) content;

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
    future: future,
    builder: (_, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return WayhunterLoadingView(label: loadingLabel);
      }
      if (snapshot.hasError) {
        return WayhunterErrorView(
          title: errorTitle,
          message: switch (snapshot.error) {
            ApiException(kind: ApiError.unauthorized) =>
              'Your sign-in session ended. Sign in again to view suggested trips.',
            ApiException(kind: ApiError.forbidden) =>
              'Your account cannot access this suggested trip information.',
            ApiException(kind: ApiError.notFound) =>
              'This suggested trip is no longer available.',
            ApiException(kind: ApiError.network || ApiError.timeout) =>
              'Check your connection and try again.',
            ApiException(kind: ApiError.server || ApiError.unavailable) =>
              'Suggested trips are temporarily unavailable. Try again later.',
            _ => 'Wayhunter returned an invalid suggested trip response.',
          },
          onRetry: onRetry,
        );
      }
      return content(snapshot.requireData);
    },
  );
}
