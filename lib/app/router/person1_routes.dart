import 'package:flutter/material.dart';
import 'package:wayhunter_mobile/app/bootstrap/foundation_services.dart';
import 'package:wayhunter_mobile/app/router/app_routes.dart';
import 'package:wayhunter_mobile/app/router/route_registration.dart';
import 'package:wayhunter_mobile/core/network/session_api.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_states.dart';
import 'package:wayhunter_mobile/features/advertisements/data/home_advertisements_api.dart';
import 'package:wayhunter_mobile/features/auth/data/identity_api.dart';
import 'package:wayhunter_mobile/features/auth/presentation/auth_flow.dart';
import 'package:wayhunter_mobile/features/friends/data/trip_invitations_api.dart';
import 'package:wayhunter_mobile/features/friends/data/user_follows_api.dart';
import 'package:wayhunter_mobile/features/friends/domain/trip_invitation.dart';
import 'package:wayhunter_mobile/features/friends/presentation/friends_screen.dart';
import 'package:wayhunter_mobile/features/home/data/home_dashboard_api.dart';
import 'package:wayhunter_mobile/features/home/presentation/views/home_screen.dart';
import 'package:wayhunter_mobile/features/memories/data/trip_memories_api.dart';
import 'package:wayhunter_mobile/features/memories/data/trip_memory_create_recovery.dart';
import 'package:wayhunter_mobile/features/memories/presentation/memories_screens.dart';
import 'package:wayhunter_mobile/features/notifications/data/notifications_api.dart';
import 'package:wayhunter_mobile/features/notifications/presentation/notifications_screen.dart';
import 'package:wayhunter_mobile/features/profile/data/my_profile_api.dart';
import 'package:wayhunter_mobile/features/profile/data/my_avatar_api.dart';
import 'package:wayhunter_mobile/features/profile/data/my_password_api.dart';
import 'package:wayhunter_mobile/features/profile/presentation/my_profile_screen.dart';
import 'package:wayhunter_mobile/features/games/data/api_games_reader.dart';
import 'package:wayhunter_mobile/features/hunter/data/api_hunter_reader.dart';
import 'package:wayhunter_mobile/features/wallet/data/repositories/api_wallet_reader.dart';
import 'package:wayhunter_mobile/features/safety/data/trip_hazards_api.dart';
import 'package:wayhunter_mobile/features/safety/presentation/safety_screens.dart';
import 'package:wayhunter_mobile/features/settings/presentation/settings_screen.dart';
import 'package:wayhunter_mobile/features/traveller/active_trip/data/trip_sessions_api.dart';
import 'package:wayhunter_mobile/features/traveller/active_trip/presentation/active_trip_screen.dart';
import 'package:wayhunter_mobile/features/traveller/planning/data/ai_trip_generator.dart';
import 'package:wayhunter_mobile/features/traveller/planning/data/suggested_trips_api.dart';
import 'package:wayhunter_mobile/features/traveller/planning/data/traveller_discovery_api.dart';
import 'package:wayhunter_mobile/features/traveller/planning/data/trip_plans_api.dart';
import 'package:wayhunter_mobile/features/traveller/planning/domain/traveller_place.dart';
import 'package:wayhunter_mobile/features/traveller/planning/domain/trip_plan.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/ai_trip_planning_screen.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/suggested_trips_screens.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/traveller_discovery_screens.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/traveller_place_picker.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/traveller_screens.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/trip_editor.dart';
import 'package:wayhunter_mobile/shared/domain/models/navigation_refs.dart';

const person1AuthRoute = 'auth.signIn';

