import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:wayhunter_mobile/app/navigation/wayhunter_shell.dart';
import 'package:wayhunter_mobile/app/router/app_router.dart';
import 'package:wayhunter_mobile/app/router/app_routes.dart';
import 'package:wayhunter_mobile/app/wayhunter_module.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/theme/wayhunter_theme.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_page.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_states.dart';
import 'package:wayhunter_mobile/features/auth/presentation/views/otp_verification_screen.dart';
import 'package:wayhunter_mobile/features/auth/presentation/views/register_screen.dart';
import 'package:wayhunter_mobile/features/auth/presentation/views/sign_in_screen.dart';
import 'package:wayhunter_mobile/features/games/presentation/game_navigation.dart';
import 'package:wayhunter_mobile/features/hunter/presentation/hunter_screens.dart';
import 'package:wayhunter_mobile/features/notifications/presentation/notifications_screen.dart';

void main() {
  if (!kDebugMode || appFlavor != 'preview') return;
  runApp(const UiPreviewApp());
}

class UiPreviewApp extends StatefulWidget {
  const UiPreviewApp({super.key});

  @override
  State<UiPreviewApp> createState() => _UiPreviewAppState();
}

class _UiPreviewAppState extends State<UiPreviewApp> {
  static const _menu = 'preview.menu';
  static const _signIn = 'preview.signIn';
  static const _register = 'preview.register';
  static const _otp = 'preview.otp';
  static const _recovery = 'preview.recovery';

  // These routes support the standalone shell without FoundationServices.
  static const _localRoutes = {
    AppRoutes.wallet,
    AppRoutes.leaderboard,
    AppRoutes.myHunts,
    AppRoutes.myGames,
    hunterAddNewPlaceRoute,
    createGameRoute,
    playGameRoute,
  };

  final _navigator = GlobalKey<NavigatorState>();
  ModuleId? _module;
  int _tab = 0;
  late final _router = AppRouter((module) {
    setState(() {
      _module = module;
      _tab = 1;
    });
  });

  void _open(String route) => _navigator.currentState!.pushNamed<void>(route);

  Future<void> _authUnavailable() async =>
      throw const ApiException(ApiError.unavailable);

  Route<dynamic> _route(RouteSettings settings) {
    if (_localRoutes.contains(settings.name)) {
      return _router.onGenerateRoute(settings);
    }
    return MaterialPageRoute<void>(
      settings: settings,
      builder: (_) => switch (settings.name) {
        _menu => WayhunterPageScaffold(
          appBar: AppBar(title: const Text('Preview screens')),
          body: ListView(
            children: [
              for (final (label, route) in const [
                ('Sign In', _signIn),
                ('OTP form', _otp),
                ('Active Trip', AppRoutes.activeTrip),
                ('Notifications', notificationsRoute),
                ('Wallet', AppRoutes.wallet),
              ])
                ListTile(
                  title: Text(label),
                  onTap: () => _navigator.currentState!
                      .pushReplacementNamed<void, void>(route),
                ),
            ],
          ),
        ),
        _register => RegisterScreen(
          onSubmit: (_, _, _, _) => _authUnavailable(),
        ),
        _otp => const OtpVerificationScreen(email: 'preview@example.invalid'),
        _signIn => WayhunterPageScaffold(
          appBar: AppBar(),
          body: SignInScreen(
            notice: 'Use sample text only. Sign-in is unavailable in preview.',
            onSignIn: (_, _) => _authUnavailable(),
            onSignedIn: () {},
            onRegister: () => _open(_register),
            onForgotPassword: () => _open(_recovery),
          ),
        ),
        _ => WayhunterPageScaffold(
          appBar: AppBar(),
          body: WayhunterUnavailableView(
            title: switch (settings.name) {
              _recovery => 'Password recovery unavailable',
              AppRoutes.activeTrip => 'Active Trip unavailable',
              notificationsRoute => 'Notifications unavailable',
              _ => 'Unavailable in UI preview',
            },
            message: 'This screen requires a connected service or account.',
          ),
        ),
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!kDebugMode) return const SizedBox.shrink();
    return MaterialApp(
      title: 'Wayhunter UI Preview',
      theme: WayhunterTheme.light,
      debugShowCheckedModeBanner: false,
      navigatorKey: _navigator,
      initialRoute: Navigator.defaultRouteName,
      onGenerateRoute: _route,
      home: WayhunterShell(
        router: _router,
        module: _module,
        tab: _tab,
        onSelectTab: (tab) => setState(() {
          _tab = tab == 1 && _module == null ? 0 : tab;
        }),
      ),
      builder: (context, child) => Column(
        children: [
          Material(
            color: Theme.of(context).colorScheme.secondaryContainer,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsetsDirectional.only(start: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'UI PREVIEW — NO BACKEND',
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                    ),
                    Semantics(
                      label: 'Preview screens',
                      child: IconButton(
                        onPressed: () => _open(_menu),
                        icon: const Icon(Icons.list_alt),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: child!,
            ),
          ),
        ],
      ),
    );
  }
}
