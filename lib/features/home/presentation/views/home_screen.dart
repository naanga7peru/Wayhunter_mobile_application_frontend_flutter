import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_royal_gold.dart';
import 'package:wayhunter_mobile/app/router/app_routes.dart';
import 'package:wayhunter_mobile/app/wayhunter_module.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_controls.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_states.dart';
import 'package:wayhunter_mobile/features/advertisements/data/home_advertisements_api.dart';
import 'package:wayhunter_mobile/features/auth/presentation/auth_visuals.dart';
import 'package:wayhunter_mobile/features/home/data/home_dashboard_api.dart';
import 'package:wayhunter_mobile/features/home/domain/home_dashboard.dart';
import 'package:wayhunter_mobile/features/notifications/presentation/notifications_screen.dart';
import 'package:wayhunter_mobile/features/profile/data/my_profile_api.dart';
import 'package:wayhunter_mobile/features/profile/presentation/account_read_panel.dart';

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

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  late Future<AsyncSnapshot<HomeDashboard>>? _dashboard = _loadDashboard();

  List<HomeAdvertisement> _advertisements = [];

  Timer? _refreshTimer;

  bool _loadingAds = false;
  bool _resumed = true;

  int _sourceVersion = 0;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addObserver(this);

    _resumed =
        (WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed) ==
        AppLifecycleState.resumed;

    _startAdvertisementRefresh();
  }

  @override
  void didUpdateWidget(HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (!identical(oldWidget.dashboardApi, widget.dashboardApi)) {
      _dashboard = _loadDashboard();
    }

    if (!identical(oldWidget.advertisementsApi, widget.advertisementsApi)) {
      _sourceVersion++;

      _advertisements = [];

      _startAdvertisementRefresh();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resumed = state == AppLifecycleState.resumed;

    if (_resumed) {
      _startAdvertisementRefresh();
    } else {
      _refreshTimer?.cancel();
      _refreshTimer = null;
    }
  }

  // ===================================================
  // REAL HOME BANNER ADVERTISEMENTS
  // ===================================================

  void _startAdvertisementRefresh() {
    _refreshTimer?.cancel();

    if (!_resumed || widget.advertisementsApi == null) {
      return;
    }

    unawaited(_refreshAdvertisements());

    _refreshTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (!mounted || !_resumed) return;

      if (ModalRoute.isCurrentOf(context) == false) {
        return;
      }

      unawaited(_refreshAdvertisements());
    });
  }

  Future<void> _refreshAdvertisements() async {
    final api = widget.advertisementsApi;

    if (api == null || _loadingAds || !_resumed) {
      return;
    }

    _loadingAds = true;

    final version = _sourceVersion;

    try {
      // HomeBanner placement, not SponsoredPoi.
      final result = await api.read();

      if (!mounted || version != _sourceVersion) {
        return;
      }

      final now = DateTime.now().toUtc();

      final active = result
          .where((ad) {
            return !ad.startAtUtc.isAfter(now) && ad.endAtUtc.isAfter(now);
          })
          .toList(growable: false);

      setState(() {
        _advertisements = active;
      });
    } catch (error) {
      if (!mounted || version != _sourceVersion) {
        return;
      }

      // Do not keep account-specific ads after
      // an authentication failure.
      if (error is ApiException &&
          (error.kind == ApiError.unauthorized ||
              error.kind == ApiError.forbidden)) {
        setState(() {
          _advertisements = [];
        });
      } else {
        final now = DateTime.now().toUtc();

        setState(() {
          _advertisements = _advertisements
              .where((ad) => ad.endAtUtc.isAfter(now))
              .toList(growable: false);
        });
      }
    } finally {
      _loadingAds = false;
    }
  }

  // ===================================================
  // EXISTING HOME DASHBOARD
  // ===================================================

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

  Future<void> _openModulePicker(BuildContext context) async {
    final module = await showModalBottomSheet<ModuleId>(
      context: context,
      backgroundColor: Colors.white,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'Choose your adventure',
                style: TextStyle(
                  color: AuthBlue.navy,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            for (final module in ModuleId.values)
              ListTile(
                leading: Icon(switch (module) {
                  ModuleId.traveler => Icons.hiking,
                  ModuleId.hunter => Icons.explore_outlined,
                  ModuleId.game => Icons.sports_esports_outlined,
                }, color: AuthBlue.blue),
                title: Text(module.title),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.pop(sheetContext, module),
              ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );

    if (!mounted) return;

    if (module != null) {
      widget.onSelectModule(module);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _refreshTimer?.cancel();

    super.dispose();
  }

  // ===================================================
  // NO-SCROLL RESPONSIVE HOME SCREEN
  // ===================================================

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: Theme.of(context).copyWith(
        colorScheme: ColorScheme.fromSeed(seedColor: AuthBlue.blue).copyWith(
          primary: AuthBlue.blue,
          surface: Colors.white,
          onSurface: AuthBlue.navy,
        ),
      ),

      child: AuthBlueBackground(
        child: SafeArea(
          bottom: false,

          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 7, 12, 7),

            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),

                child: LayoutBuilder(
                  builder: (context, constraints) {
                    return SizedBox(
                      width: constraints.maxWidth,
                      height: constraints.maxHeight,

                      child: _dashboard == null
                          ? _panel(context)
                          : FutureBuilder<AsyncSnapshot<HomeDashboard>>(
                              future: _dashboard,
                              builder: (context, response) => _panel(
                                context,
                                dashboard:
                                    response.connectionState ==
                                        ConnectionState.done
                                    ? response.data
                                    : null,
                              ),
                            ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _panel(
    BuildContext context, {
    AsyncSnapshot<HomeDashboard>? dashboard,
  }) {
    final projection = dashboard?.data;
    final error = dashboard?.error;

    final now = DateTime.now().toUtc();

    final ads = _advertisements
        .where((ad) => !ad.startAtUtc.isAfter(now) && ad.endAtUtc.isAfter(now))
        .toList(growable: false);

    final hasProfile = widget.dashboardApi != null || widget.profileApi != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,

      children: [
        if (hasProfile) ...[
          Expanded(
            flex: 12,

            child: _profileSection(context, projection, error),
          ),

          const SizedBox(height: 6),
        ],

        // Official floating logo.
        const Expanded(flex: 22, child: _HomeBrandHero()),

        const SizedBox(height: 6),

        // Only real active admin advertisements.
        if (ads.isNotEmpty) ...[
          Expanded(
            flex: 22,

            child: _AdvertisementCarousel(advertisements: ads),
          ),

          const SizedBox(height: 7),
        ],

        const SizedBox(
          height: 25,

          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Choose your adventure',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AuthBlue.navy,
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              Icon(Icons.explore_outlined, color: AuthBlue.darkGold, size: 21),
            ],
          ),
        ),

        const SizedBox(height: 5),

        // Three fixed module cards.
        // No shine animation.
        for (final module in ModuleId.values) ...[
          Expanded(
            flex: 18,

            child: _ModuleTile(
              module: module,

              onTap: () => widget.onSelectModule(module),
            ),
          ),

          const SizedBox(height: 7),
        ],
      ],
    );
  }

  Widget _profileSection(
    BuildContext context,
    HomeDashboard? projection,
    Object? error,
  ) {
    if (widget.dashboardApi != null) {
      if (projection != null) {
        return _HomeProfileHeader(
          displayName: projection.profile.displayName,

          onSearch: () => _openModulePicker(context),

          onNotifications: () =>
              const AppDestination(notificationsRoute).open(context),
        );
      }

      if (error != null) {
        return FittedBox(
          fit: BoxFit.scaleDown,
          child: SizedBox(width: 320, child: _dashboardError(error)),
        );
      }

      return const Center(
        child: WayhunterLoadingView(label: 'Loading Home dashboard'),
      );
    }

    if (widget.profileApi case final profile?) {
      return AccountReadPanel<MyProfile?>(
        label: 'profile',
        load: profile.read,

        content: (owner) => owner == null
            ? const Center(child: Text('Profile details unavailable'))
            : _HomeProfileHeader(
                displayName: owner.displayName,

                avatarUrl: owner.avatarUrl,

                onSearch: () => _openModulePicker(context),

                onNotifications: () =>
                    const AppDestination(notificationsRoute).open(context),
              ),
      );
    }

    return const SizedBox.shrink();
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

// =====================================================
// PREMIUM GLASS PROFILE HEADER
// =====================================================

class _HomeProfileHeader extends StatelessWidget {
  const _HomeProfileHeader({
    required this.displayName,
    required this.onSearch,
    required this.onNotifications,
    this.avatarUrl,
  });

  final String displayName;
  final VoidCallback onSearch;
  final VoidCallback onNotifications;
  final Uri? avatarUrl;

  @override
  Widget build(BuildContext context) {
    return RoyalGoldEffect(
      mode: RoyalGoldMode.frame,
      child: _buildImperialHeader(context),
    );
  }

  Widget _buildImperialHeader(BuildContext context) {
    const fallback = CircleAvatar(
      backgroundColor: Color(0xFFF0F8FF),
      foregroundColor: AuthBlue.blue,
      child: Icon(Icons.person_outline_rounded, size: 23),
    );

    final url = safePublicHttpsUrl(avatarUrl?.toString());

    return Container(
      decoration: BoxDecoration(
        borderRadius: ImperialDesign.cardRadius,
        color: Colors.white,
        border: Border.all(color: ImperialDesign.sapphire, width: 1.2),
        boxShadow: const [
          BoxShadow(
            color: Color(0x2206469C),
            blurRadius: 15,
            offset: Offset(0, 5),
          ),
          BoxShadow(
            color: Color(0x14314F70),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: ImperialDesign.cardRadius,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(painter: _ChampagneHeaderPainter()),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final avatarSize = math.min(46.0, constraints.maxHeight);

                  final buttonSize = math.min(40.0, constraints.maxHeight);

                  return Row(
                    children: [
                      Container(
                        width: avatarSize,
                        height: avatarSize,
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              AuthBlue.lightGold,
                              AuthBlue.gold,
                              AuthBlue.darkGold,
                            ],
                          ),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x25438CD5),
                              blurRadius: 8,
                              spreadRadius: 1,
                            ),
                          ],
                        ),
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

                      const SizedBox(width: 10),

                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'Hi, $displayName',
                                    style: const TextStyle(
                                      color: AuthBlue.navy,
                                      fontSize: 21,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: -0.5,
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                  const Icon(
                                    Icons.auto_awesome_rounded,
                                    color: AuthBlue.darkGold,
                                    size: 14,
                                  ),
                                ],
                              ),

                              const SizedBox(height: 4),

                              const Text(
                                'Ready for a new adventure?',
                                style: TextStyle(
                                  color: Color(0xFF536B7A),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),

                              const SizedBox(height: 5),

                              Container(
                                width: 64,
                                height: 2,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(5),
                                  gradient: const LinearGradient(
                                    colors: [
                                      AuthBlue.darkGold,
                                      AuthBlue.lightGold,
                                      Colors.transparent,
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(width: 6),

                      _HomeHeaderIcon(
                        size: buttonSize,
                        icon: Icons.search_rounded,
                        tooltip: 'Explore modules',
                        onPressed: onSearch,
                      ),

                      const SizedBox(width: 6),

                      _HomeHeaderIcon(
                        size: buttonSize,
                        icon: Icons.notifications_none_rounded,
                        tooltip: 'Notifications',
                        onPressed: onNotifications,
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// =====================================================
// CHAMPAGNE GLASS ACTION BUTTONS
// =====================================================

class _HomeHeaderIcon extends StatelessWidget {
  const _HomeHeaderIcon({
    required this.size,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final double size;
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final notification = icon == Icons.notifications_none_rounded;

    final iconColor = notification ? AuthBlue.darkGold : AuthBlue.blue;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(13),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: notification
              ? const [Colors.white, Color(0xFFFFF0CD)]
              : const [Colors.white, Color(0xFFE4F4FF)],
        ),
        border: Border.all(color: const Color(0x88D4AF37), width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x12314F70),
            blurRadius: 6,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: IconButton(
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(),
          tooltip: tooltip,
          onPressed: onPressed,
          style: IconButton.styleFrom(
            foregroundColor: iconColor,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(13),
            ),
          ),
          icon: Icon(icon, size: math.min(23.0, size * 0.56)),
        ),
      ),
    );
  }
}

// =====================================================
// STATIC LUXURY GOLD DETAILS
// =====================================================

class _ChampagneHeaderPainter extends CustomPainter {
  const _ChampagneHeaderPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final linePaint = Paint()
      ..color = AuthBlue.gold.withValues(alpha: 0.32)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;

    for (int i = 0; i < 3; i++) {
      final offset = i * 5.0;

      final path = Path()
        ..moveTo(w * 0.25, h + offset)
        ..cubicTo(
          w * 0.50,
          h * 0.60 + offset,
          w * 0.82,
          h * 0.30 + offset,
          w + 5,
          -6 + offset,
        );

      canvas.drawPath(path, linePaint);
    }

    final sparklePaint = Paint()
      ..color = AuthBlue.gold.withValues(alpha: 0.65)
      ..strokeWidth = 1.1
      ..strokeCap = StrokeCap.round;

    for (final point in [
      Offset(w * 0.61, h * 0.16),
      Offset(w * 0.57, h * 0.82),
      Offset(w * 0.90, h * 0.15),
    ]) {
      canvas.drawLine(
        point.translate(-2.5, 0),
        point.translate(2.5, 0),
        sparklePaint,
      );

      canvas.drawLine(
        point.translate(0, -2.5),
        point.translate(0, 2.5),
        sparklePaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ChampagneHeaderPainter oldDelegate) => false;
}

class _HomeBrandHero extends StatefulWidget {
  const _HomeBrandHero();

  @override
  State<_HomeBrandHero> createState() => _HomeBrandHeroState();
}

class _HomeBrandHeroState extends State<_HomeBrandHero>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 5),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (const bool.fromEnvironment('WAYHUNTER_STATIC_DECORATIONS') ||
        MediaQuery.of(context).disableAnimations) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _taglineWord(String word) => Text(
    word,
    style: const TextStyle(
      color: AuthBlue.navy,
      fontSize: 13,
      fontWeight: FontWeight.w900,
      letterSpacing: 1,
    ),
  );

  Widget _goldDiamond() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 7),
    child: Transform.rotate(
      angle: math.pi / 4,
      child: Container(
        width: 6,
        height: 6,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFFFFD34A), Color(0xFFC18A00)],
          ),
          borderRadius: BorderRadius.circular(1),
        ),
      ),
    ),
  );

  Widget _tagline() => FittedBox(
    fit: BoxFit.scaleDown,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _taglineWord('TRAVEL'),
        _goldDiamond(),
        _taglineWord('HUNT'),
        _goldDiamond(),
        _taglineWord('PLAY'),
        _goldDiamond(),
        _taglineWord('EXPLORE'),
      ],
    ),
  );

  Widget _goldLine() => Container(
    width: 190,
    height: 3,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(10),
      gradient: const LinearGradient(
        colors: [
          Colors.transparent,
          Color(0xFFD39A00),
          Color(0xFFFFD34A),
          Color(0xFFD39A00),
          Colors.transparent,
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return RoyalGoldEffect(
      mode: RoyalGoldMode.logo,
      child: _buildImperialHero(context),
    );
  }

  Widget _buildImperialHero(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return Stack(
          fit: StackFit.expand,
          children: [
            const Positioned.fill(
              child: IgnorePointer(
                child: RepaintBoundary(
                  child: CustomPaint(painter: _HomeMountainPainter()),
                ),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: RepaintBoundary(
                  child: CustomPaint(painter: _HomeHeroSparkles(_controller)),
                ),
              ),
            ),
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Expanded(
                  child: AnimatedBuilder(
                    animation: _controller,
                    builder: (context, child) {
                      final offset =
                          math.sin(_controller.value * math.pi * 2) * 2.0;

                      return Transform.translate(
                        offset: Offset(0, offset),
                        child: child,
                      );
                    },
                    child: Image.asset(
                      'assets/images/branding/wayhunter_logo.png',
                      width: 310,
                      fit: BoxFit.contain,
                      filterQuality: FilterQuality.high,
                      semanticLabel: 'Official Wayhunter logo',
                      errorBuilder: (_, _, _) => const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'WAYHUNTER',
                          style: TextStyle(
                            color: AuthBlue.navy,
                            fontSize: 32,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (constraints.maxHeight > 50) ...[
                  const SizedBox(height: 5),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: _tagline(),
                  ),
                  const SizedBox(height: 5),
                  _goldLine(),
                ],
              ],
            ),
          ],
        );
      },
    );
  }
}

class _HomeMountainPainter extends CustomPainter {
  const _HomeMountainPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    if (w <= 0 || h <= 0) return;

    canvas.save();
    canvas.clipRect(Offset.zero & size);

    final sky = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0x00FFFFFF), Color(0x80DDF2FF), Color(0x00FFFFFF)],
      ).createShader(Offset.zero & size);

    canvas.drawRect(Offset.zero & size, sky);

    final farMountains = Path()
      ..moveTo(0, h * .68)
      ..lineTo(w * .08, h * .45)
      ..lineTo(w * .13, h * .52)
      ..lineTo(w * .22, h * .24)
      ..lineTo(w * .29, h * .39)
      ..lineTo(w * .34, h * .32)
      ..lineTo(w * .44, h * .61)
      ..lineTo(w * .54, h * .49)
      ..lineTo(w * .66, h * .66)
      ..lineTo(w * .78, h * .28)
      ..lineTo(w * .84, h * .43)
      ..lineTo(w * .91, h * .20)
      ..lineTo(w, h * .45)
      ..lineTo(w, h * .94)
      ..lineTo(0, h * .94)
      ..close();

    canvas.drawPath(
      farMountains,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFACD8FA), Color(0xFFE0F3FF), Color(0x00FFFFFF)],
        ).createShader(Offset.zero & size),
    );

    final leftSnow = Path()
      ..moveTo(w * .22, h * .24)
      ..lineTo(w * .29, h * .39)
      ..lineTo(w * .25, h * .36)
      ..lineTo(w * .23, h * .41)
      ..lineTo(w * .20, h * .34)
      ..lineTo(w * .17, h * .39)
      ..close();

    final rightSnow = Path()
      ..moveTo(w * .91, h * .20)
      ..lineTo(w, h * .45)
      ..lineTo(w * .95, h * .37)
      ..lineTo(w * .92, h * .40)
      ..lineTo(w * .89, h * .32)
      ..lineTo(w * .86, h * .38)
      ..close();

    final snowPaint = Paint()..color = const Color(0xDFFFFFFF);

    canvas.drawPath(leftSnow, snowPaint);
    canvas.drawPath(rightSnow, snowPaint);

    final frontMountains = Path()
      ..moveTo(0, h * .79)
      ..lineTo(w * .09, h * .62)
      ..lineTo(w * .15, h * .68)
      ..lineTo(w * .23, h * .52)
      ..lineTo(w * .36, h * .77)
      ..lineTo(w * .47, h * .68)
      ..lineTo(w * .62, h * .81)
      ..lineTo(w * .73, h * .61)
      ..lineTo(w * .81, h * .68)
      ..lineTo(w * .93, h * .48)
      ..lineTo(w, h * .61)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();

    canvas.drawPath(
      frontMountains,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF92C8EE), Color(0xBBD6EEFF), Color(0x00FFFFFF)],
        ).createShader(Rect.fromLTWH(0, h * .4, w, h * .6)),
    );

    // Soft white cloud clusters.

    for (final cloud in [
      Offset(w * .08, h * .58),
      Offset(w * .27, h * .73),
      Offset(w * .70, h * .75),
      Offset(w * .94, h * .55),
    ]) {
      final radius = w * .075;

      final cloudPaint = Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.white.withValues(alpha: .96),
            Colors.white.withValues(alpha: .72),
            Colors.white.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: cloud, radius: radius * 1.8));

      canvas.drawOval(
        Rect.fromCenter(center: cloud, width: radius * 3.6, height: h * .29),
        cloudPaint,
      );
    }

    // Keep the centre clear for the official logo.

    final centreGlow = Paint()
      ..shader =
          const RadialGradient(
            colors: [Color(0xEFFFFFFF), Color(0x80FFFFFF), Color(0x00FFFFFF)],
          ).createShader(
            Rect.fromCircle(center: Offset(w * .5, h * .46), radius: w * .30),
          );

    canvas.drawCircle(Offset(w * .5, h * .46), w * .30, centreGlow);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _HomeMountainPainter oldDelegate) => false;
}

