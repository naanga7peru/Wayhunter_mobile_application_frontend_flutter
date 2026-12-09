import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:wayhunter_mobile/app/bootstrap/foundation_services.dart';
import 'package:wayhunter_mobile/app/router/app_routes.dart';
import 'package:wayhunter_mobile/app/router/route_registration.dart';
import 'package:wayhunter_mobile/core/auth/session_controller.dart';
import 'package:wayhunter_mobile/core/network/session_api.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_states.dart';
import 'package:wayhunter_mobile/features/games/data/api_games_reader.dart';
import 'package:wayhunter_mobile/features/games/data/api_game_drafts.dart';
import 'package:wayhunter_mobile/features/games/data/game_attempt_adapter.dart';
import 'package:wayhunter_mobile/features/games/domain/game_attempt_recovery.dart';
import 'package:wayhunter_mobile/features/games/domain/games_reader.dart';
import 'package:wayhunter_mobile/features/games/presentation/game_creation.dart';
import 'package:wayhunter_mobile/features/games/presentation/game_read_screens.dart';
import 'package:wayhunter_mobile/features/games/presentation/game_navigation.dart';
import 'package:wayhunter_mobile/features/games/presentation/game_playing.dart';
import 'package:wayhunter_mobile/features/games/presentation/my_games.dart';
import 'package:wayhunter_mobile/features/hunter/data/hunter_history_sources.dart';
import 'package:wayhunter_mobile/features/hunter/data/api_hunter_reader.dart';
import 'package:wayhunter_mobile/features/hunter/data/hunter_preview_drafts.dart';
import 'package:wayhunter_mobile/features/hunter/domain/hunter_history.dart';
import 'package:wayhunter_mobile/features/hunter/presentation/hunter_draft_screen.dart';
import 'package:wayhunter_mobile/features/hunter/presentation/hunter_screens.dart';
import 'package:wayhunter_mobile/features/leaderboards/presentation/leaderboard_screens.dart';
import 'package:wayhunter_mobile/features/leaderboards/data/module_leaderboard_api.dart';
import 'package:wayhunter_mobile/features/wallet/data/repositories/api_wallet_reader.dart';
import 'package:wayhunter_mobile/features/wallet/data/repositories/api_voucher_redemption_repository.dart';
import 'package:wayhunter_mobile/features/wallet/presentation/wallet_screens.dart';
import 'package:wayhunter_mobile/shared/domain/models/navigation_refs.dart';

