import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:wayhunter_mobile/app/router/app_routes.dart';
import 'package:wayhunter_mobile/app/wayhunter_module.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/theme/wayhunter_tokens.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_controls.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_page.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_states.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_surface.dart';
import 'package:wayhunter_mobile/features/advertisements/data/home_advertisements_api.dart';
import 'package:wayhunter_mobile/features/advertisements/presentation/home_banner.dart';
import 'package:wayhunter_mobile/features/home/data/home_dashboard_api.dart';
import 'package:wayhunter_mobile/features/home/domain/home_dashboard.dart';
import 'package:wayhunter_mobile/features/home/presentation/views/home_dashboard_summary.dart';
import 'package:wayhunter_mobile/features/profile/data/my_profile_api.dart';
import 'package:wayhunter_mobile/features/profile/presentation/account_read_panel.dart';
import 'package:wayhunter_mobile/features/notifications/presentation/notifications_screen.dart';

Future<bool> _openAdvertisement(Uri url) =>
    launchUrl(url, mode: LaunchMode.externalApplication);

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.onSelectModule,
    this.profileApi,
    this.advertisementsApi,
    this.dashboardApi,
  });

  final MyProfileApi? profileApi;
  final HomeAdvertisementsApi? advertisementsApi;
  final HomeDashboardApi? dashboardApi;
  final ValueChanged<ModuleId> onSelectModule;

  static const scenicAsset =
      'assets/images/backgrounds/wayhunter_auth_home_bg.png';

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late Future<AsyncSnapshot<HomeDashboard>>? _dashboard = _loadDashboard();

  @override
  void didUpdateWidget(HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.dashboardApi, widget.dashboardApi)) {
      _dashboard = _loadDashboard();
    }
  }

  Future<AsyncSnapshot<HomeDashboard>>? _loadDashboard() {
    final api = widget.dashboardApi;
    return api == null ? null : _readDashboard(api);
  }

  Future<AsyncSnapshot<HomeDashboard>> _readDashboard(
    HomeDashboardApi api,
  ) async {
    try {
      return AsyncSnapshot.withData(ConnectionState.done, await api.read());
    } catch (error, stack) {
      return AsyncSnapshot.withError(ConnectionState.done, error, stack);
    }
  }

  void _retryDashboard() {
    setState(() {
      _dashboard = _loadDashboard();
    });
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      const ColoredBox(color: Color(0xFF0A1420)),
      Image.asset(
        HomeScreen.scenicAsset,
        alignment: Alignment.topCenter,
        fit: BoxFit.cover,
        semanticLabel: 'WAYHUNTER',
      ),
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.transparent, Color(0xC9082029)],
            stops: [0.25, 1],
          ),
        ),
      ),
      SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            key: const PageStorageKey<String>('wayhunter-home-scroll'),
            padding: EdgeInsets.fromLTRB(
              WayhunterLayout.pagePadding,
              (constraints.maxHeight - 320).clamp(
                64.0,
                (constraints.maxHeight * .35).clamp(96.0, 300.0),
              ),
              WayhunterLayout.pagePadding,
              WayhunterLayout.pagePadding + WayhunterLayout.medium,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: WayhunterLayout.contentWidth,
                ),
                child: _dashboard == null
                    ? _panel(context)
                    : FutureBuilder<AsyncSnapshot<HomeDashboard>>(
                        future: _dashboard,
                        builder: (context, response) => _panel(
                          context,
                          dashboard:
                              response.connectionState == ConnectionState.done
                              ? response.data
                              : null,
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    ],
  );

  Widget _panel(
    BuildContext context, {
    AsyncSnapshot<HomeDashboard>? dashboard,
  }) {
    final ads = widget.advertisementsApi;
    final projection = dashboard?.data;
    final error = dashboard?.error;
    final useBannerRead =
        widget.dashboardApi == null ||
        (error is ApiException &&
            const {
              ApiError.network,
              ApiError.timeout,
              ApiError.unavailable,
              ApiError.server,
              ApiError.notFound,
            }.contains(error.kind));
    return WayhunterSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.dashboardApi != null)
            if (projection != null)
              _HomeProfileHeader(
                displayName: projection.profile.displayName,
                bio: projection.profile.bio,
              )
            else if (error != null)
              _dashboardError(error)
            else
              const WayhunterLoadingView(label: 'Loading Home dashboard')
          else if (widget.profileApi case final profile?)
            AccountReadPanel<MyProfile?>(
              label: 'profile',
              load: profile.read,
              content: (owner) => owner == null
                  ? const Text('Profile details unavailable')
                  : _HomeProfileHeader(
                      displayName: owner.displayName,
                      avatarUrl: owner.avatarUrl,
                    ),
            ),
          const WayhunterHeader(title: 'Choose a module'),
          for (final module in ModuleId.values) ...[
            const SizedBox(height: WayhunterLayout.medium),
            _ModuleTile(
              module: module,
              onTap: () => widget.onSelectModule(module),
            ),
          ],
          if (widget.profileApi != null || widget.dashboardApi != null) ...[
            const SizedBox(height: WayhunterLayout.medium),
            Wrap(
              spacing: 8,
              children: [
                TextButton.icon(
                  icon: const Icon(Icons.person_outline),
                  label: const Text('My profile'),
                  onPressed: () =>
                      const AppDestination(AppRoutes.profile).open(context),
                ),
                TextButton.icon(
                  icon: const Icon(Icons.notifications_outlined),
                  label: const Text('Notifications'),
                  onPressed: () =>
                      const AppDestination(notificationsRoute).open(context),
                ),
              ],
            ),
          ],
          if (projection != null) ...[
            HomeBanner(
              key: const ValueKey(HomeAdvertisementPlacement.homeBanner),
              advertisements: projection.homeBanners,
              loadAdvertisements: ads?.read,
              openDestination: _openAdvertisement,
            ),
            const SizedBox(height: WayhunterLayout.medium),
            HomeDashboardSummary(dashboard: projection),
            const SizedBox(height: WayhunterLayout.medium),
            HomeBanner(
              key: const ValueKey(HomeAdvertisementPlacement.sponsoredPoi),
              placement: HomeAdvertisementPlacement.sponsoredPoi,
              advertisements: projection.sponsoredPlaces,
              loadAdvertisements: ads?.readSponsored,
              openDestination: _openAdvertisement,
            ),
          ] else if (ads != null && useBannerRead)
            AccountReadPanel<List<HomeAdvertisement>>(
              label: 'advertisements',
              load: ads.read,
              content: (eligible) => HomeBanner(
                advertisements: eligible,
                loadAdvertisements: ads.read,
                openDestination: _openAdvertisement,
              ),
            ),
        ],
      ),
    );
  }

  Widget _dashboardError(Object error) => switch (error) {
    ApiException(kind: ApiError.unauthorized) => const WayhunterUnavailableView(
      title: 'Session expired',
      message: 'Sign in again to access the Home dashboard.',
    ),
    ApiException(kind: ApiError.forbidden) => const WayhunterUnavailableView(
      title: 'Home dashboard access denied',
    ),
    ApiException(
      kind: ApiError.unavailable || ApiError.server || ApiError.notFound,
    ) =>
      WayhunterUnavailableView(
        title: 'Home dashboard unavailable',
        action: WayhunterButton.secondary(
          label: 'Retry',
          onPressed: _retryDashboard,
        ),
      ),
    _ => WayhunterErrorView(
      title: 'Could not load Home dashboard',
      message:
          error is ApiException &&
              (error.kind == ApiError.network || error.kind == ApiError.timeout)
          ? 'Check your connection and try again.'
          : 'The server returned unexpected dashboard data.',
      onRetry: _retryDashboard,
    ),
  };
}