class _HomeHeroSparkles extends CustomPainter {
  _HomeHeroSparkles(this.animation) : super(repaint: animation);

  final Animation<double> animation;

  @override
  void paint(Canvas canvas, Size size) {
    final phase = animation.value * math.pi * 2;

    const positions = [
      Offset(.10, .18),
      Offset(.26, .12),
      Offset(.77, .15),
      Offset(.91, .31),
      Offset(.13, .76),
      Offset(.88, .78),
    ];

    for (var i = 0; i < positions.length; i++) {
      final position = Offset(
        positions[i].dx * size.width,
        positions[i].dy * size.height,
      );

      final pulse = (math.sin(phase + i * 1.4) + 1) / 2;

      final r = 2.5 + pulse * 3.5;

      final star = Path()
        ..moveTo(position.dx, position.dy - r)
        ..lineTo(position.dx + r * .27, position.dy - r * .27)
        ..lineTo(position.dx + r, position.dy)
        ..lineTo(position.dx + r * .27, position.dy + r * .27)
        ..lineTo(position.dx, position.dy + r)
        ..lineTo(position.dx - r * .27, position.dy + r * .27)
        ..lineTo(position.dx - r, position.dy)
        ..lineTo(position.dx - r * .27, position.dy - r * .27)
        ..close();

      canvas.drawPath(
        star,
        Paint()
          ..color = const Color(
            0xFFE6A900,
          ).withValues(alpha: .55 + pulse * .45),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _HomeHeroSparkles oldDelegate) =>
      oldDelegate.animation != animation;
}

class _AdvertisementCarousel extends StatefulWidget {
  const _AdvertisementCarousel({required this.advertisements});

  final List<HomeAdvertisement> advertisements;

  @override
  State<_AdvertisementCarousel> createState() => _AdvertisementCarouselState();
}

class _AdvertisementCarouselState extends State<_AdvertisementCarousel>
    with WidgetsBindingObserver {
  final PageController _controller = PageController();

  Timer? _rotationTimer;

  int _index = 0;

  bool _resumed = true;

  bool _routeVisible = true;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addObserver(this);

    _resumed =
        (WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed) ==
        AppLifecycleState.resumed;

    _startRotation();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final visible = ModalRoute.isCurrentOf(context) ?? true;

    if (_routeVisible != visible) {
      _routeVisible = visible;
      _startRotation();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resumed = state == AppLifecycleState.resumed;

    _startRotation();
  }

  @override
  void didUpdateWidget(covariant _AdvertisementCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (_index >= widget.advertisements.length) {
      _index = 0;

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _controller.hasClients) {
          _controller.jumpToPage(0);
        }
      });
    }