Map<String, RouteRegistration<Object?>> person1Routes(
  ValueChanged<ModuleId> selectModule,
) {
  TripInvitationsApi? invitations;
  TripInvitationsApi friends(FoundationServices services) {
    final current = invitations;
    if (current != null && current.belongsTo(services.session)) return current;
    return invitations = TripInvitationsApi(services.api, services.session);
  }

  TripSessionsApi? sessions;
  TripSessionsApi lifecycle(FoundationServices services) {
    final current = sessions;
    if (current != null && current.belongsTo(services.session)) return current;
    return sessions = TripSessionsApi(
      services.api,
      services.session,
      recoveryStore: services.tripRecovery,
      discovery: services.tripSessionDiscovery,
    );
  }

  HomeAdvertisementsApi? homeAdvertisements;
  HomeAdvertisementsApi advertisements(FoundationServices services) {
    final current = homeAdvertisements;
    if (current != null && current.uses(services.api, services.session)) {
      return current;
    }
    return homeAdvertisements = HomeAdvertisementsApi(
      services.api,
      services.session,
    );
  }

  HomeDashboardApi? homeDashboard;
  Object? dashboardBinding;
  Widget authenticatedHome(FoundationServices services) => ListenableBuilder(
    listenable: services.session,
    builder: (_, _) {
      final session = services.session;
      final dashboardEnabled = services.enableHomeDashboardReads;
      final binding = (services.api, session, session.state, dashboardEnabled);
      final api = SessionApi(services.api, session);
      final active = api.isCurrent && !session.currentSessionRejected;
      if (binding != dashboardBinding) {
        dashboardBinding = binding;
        homeDashboard = active && dashboardEnabled
            ? HomeDashboardApi(api)
            : null;
      }
      return HomeScreen(
        key: ValueKey((binding, active)),
        onSelectModule: selectModule,
        dashboardApi: active ? homeDashboard : null,
        profileApi: active && !dashboardEnabled
            ? MyProfileApi(services.api, session)
            : null,
        advertisementsApi: active ? advertisements(services) : null,
      );
    },
  );

  return {
    person1AuthRoute: RouteRegistration<Null>((context, _) {
      final services = FoundationServices.of(context);
      return AuthFlow(
        api: IdentityApi(services.api),
        session: services.session,
      );
    }),
    AppRoutes.home: RouteRegistration<Null>((context, _) {
      final services = _foundation(context);
      return services == null
          ? HomeScreen(onSelectModule: selectModule)
          : authenticatedHome(services);
    }),
    AppRoutes.traveller: RouteRegistration<Null>(
      (_, _) => const TravellerHome(),
    ),
    nearbyPlacesRoute: RouteRegistration<Null>(
      (context, _) => _discovery(
        context,
        (key, services, api) => NearbyPlacesScreen(
          key: key,
          api: api,
          permissions: services.permissions,
          location: services.location,
        ),
      ),
    ),
    travellerWeatherRoute: RouteRegistration<Null>(
      (context, _) => _discovery(
        context,
        (key, services, api) => TravellerWeatherScreen(
          key: key,
          api: api,
          permissions: services.permissions,
          location: services.location,
        ),
      ),
    ),
    createTripRoute: RouteRegistration<Null>(
      (context, _) => _planning(context, (api) => TripEditor(api: api)),
    ),
    aiTripPlanningRoute: RouteRegistration<Null>(
      (context, _) => _withFoundation(
        context,
        (services) => AiTripPlanningScreen(
          session: services.session,
          generator: AiTripGenerator(services.aiTripGenerationSource),
          plans: TripPlansApi(services.api, services.session),
        ),
      ),
    ),
    myTripPlansRoute: RouteRegistration<Null>(
      (context, _) => _planning(context, (api) => MyTripPlans(api: api)),
    ),
    suggestedTripsRoute: RouteRegistration<Null>(
      (context, _) => _suggestedPlanning(
        context,
        (key, api) => SuggestedTripsScreen(key: key, api: api),
      ),
    ),
    suggestedTripDetailsRoute: RouteRegistration<TripPlanRef>(
      (context, trip) => _suggestedPlanning(
        context,
        (key, api) =>
            SuggestedTripDetailsScreen(key: key, api: api, reference: trip),
      ),
      validate: (trip) => isTripPlanId(trip.id),
    ),
    AppRoutes.profile: RouteRegistration<Null>((context, _) {
      final services = _foundation(context);
      return MyProfileScreen(
        avatarApi: services == null
            ? null
            : MyAvatarApi(services.api, services.session),
        api: services == null
            ? null
            : MyProfileApi(services.api, services.session),
        walletReader: services == null
            ? null
            : ApiWalletReader(SessionApi(services.api, services.session)),
        gamesReader: services == null
            ? null
            : ApiGamesReader(SessionApi(services.api, services.session)),
        tripsApi: services == null
            ? null
            : TripPlansApi(services.api, services.session),
        hunterHistory: services == null
            ? null
            : ApiHunterReader(SessionApi(services.api, services.session)),
      );
    }),
    friendsRoute: RouteRegistration<Null>(
      (context, _) => _withFoundation(
        context,
        (services) => FriendsScreen(
          api: friends(services),
          socialApi: UserFollowsApi(services.api, services.session),
        ),
      ),
    ),
    tripFriendsRoute: RouteRegistration<TripPlanRef>(
      (context, trip) => _withFoundation(
        context,
        (services) => FriendsScreen(
          api: friends(services),
          trip: trip,
          socialApi: UserFollowsApi(services.api, services.session),
        ),
      ),
      validate: (trip) => isInvitationGuid(trip.id),
    ),
    settingsRoute: RouteRegistration<Null>(
      (context, _) => _withFoundation(
        context,
        (services) => SettingsScreen(
          permissions: services.permissions,
          notifications: NotificationsApi(services.api, services.session),
          password: MyPasswordApi(services.api, services.session),
        ),
      ),
    ),
    notificationsRoute: RouteRegistration<Null>(
      (context, _) => _withFoundation(
        context,
        (services) => NotificationsScreen(
          api: NotificationsApi(services.api, services.session),
          plans: TripPlansApi(services.api, services.session),
          invitations: friends(services),
        ),
      ),
    ),
    AppRoutes.userProfile: RouteRegistration<UserRef>(
      (_, _) => const WayhunterUnavailableView(
        title: 'User profile unavailable',
        message: 'You can view and edit your own profile from the Profile tab.',
      ),
      validate: (user) => isNavigationId(user.id),
    ),
    AppRoutes.addPlace: RouteRegistration<PlaceRef?>(
      (context, place) => _withFoundation(
        context,
        (services) => TravellerPlacePicker(
          key: ValueKey((services.api, services.session, place?.id)),
          client: services.api,
          session: services.session,
          initialPlaceId: place?.id,
        ),
      ),
      validate: (place) =>
          place == null ||
          (place.source == PlaceSource.externalProvider &&
              TravellerPlace.isValidProviderId(place.id)),
    ),
    travellerPlaceDetailsRoute: RouteRegistration<PlaceRef>(
      (context, place) => _withFoundation(
        context,
        (services) => TravellerPlacePicker(
          key: ValueKey((services.api, services.session, place.id)),
          client: services.api,
          session: services.session,
          initialPlaceId: place.id,
          canSelectStop: false,
        ),
      ),
      validate: (place) =>
          place.source == PlaceSource.externalProvider &&
          TravellerPlace.isValidProviderId(place.id),
    ),
    AppRoutes.tripPlan: RouteRegistration<TripPlanRef>(
      (context, plan) => _withFoundation(context, (services) {
        final sessions = lifecycle(services);
        return SavedTripDetails(
          key: sessions.discoveryEnabled ? ValueKey((sessions, plan.id)) : null,
          api: TripPlansApi(services.api, services.session),
          reference: plan,
          sessions: sessions,
        );
      }),
      validate: (plan) => isTripPlanId(plan.id),
    ),
    AppRoutes.activeTrip: RouteRegistration<ActiveTripArgs>(
      (context, args) => _withFoundation(
        context,
        (services) => ActiveTripScreen(
          reference: args,
          plans: TripPlansApi(services.api, services.session),
          sessions: lifecycle(services),
          hazards: TripHazardsApi(services.api, services.session),
        ),
      ),
      validate: (trip) =>
          isTripPlanId(trip.plan.id) && isTripPlanId(trip.session.id),
    ),
    tripSafetyRoute: RouteRegistration<TripPlanRef>(
      (context, plan) => _withFoundation(
        context,
        (services) => TripSafetyScreen(
          plan: plan,
          api: TripHazardsApi(services.api, services.session),
        ),
      ),
      validate: (plan) => isTripPlanId(plan.id),
    ),
    tripHazardDetailsRoute: RouteRegistration<HazardDetailsArgs>(
      (context, args) =>
          _withFoundation(context, (_) => TripHazardDetailsScreen(args: args)),
      validate: (args) =>
          isTripPlanId(args.plan.id) && isTripPlanId(args.warning.id),
    ),
    tripMemoriesRoute: RouteRegistration<TripPlanRef>(
      (context, plan) => _memories(
        context,
        (key, _, api) => TripMemoriesScreen(key: key, plan: plan, api: api),
      ),
      validate: (plan) => isTripPlanId(plan.id),
    ),
    tripMemoryCreateRoute: RouteRegistration<TripPlanRef>(
      (context, plan) => _memories(
        context,
        (key, services, api) => TripMemoryCreateScreen(
          key: key,
          plan: plan,
          recovery: TripMemoryCreateRecovery(api, services.memoryRecovery),
          plans: TripPlansApi(services.api, services.session),
        ),
      ),
      validate: (plan) => isTripPlanId(plan.id),
    ),
    tripMemoryDetailsRoute: RouteRegistration<TripMemoryDetailsArgs>(
      (context, args) => _memories(
        context,
        (key, _, api) =>
            TripMemoryDetailsScreen(key: key, args: args, api: api),
      ),
      validate: (args) =>
          isTripPlanId(args.plan.id) && isTripPlanId(args.memoryId),
    ),
  };
}

