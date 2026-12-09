import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_royal_gold.dart';
import 'package:image_picker/image_picker.dart';
import 'package:wayhunter_mobile/app/router/app_routes.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/theme/wayhunter_tokens.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_page.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_states.dart';
import 'package:wayhunter_mobile/features/auth/presentation/auth_visuals.dart';
import 'package:wayhunter_mobile/features/friends/presentation/friends_screen.dart';
import 'package:wayhunter_mobile/features/notifications/presentation/notifications_screen.dart';
import 'package:wayhunter_mobile/features/profile/data/my_profile_api.dart';
import 'package:wayhunter_mobile/features/profile/data/my_avatar_api.dart';
import 'package:wayhunter_mobile/features/profile/presentation/account_read_panel.dart';
import 'package:wayhunter_mobile/features/settings/presentation/settings_screen.dart';
import 'package:wayhunter_mobile/features/wallet/domain/repositories/wallet_reader.dart';
import 'package:wayhunter_mobile/features/games/domain/games_reader.dart';
import 'package:wayhunter_mobile/features/hunter/domain/hunter_history.dart';
import 'package:wayhunter_mobile/features/traveller/planning/data/trip_plans_api.dart';
import 'package:wayhunter_mobile/features/traveller/planning/domain/trip_plan.dart';

class MyProfileScreen extends StatefulWidget {
  const MyProfileScreen({
    super.key,
    this.api,
    this.avatarApi,
    this.walletReader,
    this.gamesReader,
    this.tripsApi,
    this.hunterHistory,
  });

  /// Only the standalone shell navigation harness has no authenticated API.
  final MyProfileApi? api;
  final MyAvatarApi? avatarApi;
  final WalletReader? walletReader;
  final GamesReader? gamesReader;
  final TripPlansApi? tripsApi;
  final HunterHistory? hunterHistory;

  @override
  State<MyProfileScreen> createState() => _MyProfileScreenState();
}