class _HomeProfileHeader extends StatelessWidget {
  const _HomeProfileHeader({
    required this.displayName,
    this.avatarUrl,
    this.bio,
  });

  final String displayName;
  final Uri? avatarUrl;
  final String? bio;

  @override
  Widget build(BuildContext context) {
    const fallback = CircleAvatar(
      backgroundColor: WayhunterColors.surface,
      foregroundColor: WayhunterColors.ink,
      child: Icon(Icons.person_outline),
    );
    final url = safePublicHttpsUrl(avatarUrl?.toString());
    return Row(
      children: [
        SizedBox.square(
          dimension: WayhunterLayout.minimumTap,
          child: ClipOval(
            child: url == null
                ? fallback
                : Image.network(
                    url.toString(),
                    fit: BoxFit.cover,
                    excludeFromSemantics: true,
                    frameBuilder: (_, child, frame, _) =>
                        frame == null ? fallback : child,
                    errorBuilder: (_, _, _) => fallback,
                  ),
          ),
        ),
        const SizedBox(width: WayhunterLayout.medium),
        Expanded(
          child: WayhunterHeader(
            title: 'Hello, $displayName',
            subtitle: bio?.trim().isNotEmpty == true ? bio : null,
          ),
        ),
      ],
    );
  }
}

class _ModuleTile extends StatelessWidget {
  const _ModuleTile({required this.module, required this.onTap});
  final ModuleId module;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ink = WayhunterColors.moduleInk(module);
    return WayhunterSurfaceCard(
      padding: EdgeInsets.zero,
      child: ListTile(
        minTileHeight: 56,
        leading: CircleAvatar(
          backgroundColor: WayhunterColors.moduleAccent(
            module,
          ).withValues(alpha: .24),
          foregroundColor: ink,
          child: Icon(switch (module) {
            ModuleId.traveler => Icons.explore_outlined,
            ModuleId.hunter => Icons.place_outlined,
            ModuleId.game => Icons.sports_esports_outlined,
          }),
        ),
        title: Text(
          module.title,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        trailing: Icon(Icons.chevron_right, color: ink),
        onTap: onTap,
      ),
    );
  }
}
