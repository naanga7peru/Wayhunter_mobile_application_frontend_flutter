import 'package:flutter/material.dart';
import 'package:wayhunter_mobile/app/router/app_routes.dart';
import 'package:wayhunter_mobile/core/theme/wayhunter_tokens.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_page.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_states.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_surface.dart';
import 'package:wayhunter_mobile/features/games/presentation/game_navigation.dart';
import 'package:wayhunter_mobile/features/home/domain/home_dashboard.dart';
import 'package:wayhunter_mobile/features/wallet/domain/wallet_preview.dart';
import 'package:wayhunter_mobile/shared/domain/models/navigation_refs.dart';

class HomeDashboardSummary extends StatelessWidget {
  const HomeDashboardSummary({super.key, required this.dashboard});

  final HomeDashboard dashboard;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final games = dashboard.games.where(
      (game) =>
          (game.title?.trim().isNotEmpty ?? false) &&
          (game.expiresAt?.isAfter(now) ?? true),
    );
    final date = MaterialLocalizations.of(context).formatMediumDate;
    final wallet = dashboard.wallet;
    if (wallet == null &&
        dashboard.trips.isEmpty &&
        games.isEmpty &&
        dashboard.approvedPlaces.isEmpty) {
      return const WayhunterEmptyView(title: 'No dashboard summaries');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: WayhunterLayout.medium,
      children: [
        if (wallet != null)
          _SummarySection(
            title: 'Coins wallet',
            children: [
              Text('${formatCoins(wallet.spendable)} spendable Coins'),
              Text('${formatCoins(wallet.reserved)} reserved Coins'),
              Text('${formatCoins(wallet.posted)} posted Coins'),
              Text(
                '${formatCoins(wallet.lifetimeEarned)} lifetime-earned Coins',
              ),
              TextButton(
                onPressed: () =>
                    const AppDestination(AppRoutes.wallet).open(context),
                child: const Text('Open wallet'),
              ),
            ],
          ),
        if (dashboard.trips.isNotEmpty)
          _SummarySection(
            title: 'Upcoming trips',
            children: [
              for (final trip in dashboard.trips)
                _SummaryItem(
                  title: trip.name,
                  details: [
                    '${date(trip.startDate)} – ${date(trip.endDate)}',
                    '${trip.stopCount} ${trip.stopCount == 1 ? 'stop' : 'stops'}',
                    if (trip.id == null) 'Trip details unavailable',
                  ],
                  onTap: switch (trip.id) {
                    final id? => () => AppDestination.tripPlan(
                      TripPlanRef(id),
                    ).open(context),
                    null => null,
                  },
                ),
            ],
          ),
        if (games.isNotEmpty)
          _SummarySection(
            title: 'Published games',
            children: [
              for (final game in games)
                _SummaryItem(
                  title: game.title!,
                  details: [
                    if (game.description case final description?
                        when description.trim().isNotEmpty)
                      description,
                    if (game.durationMinutes case final minutes?)
                      '$minutes min',
                    if (game.expiresAt case final expiry?)
                      'Expires ${date(expiry.toLocal())}',
                    if (game.id == null) 'Game details unavailable',
                  ],
                  onTap: switch (game.id) {
                    final id? => () => Navigator.of(
                      context,
                    ).pushNamed<void>(gameDetailsRoute, arguments: id),
                    null => null,
                  },
                ),
            ],
          ),
        if (dashboard.approvedPlaces.isNotEmpty)
          _SummarySection(
            title: 'Approved Hunter places',
            children: [
              for (final place in dashboard.approvedPlaces)
                _SummaryItem(title: place.name, details: [place.district]),
              const Text('Individual place details unavailable'),
              TextButton(
                onPressed: () =>
                    const AppDestination(AppRoutes.hunter).open(context),
                child: const Text('Browse published discoveries'),
              ),
            ],
          ),
      ],
    );
  }
}

class _SummarySection extends StatelessWidget {
  const _SummarySection({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => WayhunterSurfaceCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: WayhunterLayout.small,
      children: [
        WayhunterHeader(title: title),
        ...children,
      ],
    ),
  );
}

class _SummaryItem extends StatelessWidget {
  const _SummaryItem({required this.title, required this.details, this.onTap});

  final String title;
  final List<String> details;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final subtitle = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [for (final detail in details) Text(detail)],
    );
    if (onTap case final open?) {
      return ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(title),
        subtitle: details.isEmpty ? null : subtitle,
        trailing: const Icon(Icons.chevron_right),
        onTap: open,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        subtitle,
      ],
    );
  }
}