    if (oldWidget.advertisements.length != widget.advertisements.length) {
      _startRotation();
    }
  }

  void _startRotation() {
    _rotationTimer?.cancel();

    if (!_resumed || !_routeVisible || widget.advertisements.length < 2) {
      return;
    }

    _rotationTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (!mounted ||
          !_resumed ||
          !_routeVisible ||
          !_controller.hasClients ||
          widget.advertisements.length < 2) {
        return;
      }

      final next = (_index + 1) % widget.advertisements.length;

      if (MediaQuery.of(context).disableAnimations) {
        _controller.jumpToPage(next);
      } else {
        unawaited(
          _controller.animateToPage(
            next,

            duration: const Duration(milliseconds: 420),

            curve: Curves.easeInOutCubic,
          ),
        );
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _rotationTimer?.cancel();
    _controller.dispose();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final content = _buildImperialAdvertisement(context);

    if (content is SizedBox) {
      return content;
    }

    return RoyalGoldEffect(mode: RoyalGoldMode.frame, child: content);
  }

  Widget _buildImperialAdvertisement(BuildContext context) {
    if (widget.advertisements.isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,

        borderRadius: ImperialDesign.cardRadius,

        border: Border.all(color: ImperialDesign.sapphire, width: 1.2),
      ),

      padding: const EdgeInsets.all(4),

      child: ClipRRect(
        borderRadius: ImperialDesign.cardRadius,

        child: Stack(
          fit: StackFit.expand,

          children: [
            PageView.builder(
              controller: _controller,

              itemCount: widget.advertisements.length,

              onPageChanged: (index) {
                setState(() => _index = index);
              },

              itemBuilder: (context, index) =>
                  _AdminAdvertisementCard(ad: widget.advertisements[index]),
            ),

            if (widget.advertisements.length > 1)
              Positioned(
                bottom: 5,
                left: 0,
                right: 0,

                child: IgnorePointer(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,

                    children: [
                      for (int i = 0; i < widget.advertisements.length; i++)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 200),

                          margin: const EdgeInsets.symmetric(horizontal: 2),

                          width: i == _index ? 14 : 5,
                          height: 5,

                          decoration: BoxDecoration(
                            color: i == _index ? AuthBlue.gold : Colors.white70,

                            borderRadius: BorderRadius.circular(9),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _AdminAdvertisementCard extends StatelessWidget {
  const _AdminAdvertisementCard({required this.ad});

  final HomeAdvertisement ad;

  @override
  Widget build(BuildContext context) {
    final image = safePublicHttpsUrl(ad.imageUrl?.toString());

    return Stack(
      fit: StackFit.expand,

      children: [
        const ColoredBox(color: Color(0xFF041B32)),

        if (image != null)
          Image.network(
            image.toString(),

            fit: BoxFit.contain,
            frameBuilder: (context, child, frame, synchronouslyLoaded) {
              if (synchronouslyLoaded ||
                  MediaQuery.of(context).disableAnimations) {
                return child;
              }
              return AnimatedOpacity(
                opacity: frame == null ? 0 : 1,
                duration: const Duration(milliseconds: 350),
                curve: Curves.easeOut,
                child: child,
              );
            },

            errorBuilder: (context, error, stackTrace) {
              return const Center(
                child: Icon(
                  Icons.image_not_supported_outlined,
                  color: AuthBlue.blue,
                ),
              );
            },
          )
        else
          const Center(
            child: Icon(Icons.campaign_outlined, color: AuthBlue.blue),
          ),

        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,

              stops: [0.45, 1],

              colors: [Colors.transparent, Color(0xB8001833)],
            ),
          ),
        ),

        Positioned(
          top: 5,
          left: 6,

          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),

            decoration: BoxDecoration(
              color: AuthBlue.darkGold,

              borderRadius: BorderRadius.circular(12),
            ),

            child: const Text(
              'ADVERTISEMENT',

              style: TextStyle(
                color: Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.6,
              ),
            ),
          ),
        ),

        Positioned(
          bottom: 12,
          left: 9,
          right: 9,

          child: Text(
            ad.title,

            maxLines: 1,
            overflow: TextOverflow.ellipsis,

            style: const TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }
}

// =====================================================
// STATIC MODULE CARDS â€” ORIGINAL IMAGES
// =====================================================

class _ModuleTile extends StatefulWidget {
  const _ModuleTile({required this.module, required this.onTap});

  final ModuleId module;
  final VoidCallback onTap;

  @override
  State<_ModuleTile> createState() => _ModuleTileState();
}

class _ModuleTileState extends State<_ModuleTile> {
  bool _pressed = false;

  Widget _description(List<String> words, double fontSize) {
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 4,
      runSpacing: 3,
      children: [
        for (var i = 0; i < words.length; i++) ...[
          if (i > 0)
            Container(
              width: 4,
              height: 4,
              decoration: const BoxDecoration(
                color: Color(0xFFD6A000),
                shape: BoxShape.circle,
              ),
            ),
          Text(
            words[i],
            style: TextStyle(
              color: const Color(0xFF344C66),
              fontSize: fontSize,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return RoyalGoldEffect(
      mode: RoyalGoldMode.frame,
      child: _buildImperialModule(context),
    );
  }

  Widget _buildImperialModule(BuildContext context) {
    final (
      title,
      words,
      asset,
      icon,
      accent,
      accentDark,
    ) = switch (widget.module) {
      ModuleId.traveler => (
        'Traveller',
        const ['Plan', 'Explore', 'Travel'],
        'assets/images/backgrounds/traveller-home-banner.png',
        Icons.luggage_outlined,
        const Color(0xFF079BCC),
        const Color(0xFF00657F),
      ),
      ModuleId.hunter => (
        'Location Hunter',
        const ['Discover', 'Capture', 'Verify'],
        'assets/images/backgrounds/hunter-home-banner.png',
        Icons.gps_fixed_rounded,
        const Color(0xFFE2AA00),
        const Color(0xFF946000),
      ),
      ModuleId.game => (
        'Game',
        const ['Play', 'Compete', 'Win'],
        'assets/images/backgrounds/game-home-banner.png',
        Icons.sports_esports_outlined,
        const Color(0xFF8B55DA),
        const Color(0xFF49268D),
      ),
    };

    final reduceMotion = !ImperialDesign.motionEnabled(context);

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 650),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, 8 * (1 - value)),
          child: child,
        ),
      ),
      child: AnimatedScale(
        scale: _pressed && !reduceMotion ? .97 : 1,
        duration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 140),
        child: Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: ImperialDesign.cardRadius,
            border: Border.all(color: ImperialDesign.sapphire, width: 1.4),
            boxShadow: [
              BoxShadow(
                color: ImperialDesign.blue.withValues(alpha: .15),
                blurRadius: 14,
                offset: const Offset(0, 5),
              ),
              const BoxShadow(
                color: Color(0x15102343),
                blurRadius: 7,
                offset: Offset(0, 3),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: ImperialDesign.cardRadius,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final w = constraints.maxWidth;
                final h = constraints.maxHeight;

                final compact = h < 90 || w < 330;

                final iconSize = math.min(compact ? 40.0 : 49.0, h * .66);

                final titleSize = compact ? 16.0 : 20.0;
                final descriptionSize = compact ? 10.5 : 12.5;

                return Stack(
                  fit: StackFit.expand,
                  children: [
                    const ColoredBox(color: Colors.white),

                    Align(
                      alignment: Alignment.centerRight,
                      child: FractionallySizedBox(
                        widthFactor: .48,
                        heightFactor: 1,
                        child: Image.asset(
                          asset,
                          fit: BoxFit.cover,
                          alignment: Alignment.centerRight,
                          filterQuality: FilterQuality.high,
                        ),
                      ),
                    ),

                    // Solid white behind text.
                    // Fade only across the image edge.
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                          stops: [0, .48, .57, .72, 1],
                          colors: [
                            Colors.white,
                            Colors.white,
                            Color(0xEAFFFFFF),
                            Color(0x00FFFFFF),
                            Color(0x00FFFFFF),
                          ],
                        ),
                      ),
                    ),

                    Align(
                      alignment: Alignment.centerLeft,
                      child: SizedBox(
                        width: w * .64,
                        child: Padding(
                          padding: const EdgeInsets.only(left: 10),
                          child: Row(
                            children: [
                              Container(
                                width: iconSize,
                                height: iconSize,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [accent, accentDark],
                                  ),
                                  borderRadius: BorderRadius.circular(13),
                                  border: Border.all(
                                    color: const Color(0x66438CD5),
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: accent.withValues(alpha: .28),
                                      blurRadius: 9,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: Icon(
                                  icon,
                                  color: Colors.white,
                                  size: iconSize * .58,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                width: 1.3,
                                height: iconSize * .85,
                                color: accent.withValues(alpha: .45),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: SizedBox(
                                    width: math.max(
                                      95.0,
                                      w * .64 - iconSize - 28,
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          title,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: AuthBlue.navy,
                                            fontSize: titleSize,
                                            fontWeight: FontWeight.w900,
                                            letterSpacing: -.4,
                                            height: 1.1,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        _description(words, descriptionSize),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),

                    Align(
                      alignment: Alignment.centerRight,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Container(
                          width: math.min(37.0, h * .53),
                          height: math.min(37.0, h * .53),
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: Color(0x40102343),
                                blurRadius: 8,
                                offset: Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Icon(
                            Icons.chevron_right_rounded,
                            color: accentDark,
                            size: compact ? 25 : 29,
                          ),
                        ),
                      ),
                    ),

                    Positioned.fill(
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          key: ValueKey('home-module-${widget.module.name}'),
                          borderRadius: ImperialDesign.cardRadius,
                          splashColor: accent.withValues(alpha: .14),
                          highlightColor: accent.withValues(alpha: .08),
                          onHighlightChanged: (value) {
                            if (mounted) {
                              setState(() => _pressed = value);
                            }
                          },
                          onTap: widget.onTap,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
