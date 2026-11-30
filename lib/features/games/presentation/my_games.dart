import 'package:flutter/material.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/theme/wayhunter_tokens.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_controls.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_page.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_states.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_surface.dart';
import 'package:wayhunter_mobile/features/games/data/game_preview_drafts.dart';
import 'package:wayhunter_mobile/features/games/presentation/game_navigation.dart';
import 'package:wayhunter_mobile/features/games/domain/games_reader.dart';

export 'package:wayhunter_mobile/features/games/domain/games_reader.dart'
    show CreatedGameSummary, GameCreationStatus;

class MyGamesScreen extends StatefulWidget {
  const MyGamesScreen({
    super.key,
    this.loadHistory,
    this.enableDemo = false,
    this.previewDrafts,
  });

  final Future<List<CreatedGameSummary>> Function()? loadHistory;
  final bool enableDemo;
  final GamePreviewDrafts? previewDrafts;

  @override
  State<MyGamesScreen> createState() => _MyGamesScreenState();
}

class _MyGamesScreenState extends State<MyGamesScreen> {
  static const _examples = [
    CreatedGameSummary('Sample coastal clues', GameCreationStatus.pending),
    CreatedGameSummary('Sample forest clues', GameCreationStatus.approved),
    CreatedGameSummary(
      'Sample garden clues',
      GameCreationStatus.rejected,
      rejectionReason: 'Sample reason: A clue needs a clearer description.',
    ),
    CreatedGameSummary('Sample lakeside clues', GameCreationStatus.archived),
  ];

  Future<List<CreatedGameSummary>>? _history;
  bool _showDemo = false;

  @override
  void didUpdateWidget(MyGamesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.loadHistory != widget.loadHistory) _history = null;
    if (!widget.enableDemo) _showDemo = false;
  }

  @override
  Widget build(BuildContext context) => GameContent(
    children: [
      const WayhunterHeader(
        title: 'My Games',
        subtitle: 'Track review and archive status for games you created.',
      ),
      if (_showDemo) ...[
        const WayhunterStatusIndicator(
          label: 'Development demo data',
          tone: WayhunterStatusTone.info,
        ),
        WayhunterButton.secondary(
          label: 'Return to My Games',
          onPressed: () => setState(() => _showDemo = false),
        ),
        for (final game in _examples) _GameHistoryCard(game: game, demo: true),
      ] else if (widget.loadHistory case final load?)
        FutureBuilder<List<CreatedGameSummary>>(
          future: _history ??= Future.sync(load),
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const WayhunterLoadingView(label: 'Loading games');
            }
            if (snapshot.hasError) {
              return _historyError(snapshot.error!);
            }
            final games = snapshot.requireData;
            if (games.isEmpty) {
              return const WayhunterEmptyView(
                title: 'No games yet',
                message:
                    'Games you submit for creation review will appear here.',
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: WayhunterLayout.medium,
              children: [
                for (final game in games) _GameHistoryCard(game: game),
              ],
            );
          },
        )
      else
        WayhunterUnavailableView(
          title: 'Game history unavailable',
          message:
              'Your games will appear when the history service is connected.',
          action: widget.enableDemo
              ? WayhunterButton.secondary(
                  label: 'View development demo',
                  onPressed: () => setState(() => _showDemo = true),
                )
              : null,
        ),
      if (widget.previewDrafts case final workspace? when !_showDemo)
        WayhunterSurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const WayhunterHeader(
                title: 'Demo drafts',
                subtitle: 'Available for this session only.',
              ),
              if (workspace.drafts.isEmpty)
                const Text('No demo game drafts yet.'),
              for (final draft in workspace.drafts)
                ListTile(
                  title: Text(draft.input.title),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _openDraft(draft),
                ),
            ],
          ),
        ),
    ],
  );

  Future<void> _openDraft(GamePreviewDraft draft) async {
    await Navigator.of(
      context,
    ).pushNamed<void>(createGameRoute, arguments: draft);
    if (mounted) setState(() {});
  }

  Widget _historyError(Object error) => switch (error) {
    ApiException(kind: ApiError.unauthorized) => const WayhunterUnavailableView(
      title: 'Session expired',
      message: 'Sign in again to view your games.',
    ),
    ApiException(kind: ApiError.forbidden) => const WayhunterUnavailableView(
      title: 'Game history access denied',
    ),
    ApiException(kind: ApiError.notFound) => const WayhunterUnavailableView(
      title: 'Game history unavailable',
    ),
    _ => WayhunterErrorView(
      title: 'Could not load games',
      message: switch (error) {
        ApiException(kind: ApiError.network || ApiError.timeout) =>
          'Check your connection and try again.',
        ApiException(kind: ApiError.unavailable) ||
        ApiException(
          statusCode: 503,
        ) => 'The Games service is unavailable right now.',
        _ => null,
      },
      onRetry: () => setState(() => _history = null),
    ),
  };
}

class _GameHistoryCard extends StatelessWidget {
  const _GameHistoryCard({required this.game, this.demo = false});

  final CreatedGameSummary game;
  final bool demo;

  @override
  Widget build(BuildContext context) {
    final (label, tone, message) = switch (game.status) {
      GameCreationStatus.pending => (
        'Pending',
        WayhunterStatusTone.warning,
        'Awaiting Admin creation review.',
      ),
      GameCreationStatus.approved => (
        'Approved',
        WayhunterStatusTone.success,
        'Creation approved by Admin.',
      ),
      GameCreationStatus.rejected => (
        'Rejected',
        WayhunterStatusTone.danger,
        game.rejectionReason ?? 'Review reason unavailable.',
      ),
      GameCreationStatus.archived => (
        'Archived',
        WayhunterStatusTone.neutral,
        'Retained in your history after expiry.',
      ),
      GameCreationStatus.draft => ('Draft', WayhunterStatusTone.neutral, null),
      GameCreationStatus.disabled => (
        'Disabled',
        WayhunterStatusTone.neutral,
        null,
      ),
    };
    return WayhunterSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: WayhunterLayout.small,
        children: [
          Text(game.title, style: Theme.of(context).textTheme.titleMedium),
          WayhunterStatusIndicator(label: label, tone: tone),
          if (message != null) Text(message),
          if (game.expiresAt case final expiry?)
            Text(
              'Expiry · ${MaterialLocalizations.of(context).formatMediumDate(expiry.toLocal())}',
            ),
          if (demo) const Text('Development example'),
        ],
      ),
    );
  }
}