Widget _planning(BuildContext context, Widget Function(TripPlansApi) builder) =>
    _withFoundation(
      context,
      (services) => builder(TripPlansApi(services.api, services.session)),
    );

Widget _discovery(
  BuildContext context,
  Widget Function(Key, FoundationServices, TravellerDiscoveryApi) builder,
) => _withFoundation(
  context,
  (services) => ListenableBuilder(
    listenable: services.session,
    builder: (_, _) {
      final api = TravellerDiscoveryApi(services.api, services.session);
      if (!api.isCurrent) {
        return const WayhunterUnavailableView(
          title: 'Session expired',
          message: 'Sign in again to access this service.',
        );
      }
      return builder(
        ValueKey((
          services.session.state,
          services.api,
          services.permissions,
          services.location,
        )),
        services,
        api,
      );
    },
  ),
);

Widget _memories(
  BuildContext context,
  Widget Function(Key, FoundationServices, TripMemoriesApi) builder,
) => _withFoundation(
  context,
  (services) => ListenableBuilder(
    listenable: services.session,
    builder: (_, _) {
      final api = TripMemoriesApi(services.api, services.session);
      if (!api.isCurrentAccount) {
        return const WayhunterUnavailableView(title: 'Session expired');
      }
      return builder(
        ValueKey((
          services.session.state,
          services.api,
          services.memoryRecovery,
        )),
        services,
        api,
      );
    },
  ),
);

Widget _suggestedPlanning(
  BuildContext context,
  Widget Function(Key, SuggestedTripsApi) builder,
) => _withFoundation(
  context,
  (services) => ListenableBuilder(
    listenable: services.session,
    builder: (_, _) {
      final sessionApi = SessionApi(services.api, services.session);
      if (!sessionApi.isCurrent) return const WayhunterUnavailableView();
      return builder(
        ValueKey((services.session.state, services.api)),
        SuggestedTripsApi(sessionApi),
      );
    },
  ),
);

Widget _withFoundation(
  BuildContext context,
  Widget Function(FoundationServices) builder,
) {
  final services = _foundation(context);
  if (services == null) return const WayhunterUnavailableView();
  return builder(services);
}

FoundationServices? _foundation(BuildContext context) =>
    context.dependOnInheritedWidgetOfExactType<FoundationServices>();