Map<String, RouteRegistration<Object?>> person2Routes() {
  final draftsFor = _sessionWorkspaces(HunterPreviewDrafts.new);

  return {
    AppRoutes.hunter: RouteRegistration<Null>(
      (context, _) => _withSession(
        context,
        (key, api) => HunterHomeScreen(
          key: key,
          loadPlaces: api == null ? null : ApiHunterReader(api).readPlaces,
          location: FoundationServices.of(context).location,
          permissions: FoundationServices.of(context).permissions,
        ),
      ),
    ),
    hunterAddNewPlaceRoute: RouteRegistration<Object?>(
      (context, requested) => _withSession(context, (key, api) {
        final workspace = draftsFor(context, api);
        if (workspace == null) {
          return const WayhunterUnavailableView(title: 'Session expired');
        }
        final previewDraft = requested is HunterPreviewDraft
            ? workspace.find(requested.id)
            : null;
        final submission = requested is HuntSummary ? requested : null;
        if (requested != null &&
            (requested is! HunterPreviewDraft && submission == null ||
                requested is HunterPreviewDraft && previewDraft == null)) {
          return const WayhunterUnavailableView(
            title: 'Demo draft unavailable',
          );
        }
        final session = context
            .getInheritedWidgetOfExactType<FoundationServices>()
            ?.session;
        return AddNewPlaceScreen(
          key: key,
          workspace: workspace,
          draft: previewDraft,
          submission: submission,
          isCurrent: () =>
              session == null ||
              api?.isCurrent == true && !session.currentSessionRejected,
        );
      }),
    ),
    AppRoutes.games: RouteRegistration<Null>((_, _) => const GameZoneScreen()),
    createGameRoute: RouteRegistration<Null>(
      (context, _) => _withSession(context, (key, api) {
        final session = context
            .getInheritedWidgetOfExactType<FoundationServices>()
            ?.session;
        return CreateGameScreen(
          key: key,
          gameDrafts: api == null
              ? null
              : ApiGameDrafts(api, mutationsEnabled: true),
          isCurrent: () =>
              session == null ||
              api?.isCurrent == true && !session.currentSessionRejected,
        );
      }),
    ),
    playGameRoute: RouteRegistration<Null>(
      (context, _) => _withGamesSession(context, (key, reader) {
        final services = context
            .getInheritedWidgetOfExactType<FoundationServices>();
        return PlayGameScreen(
          key: key,
          reader: reader,
          location: services?.location,
          permissions: services?.permissions,
        );
      }),
    ),
    gameDetailsRoute: RouteRegistration<String>(
      (context, id) => _withSession(
        context,
        (key, api) => GameDetailsScreen(
          key: key,
          reader: api == null ? null : ApiGamesReader(api),
          starter: api == null
              ? null
              : ApiGameAttemptStarter(api, enabled: true),
          id: id,
        ),
      ),
      validate: isGameId,
    ),
    myGameAttemptsRoute: RouteRegistration<Null>(
      (context, _) => _withGamesSession(
        context,
        (key, reader) => MyGameAttemptsScreen(key: key, reader: reader),
      ),
    ),
    gameAttemptPreviewRoute: RouteRegistration<GameAttemptPreviewArgs>(
      (context, reference) => _withSession(context, (key, api) {
        final reader = api == null ? null : ApiGamesReader(api);
        final starter = api == null
            ? null
            : ApiGameAttemptStarter(api, enabled: true);
        return GameAttemptPreviewScreen(
          key: key,
          reference: reference,
          adapter: reader == null ? null : GameAttemptAdapter(reader),
          starter: starter,
          readCurrentStage: starter?.readCurrentStage,
        );
      }),
      validate: (reference) => reference.isValid,
    ),
    AppRoutes.leaderboard: RouteRegistration<ModuleId>((context, module) {
      final services = context
          .getInheritedWidgetOfExactType<FoundationServices>();
      return LeaderboardHomeScreen(
        key: ValueKey(module),
        initialModule: module,
        api: services == null
            ? null
            : ModuleLeaderboardApi(services.api, services.session),
      );
    }),
    AppRoutes.wallet: RouteRegistration<Null>(
      (context, _) => _withSession(context, (key, api) {
        final services = context
            .getInheritedWidgetOfExactType<FoundationServices>();
        return WalletHomeScreen(
          key: key,
          embedded: true,
          reader: api == null ? null : ApiWalletReader(api),
          redemption: api == null || services == null
              ? null
              : services.enableLocalWalletWrites
              ? ApiVoucherRedemptionRepository.withMutations(
                  services.api,
                  services.session,
                )
              : ApiVoucherRedemptionRepository(services.api, services.session),
          allowRedemptionMutations: services?.enableLocalWalletWrites ?? false,
        );
      }),
    ),
    AppRoutes.myHunts: RouteRegistration<Null>(
      (context, _) => _withSession(context, (key, api) {
        final reader = api == null ? null : ApiHunterReader(api);
        return MyHuntsScreen(
          key: key,
          history: reader ?? const UnavailableHunterHistory(),
          demoHistory: kDebugMode ? const DemoHunterHistory() : null,
          readStatus: reader?.readStatus,
          previewDrafts: draftsFor(context, api),
        );
      }),
    ),
    AppRoutes.myGames: RouteRegistration<Null>(
      (context, _) => _withSession(context, (key, api) {
        final reader = api == null ? null : ApiGamesReader(api);
        return MyGamesScreen(
          key: key,
          loadHistory: reader?.readMyGames,
          loadCoinBalance: api == null
              ? null
              : ApiWalletReader(api).readBalance,
          enableDemo: kDebugMode,
        );
      }),
    ),
  };
}

T? Function(BuildContext, SessionApi?) _sessionWorkspaces<T extends Object>(
  T Function() create,
) {
  final standalone = create();
  final workspaces = Expando<T>();
  return (context, api) {
    final services = context
        .getInheritedWidgetOfExactType<FoundationServices>();
    if (services == null) return standalone;
    if (api?.isCurrent != true || services.session.currentSessionRejected) {
      return null;
    }
    return workspaces[services.session.state] ??= create();
  };
}

Widget _withGamesSession(
  BuildContext context,
  Widget Function(Key?, ApiGamesReader?) build,
) => _withSession(
  context,
  (key, api) => build(key, api == null ? null : ApiGamesReader(api)),
);

Widget _withSession(
  BuildContext context,
  Widget Function(Key?, SessionApi?) build,
) {
  final services = context
      .dependOnInheritedWidgetOfExactType<FoundationServices>();
  if (services == null) return build(null, null);
  return ListenableBuilder(
    listenable: services.session,
    builder: (context, _) {
      final session = services.session.state;
      return build(
        ValueKey((session, services.api)),
        session.status == SessionStatus.authenticated
            ? SessionApi(services.api, services.session)
            : null,
      );
    },
  );
}
