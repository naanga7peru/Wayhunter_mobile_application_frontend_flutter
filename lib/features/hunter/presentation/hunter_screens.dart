import 'package:flutter/material.dart';
import 'package:wayhunter_mobile/app/bootstrap/foundation_services.dart';
import 'package:wayhunter_mobile/app/router/app_routes.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/theme/wayhunter_tokens.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_controls.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_page.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_states.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_surface.dart';
import 'package:wayhunter_mobile/features/hunter/data/hunter_preview_drafts.dart';
import 'package:wayhunter_mobile/features/hunter/domain/hunter_history.dart';
import 'package:wayhunter_mobile/features/profile/presentation/account_read_panel.dart';
import 'package:wayhunter_mobile/shared/domain/models/navigation_refs.dart';
import 'package:wayhunter_mobile/shared/presentation/person2_content.dart';

const hunterAddNewPlaceRoute = 'hunter.addNewPlace';

class HunterHomeScreen extends StatelessWidget {
  const HunterHomeScreen({super.key, this.loadPlaces});

  final Future<List<ApprovedHunterPlace>> Function()? loadPlaces;

  @override
  Widget build(BuildContext context) => Person2Content(
    children: [
      WayhunterSurfaceCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: WayhunterLayout.medium,
          children: [
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Icon(
                Icons.explore_outlined,
                color: WayhunterColors.moduleInk(ModuleId.hunter),
                size: 36,
              ),
            ),
            const WayhunterHeader(
              title: 'Location Hunter',
              subtitle:
                  'Browse approved places and check submission status in My Hunts.',
            ),
            const Align(
              alignment: AlignmentDirectional.centerStart,
              child: WayhunterStatusIndicator(
                label: 'Current district unavailable',
              ),
            ),
            const Text('Demo only. New place drafts stay in this session.'),
            WayhunterButton.primary(
              label: 'Add New Place',
              onPressed: () =>
                  const AppDestination(hunterAddNewPlaceRoute).open(context),
            ),
            WayhunterButton.secondary(
              label: 'My Hunts',
              onPressed: () =>
                  const AppDestination(AppRoutes.myHunts).open(context),
            ),
            WayhunterButton.secondary(
              label: 'Hunter Leaderboard',
              onPressed: () => const AppDestination.leaderboard(
                ModuleId.hunter,
              ).open(context),
            ),
          ],
        ),
      ),
      if (loadPlaces case final load?)
        AccountReadPanel<List<ApprovedHunterPlace>>(
          label: 'published discoveries',
          load: load,
          content: (places) => places.isEmpty
              ? const WayhunterEmptyView(title: 'No published discoveries')
              : Column(
                  children: [
                    const WayhunterHeader(title: 'Published discoveries'),
                    for (final place in places)
                      ListTile(
                        leading: const Icon(Icons.place_outlined),
                        title: Text(place.name),
                        subtitle: Text(place.district),
                      ),
                  ],
                ),
        )
      else
        const WayhunterUnavailableView(
          title: 'Published discoveries unavailable',
        ),
    ],
  );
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
  bool _demo = false;
  Future<List<HuntSummary>>? _hunts;

  @override
  void didUpdateWidget(MyHuntsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_demo && widget.demoHistory == null) {
      _demo = false;
      _hunts = null;
    } else if (_demo
        ? oldWidget.demoHistory != widget.demoHistory
        : oldWidget.history != widget.history) {
      _hunts = null;
    }
  }

  void _load({required bool demo}) => setState(() {
    _demo = demo;
    _hunts = null;
  });

  @override
  Widget build(BuildContext context) => Person2Content(
    children: [
      const WayhunterHeader(
        title: 'My Hunts',
        subtitle: 'Follow the review status of your place submissions.',
      ),
      if (_demo) ...[
        const WayhunterStatusIndicator(
          label: 'Development demo data',
          tone: WayhunterStatusTone.info,
        ),
        WayhunterButton.secondary(
          label: 'Return to My Hunts',
          onPressed: () => _load(demo: false),
        ),
      ],
      FutureBuilder<List<HuntSummary>>(
        future: _hunts ??= (_demo ? widget.demoHistory! : widget.history)
            .load(),
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return WayhunterLoadingView(
              label: _demo ? 'Loading DEMO hunts' : 'Loading hunts',
            );
          }
          if (snapshot.error is HunterHistoryUnavailable) {
            return WayhunterUnavailableView(
              title: 'Hunt history unavailable',
              message:
                  'Your submissions will appear when the Hunter service is connected.',
              action: widget.demoHistory != null
                  ? WayhunterButton.secondary(
                      label: 'View development demo',
                      onPressed: () => _load(demo: true),
                    )
                  : null,
            );
          }
          if (snapshot.hasError) {
            return _huntReadError(
              snapshot.error!,
              () => _load(demo: _demo),
              'Could not load hunts',
            );
          }
          final hunts = snapshot.requireData;
          if (hunts.isEmpty) {
            return WayhunterEmptyView(
              title: 'No hunts yet',
              message: 'Submitted places will appear here.',
            );
          }
          return Column(
            children: [
              for (final hunt in hunts)
                Padding(
                  padding: const EdgeInsets.only(
                    bottom: WayhunterLayout.medium,
                  ),
                  child: WayhunterSurfaceCard(
                    padding: EdgeInsets.zero,
                    child: ListTile(
                      title: Text(hunt.name),
                      subtitle: _HuntStatusIndicator(hunt.status),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _openDetails(hunt),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
      if (widget.previewDrafts case final workspace? when !_demo)
        WayhunterSurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const WayhunterHeader(
                title: 'Demo drafts',
                subtitle: 'Available for this session only.',
              ),
              if (workspace.drafts.isEmpty) const Text('No demo drafts yet.'),
              for (final draft in workspace.drafts)
                ListTile(
                  title: Text(draft.input.placeName),
                  subtitle: Text(draft.input.claimedDistrict),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _openPreview(draft),
                ),
            ],
          ),
        ),
    ],
  );

  Future<void> _openPreview(HunterPreviewDraft draft) async {
    await Navigator.of(
      context,
    ).pushNamed<void>(hunterAddNewPlaceRoute, arguments: draft);
    if (mounted) setState(() {});
  }

  void _openDetails(HuntSummary hunt) {
    final demo = _demo;
    final readStatus = demo ? null : widget.readStatus;
    final services = context
        .getInheritedWidgetOfExactType<FoundationServices>();
    final session = services?.session;
    final state = session?.state;
    final details = Person2Content(
      children: [
        const WayhunterHeader(title: 'Hunt details'),
        if (demo)
          const WayhunterStatusIndicator(
            label: 'Development demo data',
            tone: WayhunterStatusTone.info,
          ),
        if (readStatus != null && hunt.id != null)
          AccountReadPanel<HuntSummary>(
            label: 'hunt status',
            load: () => readStatus(hunt.id!),
            content: _HuntDetails.new,
            errorBuilder: (error, retry) =>
                _huntReadError(error, retry, 'Could not load hunt status'),
          )
        else
          _HuntDetails(hunt),
      ],
    );
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => WayhunterPageScaffold(
          appBar: AppBar(),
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
    );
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
  const _HuntDetails(this.hunt);

  final HuntSummary hunt;

  @override
  Widget build(BuildContext context) => WayhunterSurfaceCard(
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
