import 'package:wayhunter_mobile/app/navigation/wayhunter_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wayhunter_mobile/app/router/app_routes.dart';
import 'package:wayhunter_mobile/app/wayhunter_app.dart';
import 'package:wayhunter_mobile/features/home/presentation/views/home_screen.dart';
import 'package:wayhunter_mobile/shared/domain/models/navigation_refs.dart';

void main() {
  test('navigation IDs accept opaque IDs and reject unsafe strings', () {
    expect(isNavigationId('provider:place_42-v1.0'), isTrue);
    expect(isNavigationId('8f213ede-514e-468a-84b5-49833a302aa2'), isTrue);
    for (final value in [
      '',
      'a/b',
      '../place',
      ' x',
      'a\n',
      'a?key=2',
      'x' * 256,
    ]) {
      expect(isNavigationId(value), isFalse, reason: value);
    }
  });

  test('shared destinations carry typed arguments and stable names', () {
    const trip = ActiveTripArgs(
      plan: TripPlanRef('plan-12'),
      session: TripSessionRef('session-23'),
    );
    const destination = AppDestination.activeTrip(trip);
    expect(destination.name, 'traveller.activeTrip');
    expect(destination.arguments, same(trip));
    expect(AppRoutes.moduleHome(ModuleId.game), 'games.home');
  });

  testWidgets('startup has compact navigation and all module choices', (
    tester,
  ) async {
    await tester.pumpWidget(const WayhunterApp());
    await tester.pumpAndSettle();

    final nav = tester.widget<WayhunterAnimatedNavigationBar>(
      find.byType(WayhunterAnimatedNavigationBar),
    );

    expect(nav.labels, ['Home', 'Profile']);
    expect(nav.selectedIndex, 0);
    expect(find.text('Leaderboard'), findsNothing);

    for (final module in ['traveler', 'hunter', 'game']) {
      final card = find.byKey(ValueKey('home-module-$module'));
      expect(card, findsOneWidget);
      expect(card.hitTestable(), findsOneWidget);
    }

    expect(tester.takeException(), isNull);
  });

  testWidgets('leaderboard follows all three Home module choices', (
    tester,
  ) async {
    await tester.pumpWidget(const WayhunterApp());
    await tester.pumpAndSettle();

    for (final (module, category) in [
      ('traveler', 'Traveller'),
      ('hunter', 'Hunter'),
      ('game', 'Game'),
    ]) {
      final card = find.byKey(ValueKey('home-module-$module'));

      await tester.ensureVisible(card);
      expect(card.hitTestable(), findsOneWidget);
      await tester.tap(card);
      await tester.pumpAndSettle();

      final nav = tester.widget<WayhunterAnimatedNavigationBar>(
        find.byType(WayhunterAnimatedNavigationBar),
      );

      expect(nav.selectedIndex, 1);
      expect(nav.labels, hasLength(4));

      final leaderboard = find.descendant(
        of: find.byType(WayhunterAnimatedNavigationBar),
        matching: find.text('Leaderboard'),
      );

      expect(leaderboard.hitTestable(), findsOneWidget);
      await tester.tap(leaderboard);
      await tester.pumpAndSettle();

      expect(find.text('$category rankings'), findsOneWidget);
      expect(find.text('Rankings unavailable'), findsOneWidget);

      expect(
        tester
            .widget<WayhunterAnimatedNavigationBar>(
              find.byType(WayhunterAnimatedNavigationBar),
            )
            .selectedIndex,
        2,
      );

      await tester.tap(
        find.descendant(
          of: find.byType(WayhunterAnimatedNavigationBar),
          matching: find.text('Home'),
        ),
      );

      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);
    }
  });

  testWidgets('compact Home modules remain accessible after switching tabs', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 450);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const WayhunterApp());
    await tester.pumpAndSettle();

    for (final module in ['traveler', 'hunter', 'game']) {
      final card = find.byKey(ValueKey('home-module-$module'));
      expect(card.hitTestable(), findsOneWidget);
    }

    await tester.tap(find.byKey(const ValueKey('home-module-game')));
    await tester.pumpAndSettle();

    expect(find.text('Game Zone'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(WayhunterAnimatedNavigationBar),
        matching: find.text('Home'),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.byType(HomeScreen), findsOneWidget);

    for (final module in ['traveler', 'hunter', 'game']) {
      final card = find.byKey(ValueKey('home-module-$module'));
      expect(card.hitTestable(), findsOneWidget);
    }

    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Profile opens Person 2 destinations and Back returns to Profile',
    (tester) async {
      await tester.pumpWidget(const WayhunterApp());
      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('View Wallet'));
      await tester.pumpAndSettle();
      expect(find.text('Wallet'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('My Profile'), findsOneWidget);
    },
  );

  testWidgets(
    'unknown routes, wrong types, and invalid IDs show a safe fallback',
    (tester) async {
      await tester.pumpWidget(const WayhunterApp());
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      final invalid = <(String, Object?)>[
        ('unknown.route', null),
        (AppRoutes.addPlace, 'place-1'),
        (
          AppRoutes.addPlace,
          const PlaceRef('a/b', source: PlaceSource.externalProvider),
        ),
        (AppRoutes.leaderboard, null),
        (AppRoutes.userProfile, const UserRef('')),
        (AppRoutes.tripPlan, const TripPlanRef('../plan')),
        (
          AppRoutes.activeTrip,
          const ActiveTripArgs(
            plan: TripPlanRef('ok'),
            session: TripSessionRef(' '),
          ),
        ),
        (AppRoutes.wallet, const UserRef('unexpected')),
      ];
      for (final (name, arguments) in invalid) {
        navigator.pushNamed<void>(name, arguments: arguments);
        await tester.pumpAndSettle();
        expect(find.text('This destination is unavailable.'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }
    },
  );
}