class _MyProfileScreenState extends State<MyProfileScreen> {
  int _revision = 0;
  int _section = 1;
  bool _walletLoading = true;
  Object? _walletError;
  LiveWalletBalance? _balance;
  bool _sectionLoading = false;
  Object? _sectionError;
  Object? _sectionData;
  int _requestVersion = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadWallet();
    });
  }

  Future<void> _loadWallet() async {
    final reader = widget.walletReader;
    if (reader == null) {
      setState(() {
        _walletLoading = false;
        _walletError = const ApiException(ApiError.unavailable);
      });
      return;
    }
    try {
      final balance = await reader.readBalance();
      if (!mounted) return;
      setState(() {
        _balance = balance;
        _walletLoading = false;
        _walletError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _walletLoading = false;
        _walletError = error;
      });
    }
  }

  Future<void> _selectSection(int index) async {
    setState(() {
      _section = index;
      _sectionLoading = false;
      _sectionError = null;
      _sectionData = null;
    });
    final request = ++_requestVersion;
    if (index == 1) return; // Posts have no connected API yet.

    setState(() => _sectionLoading = true);
    try {
      final Object data = switch (index) {
        0 => await _require(widget.gamesReader).readMyGames(),
        2 => await _require(widget.tripsApi).list(),
        3 => await _require(widget.hunterHistory).load(),
        _ => await _require(widget.walletReader).readTransactions(),
      };
      if (!mounted || request != _requestVersion) return;
      setState(() {
        _sectionData = data;
        _sectionLoading = false;
      });
    } catch (error) {
      if (!mounted || request != _requestVersion) return;
      setState(() {
        _sectionError = error;
        _sectionLoading = false;
      });
    }
  }

  void _openSection(int index) {
    _selectSection(index);
  }

  T _require<T>(T? value) {
    if (value == null) throw const ApiException(ApiError.unavailable);
    return value;
  }

  Future<void> _edit(MyProfileApi api) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => WayhunterPageScaffold(
          body: AuthBlueBackground(
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(WayhunterLayout.pagePadding),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        IconButton(
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.arrow_back),
                        ),
                        const Expanded(child: AuthBrand(compact: true)),
                      ],
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      'Edit profile',
                      style: TextStyle(
                        color: AuthBlue.navy,
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    AccountReadPanel<MyProfile?>(
                      label: 'profile',
                      load: api.read,
                      content: (profile) => profile == null
                          ? const WayhunterEmptyView(
                              title: 'No profile details available',
                            )
                          : AuthGlassCard(
                              child: _ProfileForm(
                                api: api,
                                avatarApi: widget.avatarApi,
                                profile: profile,
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (mounted && saved == true) setState(() => _revision++);
  }

  @override
  Widget build(BuildContext context) => AuthBlueBackground(
    child: SafeArea(
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: WayhunterLayout.contentWidth,
          ),
          child: Column(
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(12, 6, 12, 10),
                child: _PremiumProfileHeader(),
              ),

              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(14, 2, 14, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (widget.api case final MyProfileApi source)
                        AccountReadPanel<MyProfile?>(
                          key: ValueKey(_revision),
                          label: 'profile',
                          load: source.read,
                          content: (profile) => profile == null
                              ? const WayhunterEmptyView(
                                  title: 'No profile details available',
                                )
                              : _ProfileDetails(
                                  profile: profile,
                                  avatarApi: widget.avatarApi,
                                  onEdit: () => _edit(source),
                                ),
                        )
                      else
                        const WayhunterEmptyView(
                          title: 'Sign in to load your profile',
                        ),

                      const SizedBox(height: 10),

                      _CoinsProfileCard(
                        balance: _balance,
                        loading: _walletLoading,
                        error: _walletError,
                        onRetry: _loadWallet,
                      ),

                      const SizedBox(height: 12),

                      if (widget.api != null) ...[
                        AuthGlassCard(
                          padding: EdgeInsets.zero,
                          child: ListTile(
                            leading: const Icon(Icons.people_outline, color: AuthBlue.blue),
                            title: const Text('Friends'),
                            subtitle: const Text('Find friends and manage follows'),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => const AppDestination(friendsRoute).open(context),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],

                      const Text(
                        'My Activity',
                        style: TextStyle(
                          color: AuthBlue.navy,
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                        ),
                      ),

                      const SizedBox(height: 7),

                      _ProfileSectionTabs(
                        selected: _section,
                        onSelect: _openSection,
                      ),

                      const SizedBox(height: 9),

                      AnimatedSwitcher(
                        duration: MediaQuery.of(context).disableAnimations
                            ? Duration.zero
                            : const Duration(milliseconds: 250),
                        child: KeyedSubtree(
                          key: ValueKey(_section),
                          child: _ProfileActivity(
                            section: _section,
                            loading: _sectionLoading,
                            error: _sectionError,
                            data: _sectionData,
                            onRetry: () => _selectSection(_section),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _PremiumProfileHeader extends StatelessWidget {
  const _PremiumProfileHeader();

  @override
  Widget build(BuildContext context) {
    return RoyalGoldEffect(
      mode: RoyalGoldMode.frame,
      child: Container(
        padding: const EdgeInsets.fromLTRB(13, 5, 13, 12),
        decoration: BoxDecoration(
          borderRadius: ImperialDesign.cardRadius,
          color: Colors.white,
          border: Border.all(color: ImperialDesign.sapphire, width: 1.1),
          boxShadow: const [
            BoxShadow(
              color: Color(0x22164A87),
              blurRadius: 16,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: RoyalGoldEffect(
                      mode: RoyalGoldMode.logo,
                      child: Image.asset(
                        'assets/images/branding/wayhunter_logo.png',
                        width: 165,
                        height: 75,
                        fit: BoxFit.contain,
                        filterQuality: FilterQuality.high,
                        semanticLabel: 'Official Wayhunter logo',
                      ),
                    ),
                  ),
                ),

                _ProfileHeaderButton(
                  icon: Icons.notifications_outlined,
                  tooltip: 'Notifications',
                  onPressed: () =>
                      const AppDestination(notificationsRoute).open(context),
                ),

                const SizedBox(width: 8),

                _ProfileHeaderButton(
                  icon: Icons.settings_outlined,
                  tooltip: 'Settings',
                  gold: true,
                  onPressed: () =>
                      const AppDestination(settingsRoute).open(context),
                ),
              ],
            ),

            Container(
              height: 1,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.transparent,
                    AuthBlue.gold,
                    Colors.transparent,
                  ],
                ),
              ),
            ),

            const SizedBox(height: 10),

            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'My Profile',
                        style: TextStyle(
                          color: AuthBlue.navy,
                          fontSize: 27,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.6,
                          height: 1.1,
                        ),
                      ),

                      const SizedBox(height: 5),

                      const Text(
                        'Your journey. Your identity.',
                        style: TextStyle(
                          color: Color(0xFF536B7A),
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),

                      const SizedBox(height: 8),

                      Container(
                        width: 65,
                        height: 3,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(5),
                          gradient: const LinearGradient(
                            colors: [
                              AuthBlue.darkGold,
                              AuthBlue.gold,
                              AuthBlue.lightGold,
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Colors.white, Color(0xFFEAF5FF)],
                    ),
                    border: Border.all(color: ImperialDesign.sapphire),
                  ),
                  child: const Icon(
                    Icons.person_outline_rounded,
                    color: AuthBlue.blue,
                    size: 25,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileHeaderButton extends StatelessWidget {
  const _ProfileHeaderButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.gold = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final bool gold;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: 41,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        padding: EdgeInsets.zero,
        style: IconButton.styleFrom(
          foregroundColor: gold ? AuthBlue.blue : AuthBlue.blue,
          backgroundColor: gold ? const Color(0xFFF3F9FF) : Colors.white,
          side: const BorderSide(color: ImperialDesign.sapphire, width: 1),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(13),
          ),
        ),
        icon: Icon(icon, size: 22),
      ),
    );
  }
}

class _CoinsProfileCard extends StatelessWidget {
  const _CoinsProfileCard({
    required this.balance,
    required this.loading,
    required this.error,
    required this.onRetry,
  });

  final LiveWalletBalance? balance;
  final bool loading;
  final Object? error;
  final VoidCallback onRetry;

  static const _gold = Color(0xFFFFE5A0);
  static const _whiteBlue = Color(0xFFD7E5F4);

  void _openWallet(BuildContext context) {
    const AppDestination(AppRoutes.wallet).open(context);
  }

  Widget _count(num value, {double size = 24}) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: value.toDouble()),
        duration: const Duration(milliseconds: 750),
        builder: (_, count, _) => Text(
          count.round().toString(),
          style: TextStyle(
            color: _gold,
            fontSize: size,
            fontWeight: FontWeight.w900,
          ),
        ),
      ),
    );
  }

  Widget _metric(String label, num value, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(7),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: ImperialDesign.sapphire.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: _gold),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  style: const TextStyle(
                    color: _whiteBlue,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          _count(value, size: 19),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final current = balance;

    return RoyalGoldEffect(
      mode: RoyalGoldMode.frame,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          borderRadius: ImperialDesign.cardRadius,
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF081D3E), Color(0xFF123D75), Color(0xFF102B53)],
          ),
          border: Border.all(color: ImperialDesign.sapphire, width: 1.2),
          boxShadow: const [
            BoxShadow(
              color: Color(0x33102B53),
              blurRadius: 18,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.account_balance_wallet_outlined,
                  color: _gold,
                  size: 20,
                ),
                const SizedBox(width: 7),
                const Expanded(
                  child: Text(
                    'My Coins',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                RoyalGoldEffect(
                  mode: RoyalGoldMode.button,
                  radius: 12,
                  child: OutlinedButton(
                    onPressed: () => _openWallet(context),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      backgroundColor: ImperialDesign.blue,
                      side: const BorderSide(color: ImperialDesign.sapphire),
                      minimumSize: const Size(0, 42),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'View Wallet',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        SizedBox(width: 5),
                        Icon(Icons.arrow_outward_rounded, size: 15),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 7),

            if (loading)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: ImperialLoadingIndicator(size: 36)),
              )
            else if (error != null)
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Coins balance unavailable',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                  IconButton(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh_rounded, color: _gold),
                  ),
                ],
              )
            else if (current == null)
              const Text(
                'No Coins wallet found',
                style: TextStyle(color: Colors.white),
              )
            else ...[
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Spendable coins',
                          style: TextStyle(color: _whiteBlue, fontSize: 12),
                        ),
                        const SizedBox(height: 3),
                        _count(current.spendable, size: 30),
                      ],
                    ),
                  ),
                  const _AnimatedWayhunterCoin(),
                ],
              ),
              const SizedBox(height: 5),
              Divider(height: 1, color: _gold.withValues(alpha: 0.25)),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: _metric(
                      'Total earned',
                      current.lifetimeEarned,
                      Icons.trending_up_rounded,
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: _metric(
                      'Reserved',
                      current.reserved,
                      Icons.lock_outline_rounded,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AnimatedWayhunterCoin extends StatefulWidget {
  const _AnimatedWayhunterCoin();

  @override
  State<_AnimatedWayhunterCoin> createState() => _AnimatedWayhunterCoinState();
}

class _AnimatedWayhunterCoinState extends State<_AnimatedWayhunterCoin>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 4),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (const bool.fromEnvironment('WAYHUNTER_STATIC_DECORATIONS') ||
        MediaQuery.of(context).disableAnimations) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (_, child) {
        final angle = (_controller.value - 0.5) * 0.8;

        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.003)
            ..rotateY(angle),
          child: child,
        );
      },
      child: Container(
        width: 54,
        height: 54,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFFFFF3C9),
              AuthBlue.gold,
              AuthBlue.darkGold,
              Color(0xFFFFE5A0),
            ],
          ),
          border: Border.all(color: AuthBlue.lightGold, width: 2),
          boxShadow: const [
            BoxShadow(
              color: Color(0x55D4AF37),
              blurRadius: 13,
              spreadRadius: 1,
            ),
          ],
        ),
        child: Center(
          child: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFFFFF0BD), width: 1.5),
            ),
            child: const Center(
              child: Text(
                'W',
                style: TextStyle(
                  color: Color(0xFF805600),
                  fontSize: 25,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ProfileSectionTabs extends StatelessWidget {
  const _ProfileSectionTabs({required this.selected, required this.onSelect});

  final int selected;
  final ValueChanged<int> onSelect;

  static const _sections = [
    ('Games', Icons.sports_esports_outlined),
    ('Posts', Icons.photo_outlined),
    ('Trips', Icons.map_outlined),
    ('Hunt Places', Icons.place_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    return RoyalGoldEffect(
      mode: RoyalGoldMode.frame,
      child: Container(
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: ImperialDesign.cardRadius,
          border: Border.all(color: ImperialDesign.sapphire),
        ),
        child: Row(
          children: [
            for (final (index, section) in _sections.indexed)
              Expanded(
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(13),
                    onTap: () => onSelect(index),
                    child: AnimatedContainer(
                      duration: MediaQuery.of(context).disableAnimations
                          ? Duration.zero
                          : const Duration(milliseconds: 280),
                      curve: Curves.easeInOut,
                      padding: const EdgeInsets.symmetric(
                        vertical: 10,
                        horizontal: 2,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(13),
                        gradient: selected == index
                            ? const LinearGradient(
                                colors: [Color(0xFF164A87), Color(0xFF102B53)],
                              )
                            : null,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            section.$2,
                            size: 24,
                            color: selected == index
                                ? AuthBlue.lightGold
                                : AuthBlue.blue,
                          ),
                          const SizedBox(height: 5),
                          Text(
                            section.$1,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: selected == index
                                  ? Colors.white
                                  : AuthBlue.navy,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 5),
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 250),
                            width: selected == index ? 23 : 0,
                            height: 3,
                            decoration: BoxDecoration(
                              color: AuthBlue.gold,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ProfileActivity extends StatelessWidget {
  const _ProfileActivity({
    required this.section,
    required this.loading,
    required this.error,
    required this.data,
    required this.onRetry,
  });

  final int section;
  final bool loading;
  final Object? error;
  final Object? data;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (section == 1) {
      return const _ActivityMessage(
        'Posts are not available from the server yet.',
        title: 'My Posts',
        icon: Icons.photo_library_outlined,
      );
    }

    if (loading) {
      return const AuthGlassCard(
        child: Padding(
          padding: EdgeInsets.all(20),
          child: Column(
            children: [
              ImperialLoadingIndicator(size: 36),
              SizedBox(height: 14),
              Text(
                'Loading your activity...',
                style: TextStyle(color: AuthBlue.navy),
              ),
            ],
          ),
        ),
      );
    }

    if (error != null) {
      return _ActivityMessage(
        'Could not load this profile section.',
        title: 'Unable to load activity',
        icon: Icons.sync_problem_rounded,
        onRetry: onRetry,
      );
    }

    return switch (section) {
      0 => _games(context, data),
      2 => _trips(context, data),
      3 => _hunts(context, data),
      _ => const _ActivityMessage('This section is unavailable.'),
    };
  }

  Widget _games(BuildContext context, Object? value) {
    final games = value is List<CreatedGameSummary>
        ? value
        : const <CreatedGameSummary>[];

    if (games.isEmpty) {
      return const _ActivityMessage(
        'No games created yet.',
        title: 'My Games',
        icon: Icons.sports_esports_outlined,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ActivityListHeader(
          title: 'Created Games',
          count: games.length,
          unit: 'game',
          onRefresh: onRetry,
        ),

        for (final (index, game) in games.indexed)
          _ActivityEntrance(
            index: index,
            child: _PremiumActivityCard(
              title: game.title,
              subtitle: 'Created game',
              icon: Icons.sports_esports_outlined,
              status: _gameStatus(game.status),
              details: [
                if (game.expiresAt != null)
                  _ActivityDetail(
                    icon: Icons.event_outlined,
                    label: 'Expiry date',
                    value: _date(context, game.expiresAt!),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _trips(BuildContext context, Object? value) {
    final trips = value is List<TripPlan> ? value : const <TripPlan>[];

    if (trips.isEmpty) {
      return const _ActivityMessage(
        'No trips created yet.',
        title: 'My Trips',
        icon: Icons.map_outlined,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ActivityListHeader(
          title: 'My Trips',
          count: trips.length,
          unit: 'trip',
          onRefresh: onRetry,
        ),

        for (final (index, trip) in trips.indexed)
          _ActivityEntrance(
            index: index,
            child: _PremiumActivityCard(
              title: trip.information.name,
              subtitle: 'Trip plan',
              icon: Icons.map_outlined,
              details: [
                _ActivityDetail(
                  icon: Icons.calendar_today_outlined,
                  label: 'Start date',
                  value: _date(context, trip.information.start),
                ),
                _ActivityDetail(
                  icon: Icons.event_available_outlined,
                  label: 'End date',
                  value: _date(context, trip.information.end),
                ),
              ],
              footer: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _TripMetric(
                      icon: Icons.directions_car_outlined,
                      label: 'Vehicle',
                      value: trip.information.vehicle,
                    ),
                  ),

                  const SizedBox(width: 7),

                  Expanded(
                    child: _TripMetric(
                      icon: Icons.groups_outlined,
                      label: 'Travellers',
                      value: '${trip.information.headcount}',
                    ),
                  ),

                  const SizedBox(width: 7),

                  Expanded(
                    child: _TripMetric(
                      icon: Icons.place_outlined,
                      label: 'Stops',
                      value: '${trip.stops.length}',
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _hunts(BuildContext context, Object? value) {
    final hunts = value is List<HuntSummary> ? value : const <HuntSummary>[];

    if (hunts.isEmpty) {
      return const _ActivityMessage(
        'No hunt places submitted yet.',
        title: 'My Hunt Places',
        icon: Icons.travel_explore,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ActivityListHeader(
          title: 'Hunt Places',
          count: hunts.length,
          unit: 'place',
          onRefresh: onRetry,
        ),

        for (final (index, hunt) in hunts.indexed)
          _ActivityEntrance(
            index: index,
            child: _PremiumActivityCard(
              title: hunt.name,
              subtitle: 'Submitted location',
              icon: Icons.travel_explore,
              status: _huntStatus(hunt.status),
              details: [
                _ActivityDetail(
                  icon: Icons.location_on_outlined,
                  label: 'District',
                  value: hunt.district ?? 'District unavailable',
                ),
              ],
            ),
          ),
      ],
    );
  }

  static String _gameStatus(GameCreationStatus status) => switch (status) {
    GameCreationStatus.pending => 'Pending',
    GameCreationStatus.approved => 'Approved',
    GameCreationStatus.rejected => 'Rejected',
    GameCreationStatus.archived => 'Archived',
    GameCreationStatus.draft => 'Draft',
    GameCreationStatus.disabled => 'Unavailable',
  };

  static String _huntStatus(HuntStatus status) => switch (status) {
    HuntStatus.draft => 'Draft',
    HuntStatus.pending => 'Pending',
    HuntStatus.held => 'On hold',
    HuntStatus.approved => 'Approved',
    HuntStatus.rejected => 'Rejected',
  };

  static String _date(BuildContext context, DateTime date) {
    return MaterialLocalizations.of(context).formatMediumDate(date);
  }
}

// =====================================================
// ACTIVITY COUNT AND REFRESH
// =====================================================

class _ActivityListHeader extends StatelessWidget {
  const _ActivityListHeader({
    required this.title,
    required this.count,
    required this.unit,
    required this.onRefresh,
  });

  final String title;
  final int count;
  final String unit;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 5, 2, 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                color: AuthBlue.navy,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),

          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFD1E3F2)),
            ),
            child: Text(
              '$count $unit${count == 1 ? "" : "s"}',
              style: const TextStyle(
                color: AuthBlue.blue,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),

          const SizedBox(width: 4),

          IconButton(
            tooltip: 'Refresh activity',
            onPressed: onRefresh,
            icon: const Icon(
              Icons.refresh_rounded,
              color: AuthBlue.blue,
              size: 21,
            ),
          ),
        ],
      ),
    );
  }
}

// =====================================================
// PREMIUM WHITE ACTIVITY CARD
// =====================================================

class _PremiumActivityCard extends StatelessWidget {
  const _PremiumActivityCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.details,
    this.status,
    this.footer,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final List<Widget> details;
  final String? status;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: RoyalGoldEffect(
        mode: RoyalGoldMode.frame,
        child: Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            borderRadius: ImperialDesign.cardRadius,
            color: Colors.white,
            border: Border.all(color: ImperialDesign.sapphire),
            boxShadow: const [
              BoxShadow(
                color: Color(0x16164A87),
                blurRadius: 14,
                offset: Offset(0, 5),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 49,
                    height: 49,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(15),
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFFF4FAFF), Color(0xFFDCEEFF)],
                      ),
                      border: Border.all(color: ImperialDesign.sapphire),
                    ),
                    child: Icon(icon, color: AuthBlue.blue, size: 27),
                  ),

                  const SizedBox(width: 11),

                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            color: AuthBlue.navy,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),

                        const SizedBox(height: 4),

                        Text(
                          subtitle,
                          style: const TextStyle(
                            color: Color(0xFF64748B),
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                          ),
                        ),

                        if (status != null) ...[
                          const SizedBox(height: 7),
                          _ActivityStatus(status: status!),
                        ],
                      ],
                    ),
                  ),
                ],
              ),

              if (details.isNotEmpty || footer != null) ...[
                const SizedBox(height: 10),

                const Divider(height: 1, color: Color(0xFFE3EDF5)),

                const SizedBox(height: 10),
              ],

              for (final detail in details)
                Padding(
                  padding: const EdgeInsets.only(bottom: 5),
                  child: detail,
                ),

              if (footer != null) ...[const SizedBox(height: 7), footer!],
            ],
          ),
        ),
      ),
    );
  }
}

// =====================================================
// STATUS DESIGN
// =====================================================

class _ActivityStatus extends StatelessWidget {
  const _ActivityStatus({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final (
      Color background,
      Color foreground,
      IconData icon,
    ) = switch (status) {
      'Approved' => (
        const Color(0xFFE7F8EE),
        const Color(0xFF16804A),
        Icons.check_circle_outline,
      ),

      'Pending' || 'On hold' => (
        const Color(0xFFFFF1DF),
        const Color(0xFFB66A10),
        Icons.schedule_rounded,
      ),

      'Rejected' => (
        const Color(0xFFFFE8E8),
        const Color(0xFFB42318),
        Icons.cancel_outlined,
      ),

      _ => (
        const Color(0xFFF1F5F9),
        const Color(0xFF64748B),
        Icons.info_outline,
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: foreground, size: 13),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              status,
              style: TextStyle(
                color: foreground,
                fontSize: 10,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// =====================================================
// ACTIVITY INFORMATION ROW
// =====================================================

class _ActivityDetail extends StatelessWidget {
  const _ActivityDetail({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: AuthBlue.blue, size: 17),

        const SizedBox(width: 7),

        Expanded(
          child: Text(
            label,
            style: const TextStyle(color: Color(0xFF64748B), fontSize: 11),
          ),
        ),

        const SizedBox(width: 6),

        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: const TextStyle(
              color: AuthBlue.navy,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

// =====================================================
// TRIP METRIC CARD
// =====================================================

class _TripMetric extends StatelessWidget {
  const _TripMetric({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF0F8FF),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Column(
        children: [
          Icon(icon, color: AuthBlue.blue, size: 23),

          const SizedBox(height: 6),

          Text(
            value,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AuthBlue.navy,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),

          const SizedBox(height: 4),

          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFF64748B), fontSize: 10),
          ),
        ],
      ),
    );
  }
}

// =====================================================
// SMOOTH CARD ENTRANCE
// =====================================================

class _ActivityEntrance extends StatelessWidget {
  const _ActivityEntrance({required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final delay = index > 5 ? 5 : index;

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: MediaQuery.of(context).disableAnimations
          ? Duration.zero
          : Duration(milliseconds: 300 + delay * 70),
      curve: Curves.easeOutCubic,
      builder: (_, value, child) {
        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, 16 * (1 - value)),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}

// =====================================================
// PROFESSIONAL EMPTY AND ERROR STATE
// =====================================================

class _ActivityMessage extends StatelessWidget {
  const _ActivityMessage(
    this.message, {
    this.title = 'My Activity',
    this.icon = Icons.explore_outlined,
    this.onRetry,
  });

  final String message;
  final String title;
  final IconData icon;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return RoyalGoldEffect(
      mode: RoyalGoldMode.frame,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: ImperialDesign.cardRadius,
          border: Border.all(color: ImperialDesign.sapphire),
          boxShadow: const [
            BoxShadow(
              color: Color(0x12164A87),
              blurRadius: 14,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: const Color(0xFFEAF5FF),
                shape: BoxShape.circle,
                border: Border.all(color: ImperialDesign.sapphire),
              ),
              child: Icon(icon, color: AuthBlue.blue, size: 32),
            ),

            const SizedBox(height: 14),

            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AuthBlue.navy,
                fontSize: 19,
                fontWeight: FontWeight.w900,
              ),
            ),

            const SizedBox(height: 8),

            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFF64748B),
                fontSize: 13,
                height: 1.5,
              ),
            ),

            if (onRetry != null) ...[
              const SizedBox(height: 15),

              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: onRetry,
                  style: FilledButton.styleFrom(
                    backgroundColor: AuthBlue.blue,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Retry'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ProfileForm extends StatefulWidget {
  const _ProfileForm({
    required this.api,
    required this.profile,
    this.avatarApi,
  });
  final MyProfileApi api;
  final MyAvatarApi? avatarApi;
  final MyProfile profile;

  @override
  State<_ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends State<_ProfileForm> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.profile.displayName);
  late final _bio = TextEditingController(text: widget.profile.bio);
  bool _saving = false;
  bool _uploading = false;
  bool _reloadRequired = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _bio.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || _reloadRequired || !_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.api.update(
        displayName: _name.text,
        bio: _bio.text.trim().isEmpty ? null : _bio.text,
      );
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop(true);
      }
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _reloadRequired = switch (error.kind) {
          ApiError.rejected || ApiError.unavailable => false,
          _ => true,
        };
        _error = switch (error.kind) {
          ApiError.unauthorized ||
          ApiError.forbidden => 'Your account cannot update this profile.',
          ApiError.rejected => 'The service rejected these profile details.',
          ApiError.unavailable => 'Profile editing is unavailable right now.',
          _ => 'The save could not be confirmed. Reopen Edit Profile to check.',
        };
      });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _uploadAvatar() async {
    if (_uploading || widget.avatarApi == null) return;
    final photo = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 800,
      maxHeight: 800,
      imageQuality: 75,
    );
    if (photo == null || !mounted) return;
    setState(() {
      _uploading = true;
      _error = null;
    });
    try {
      final bytes = await photo.readAsBytes();
      final name = photo.name.toLowerCase();
      final type = name.endsWith('.png')
          ? 'image/png'
          : name.endsWith('.webp')
          ? 'image/webp'
          : 'image/jpeg';
      await widget.avatarApi!.update(contentType: type, bytes: bytes);
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException {
      if (mounted) {
        setState(
          () => _error =
              'Avatar could not be uploaded. Use a JPEG, PNG or WebP under 512 KB.',
        );
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: WayhunterLayout.medium,
      children: [
        if (widget.avatarApi != null)
          OutlinedButton.icon(
            onPressed: _uploading ? null : _uploadAvatar,
            icon: const Icon(Icons.camera_alt_outlined),
            label: Text(_uploading ? 'Uploading…' : 'Change profile photo'),
          ),
        TextFormField(
          controller: _name,
          enabled: !_saving,
          decoration: authInputDecoration('Display name', Icons.person_outline),
          validator: (value) {
            final length = value?.trim().length ?? 0;
            return length == 0 || length > 200
                ? 'Enter a display name from 1 to 200 characters.'
                : null;
          },
        ),
        TextFormField(
          controller: _bio,
          enabled: !_saving,
          decoration: authInputDecoration('Bio', Icons.edit_note_outlined),
          minLines: 2,
          maxLines: 5,
          validator: (value) => (value?.length ?? 0) > 500
              ? 'Enter a bio up to 500 characters.'
              : null,
        ),
        if (_error case final message?)
          Semantics(liveRegion: true, child: Text(message)),
        RoyalGoldButton(
          label: _saving ? 'Saving profile...' : 'Save profile',
          onPressed: _saving || _reloadRequired ? null : _save,
          loading: _saving,
        ),
      ],
    ),
  );
}

class _ProfileDetails extends StatefulWidget {
  const _ProfileDetails({
    required this.profile,
    this.avatarApi,
    required this.onEdit,
  });

  final MyProfile profile;
  final MyAvatarApi? avatarApi;
  final VoidCallback onEdit;

  @override
  State<_ProfileDetails> createState() => _ProfileDetailsState();
}

class _ProfileDetailsState extends State<_ProfileDetails> {
  late final _avatar = widget.avatarApi?.read();

  @override
  Widget build(BuildContext context) {
    final profile = widget.profile;

    return RoyalGoldEffect(
      mode: RoyalGoldMode.frame,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          borderRadius: ImperialDesign.cardRadius,
          color: Colors.white,
          border: Border.all(color: ImperialDesign.sapphire, width: 1.2),
          boxShadow: const [
            BoxShadow(
              color: Color(0x22164A87),
              blurRadius: 18,
              offset: Offset(0, 5),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 92,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  const Positioned.fill(
                    child: CustomPaint(painter: _ProfileGoldenCurvePainter()),
                  ),
                  SizedBox(
                    width: 96,
                    height: 92,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        _GoldenProfileRing(
                          child: _ProfileAvatar(
                            future: _avatar,
                            profile: profile,
                          ),
                        ),
                        if (widget.avatarApi != null)
                          Positioned(
                            right: 5,
                            bottom: 8,
                            child: Material(
                              color: const Color(0xFF536B7A),
                              shape: const CircleBorder(
                                side: BorderSide(color: Colors.white, width: 2),
                              ),
                              child: InkWell(
                                customBorder: const CircleBorder(),
                                onTap: widget.onEdit,
                                child: const Padding(
                                  padding: EdgeInsets.all(9),
                                  child: Icon(
                                    Icons.camera_alt_outlined,
                                    color: Colors.white,
                                    size: 17,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 4),

            Text(
              profile.displayName,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AuthBlue.navy,
                fontSize: 22,
                fontWeight: FontWeight.w900,
              ),
            ),

            const SizedBox(height: 3),

            const Text(
              'WAYHUNTER Member',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Color(0xFF536B7A),
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),

            const SizedBox(height: 3),

            Text(
              profile.email,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFF536B7A), fontSize: 12),
            ),

            if (profile.bio case final String bio
                when bio.trim().isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                bio,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AuthBlue.navy, fontSize: 12),
              ),
            ],

            if (profile.phoneNumber case final String phone
                when phone.trim().isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(
                phone,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AuthBlue.navy, fontSize: 12),
              ),
            ],

            const SizedBox(height: 7),

            RoyalGoldButton(label: 'Edit Profile', onPressed: widget.onEdit),
          ],
        ),
      ),
    );
  }
}

class _ProfileGoldenCurvePainter extends CustomPainter {
  const _ProfileGoldenCurvePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AuthBlue.gold.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;

    for (int i = 0; i < 2; i++) {
      final offset = i * 7.0;

      final path = Path()
        ..moveTo(0, size.height * 0.86 + offset)
        ..quadraticBezierTo(
          size.width * 0.37,
          -size.height * 0.40 + offset,
          size.width,
          size.height * 0.28 + offset,
        );

      canvas.drawPath(path, paint);
    }

    final sparkle = Paint()
      ..color = AuthBlue.gold
      ..strokeWidth = 1.3
      ..strokeCap = StrokeCap.round;

    final points = [
      Offset(size.width * 0.19, size.height * 0.24),
      Offset(size.width * 0.75, size.height * 0.15),
      Offset(size.width * 0.84, size.height * 0.64),
      Offset(size.width * 0.24, size.height * 0.80),
    ];

    for (final point in points) {
      canvas.drawLine(
        point - const Offset(4, 0),
        point + const Offset(4, 0),
        sparkle,
      );

      canvas.drawLine(
        point - const Offset(0, 4),
        point + const Offset(0, 4),
        sparkle,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ProfileGoldenCurvePainter oldDelegate) => false;
}

class _GoldenProfileRing extends StatefulWidget {
  const _GoldenProfileRing({required this.child});

  final Widget child;

  @override
  State<_GoldenProfileRing> createState() => _GoldenProfileRingState();
}

class _GoldenProfileRingState extends State<_GoldenProfileRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 5),
  );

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

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 80,
      height: 80,
      child: Stack(
        alignment: Alignment.center,
        children: [
          AnimatedBuilder(
            animation: _controller,
            builder: (_, _) => Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: SweepGradient(
                  transform: GradientRotation(_controller.value * 6.283185307),
                  colors: const [
                    AuthBlue.darkGold,
                    AuthBlue.gold,
                    Color(0xFFFFF7D8),
                    AuthBlue.gold,
                    AuthBlue.darkGold,
                  ],
                ),
                boxShadow: const [
                  BoxShadow(color: Color(0x44D4AF37), blurRadius: 12),
                ],
              ),
            ),
          ),
          Container(
            width: 72,
            height: 72,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white,
            ),
            padding: const EdgeInsets.all(3),
            child: FittedBox(child: widget.child),
          ),
        ],
      ),
    );
  }
}

class _ProfileAvatar extends StatelessWidget {
  const _ProfileAvatar({required this.future, required this.profile});
  final Future<Uint8List?>? future;
  final MyProfile profile;

  @override
  Widget build(BuildContext context) {
    Widget fallback() => const CircleAvatar(
      radius: 30,
      backgroundColor: AuthBlue.mist,
      foregroundColor: AuthBlue.blue,
      child: Icon(Icons.person_outline, size: 30),
    );
    if (future case final avatarFuture?) {
      return FutureBuilder<Uint8List?>(
        future: avatarFuture,
        builder: (_, snapshot) {
          if (snapshot.data case final bytes?) {
            return CircleAvatar(
              radius: 30,
              backgroundImage: MemoryImage(bytes),
            );
          }
          if (profile.avatarUrl case final url?) {
            return CircleAvatar(
              radius: 30,
              backgroundImage: NetworkImage(url.toString()),
            );
          }
          return fallback();
        },
      );
    }
    if (profile.avatarUrl case final url?) {
      return CircleAvatar(
        radius: 30,
        backgroundImage: NetworkImage(url.toString()),
      );
    }
    return fallback();
  }
}
