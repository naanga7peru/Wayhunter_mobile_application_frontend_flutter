import 'package:flutter/material.dart';
import 'package:wayhunter_mobile/app/router/app_routes.dart';
import 'package:wayhunter_mobile/app/router/person1_routes.dart';
import 'package:wayhunter_mobile/app/router/person2_routes.dart';
import 'package:wayhunter_mobile/app/router/route_registration.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_page.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_states.dart';
import 'package:wayhunter_mobile/features/auth/presentation/auth_visuals.dart';
import 'package:wayhunter_mobile/features/games/presentation/game_navigation.dart';
import 'package:wayhunter_mobile/features/memories/presentation/memories_screens.dart';
import 'package:wayhunter_mobile/features/traveller/planning/domain/trip_plan.dart';
import 'package:wayhunter_mobile/features/safety/presentation/safety_screens.dart';
import 'package:wayhunter_mobile/shared/domain/models/navigation_refs.dart';

class AppRouter {
  AppRouter(ValueChanged<ModuleId> selectModule)
    : _routes = _compose(person1Routes(selectModule), person2Routes());

  final Map<String, RouteRegistration<Object?>> _routes;

  static Map<String, RouteRegistration<Object?>> _compose(
    Map<String, RouteRegistration<Object?>> first,
    Map<String, RouteRegistration<Object?>> second,
  ) => {
    ...first,
    ...second,
    // A duplicate route is unavailable until its ownership is resolved.
    for (final name in first.keys.where(second.containsKey))
      name: RouteRegistration<Null>((_, arguments) => unavailable),
  };

  static const unavailable = WayhunterUnavailableView();

  Widget destination(BuildContext context, String name, [Object? arguments]) =>
      _routes[name]?.build(context, arguments) ?? unavailable;

  Route<dynamic> onGenerateRoute(RouteSettings settings) {
    Widget buildPage(BuildContext context) => WayhunterPageScaffold(
      resizeToAvoidBottomInset: settings.name == createGameRoute ? false : null,
      // Trip Friends owns a branded back button inside its blue screen.
      // Avoid adding a second framework AppBar above it.
      appBar:
          settings.name == createGameRoute ||
              settings.name == 'friends.trip' ||
              settings.name == 'hunter.addNewPlace'
          ? null
          : settings.name == AppRoutes.myGames
          ? null
          : settings.name == playGameRoute ||
                settings.name == gameDetailsRoute ||
                settings.name == myGameAttemptsRoute ||
                settings.name == gameAttemptPreviewRoute
          ? null
          : settings.name?.startsWith('hunter.') == true
          ? AppBar(
              backgroundColor: Colors.transparent,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              scrolledUnderElevation: 0,
              foregroundColor: AuthBlue.navy,
            )
          : AppBar(),
      body: destination(context, settings.name ?? '', settings.arguments),
    );

    if (settings.name == 'traveller.createTrip' ||
        settings.name == 'traveller.myPlans' ||
        settings.name == AppRoutes.tripPlan ||
        settings.name == AppRoutes.activeTrip ||
        settings.name == tripSafetyRoute) {
      return MaterialPageRoute<void>(
        settings: settings,
        builder: (context) => WayhunterPageScaffold(
          resizeToAvoidBottomInset: true,
          body: destination(context, settings.name!, settings.arguments),
        ),
      );
    }

    return switch (settings.name) {
      AppRoutes.addPlace => MaterialPageRoute<TripStopDraft>(
        settings: settings,
        builder: buildPage,
      ),
      tripMemoryCreateRoute ||
      tripMemoryDetailsRoute => MaterialPageRoute<bool>(
        settings: settings,
        builder: (context) => WayhunterPageScaffold(
          body: destination(context, settings.name!, settings.arguments),
        ),
      ),
      tripMemoriesRoute => MaterialPageRoute<void>(
        settings: settings,
        builder: (context) => WayhunterPageScaffold(
          body: destination(context, settings.name!, settings.arguments),
        ),
      ),
      _ => MaterialPageRoute<void>(settings: settings, builder: buildPage),
    };
  }
}
