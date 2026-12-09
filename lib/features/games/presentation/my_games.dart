import 'package:wayhunter_mobile/core/widgets/wayhunter_surface.dart';

import 'package:wayhunter_mobile/features/auth/presentation/auth_visuals.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';

import 'package:wayhunter_mobile/core/widgets/wayhunter_controls.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_states.dart';

import 'package:wayhunter_mobile/features/games/domain/games_reader.dart';
import 'package:wayhunter_mobile/features/games/presentation/game_navigation.dart';
import 'package:wayhunter_mobile/app/router/app_routes.dart';
import 'package:wayhunter_mobile/features/wallet/domain/repositories/wallet_reader.dart';

export 'package:wayhunter_mobile/features/games/domain/games_reader.dart'
    show CreatedGameSummary, GameCreationStatus;

class MyGamesScreen extends StatefulWidget {
  const MyGamesScreen({
    super.key,
    this.loadHistory,
    this.loadCoinBalance,
    this.enableDemo = false,
  });

  final Future<List<CreatedGameSummary>> Function()? loadHistory;
  final Future<LiveWalletBalance?> Function()? loadCoinBalance;
  final bool enableDemo;

  @override
  State<MyGamesScreen> createState() => _MyGamesScreenState();
}

class _MyGamesScreenState extends State<MyGamesScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _imperialMotion;

  bool get _motionEnabled =>
      !const bool.fromEnvironment('WAYHUNTER_STATIC_DECORATIONS') &&
      !MediaQuery.of(context).disableAnimations;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_motionEnabled) {
      if (!_imperialMotion.isAnimating) {
        _imperialMotion.repeat();
      }
    } else {
      _imperialMotion.stop();
      _imperialMotion.value = 0;
    }
  }

  Future<LiveWalletBalance?>? _wallet;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();

    _imperialMotion = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    );
    _refreshTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      setState(() {
        _wallet = null;
      });
    });
  }

  @override
  void dispose() {
    _imperialMotion.dispose();
    _refreshTimer?.cancel();
    super.dispose();
  }

  @override
  void didUpdateWidget(MyGamesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.loadCoinBalance != widget.loadCoinBalance) _wallet = null;
  }

  Widget _imperialHeader() {
    return Column(
      children: [
        SizedBox(
          height: 115,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 52),
                  child: Image.asset(
                    'assets/images/branding/wayhunter_logo.png',
                    width: 150,
                    height: 115,
                    fit: BoxFit.contain,
                    semanticLabel: 'WAYHUNTER',
                  ),
                ),
              ),
              Positioned(
                left: 0,
                child: IconButton(
                  tooltip: 'Back',
                  onPressed: () => Navigator.of(context).maybePop(),
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: const Color(0xFF06469C),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: const BorderSide(color: Color(0xFF438CD5)),
                    ),
                  ),
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
              ),
            ],
          ),
        ),
        const Text(
          'REAL WORLD. REAL ADVENTURES.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Color(0xFFB8860B),
            fontSize: 10,
            letterSpacing: 1.6,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _imperialCoin() {
    return AnimatedBuilder(
      animation: _imperialMotion,
      builder: (context, child) {
        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.0015)
            ..rotateY(_imperialMotion.value * 6.283185307),
          child: child,
        );
      },
      child: Container(
        width: 80,
        height: 80,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF976512),
              Color(0xFFFFEDB0),
              Color(0xFFD4A237),
              Color(0xFFFFE8A0),
            ],
          ),
          border: Border.all(color: const Color(0xFFFFD978), width: 3),
          boxShadow: const [
            BoxShadow(color: Color(0x55FFD36A), blurRadius: 15),
          ],
        ),
        child: Center(
          child: Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFFB17C17), width: 2),
            ),
            child: const Center(
              child: Text(
                'W',
                style: TextStyle(
                  color: Color(0xFF90600D),
                  fontSize: 43,
                  fontWeight: FontWeight.w900,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _imperialBalance() {
    final loader = widget.loadCoinBalance;

    return FutureBuilder<LiveWalletBalance?>(
      future: loader == null ? null : (_wallet ??= Future.sync(loader)),
      builder: (context, snapshot) {
        final balance = snapshot.hasError ? null : snapshot.data;

        final available = balance == null ? '--' : '${balance.spendable}';

        final earned = balance == null ? '--' : '${balance.lifetimeEarned}';

        return CustomPaint(
          foregroundPainter: _MyGamesEnergyBorder(
            animation: _imperialMotion,
            radius: _mgImperialRadius,
            width: 1.8,
          ),
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: const BoxDecoration(
              borderRadius: _mgImperialRadius,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFF071B46),
                  Color(0xFF06469C),
                  Color(0xFF147DC8),
                ],
              ),
              boxShadow: [
                BoxShadow(
                  color: Color(0x4006469C),
                  blurRadius: 24,
                  offset: Offset(0, 9),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(
                                Icons.account_balance_wallet_outlined,
                                color: Color(0xFFFFD978),
                                size: 17,
                              ),
                              SizedBox(width: 7),
                              Flexible(
                                child: Text(
                                  'YOUR WALLET',
                                  style: TextStyle(
                                    color: Color(0xFFFFE5A0),
                                    fontSize: 10,
                                    letterSpacing: 1.4,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: available,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 40,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                const TextSpan(
                                  text: ' Coins',
                                  style: TextStyle(
                                    color: Color(0xFFFFE5A0),
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            balance == null
                                ? 'Balance unavailable'
                                : 'Available balance',
                            style: const TextStyle(
                              color: Color(0xFFD4E7FA),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    AnimatedBuilder(
                      animation: _imperialMotion,
                      builder: (context, child) {
                        final glow = 1 - (_imperialMotion.value * 2 - 1).abs();

                        return Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: const Color(
                                  0xFFFFD978,
                                ).withValues(alpha: 0.08 + glow * 0.20),
                                blurRadius: 14 + glow * 20,
                              ),
                            ],
                          ),
                          child: child,
                        );
                      },
                      child: _imperialCoin(),
                    ),
                  ],
                ),
                const SizedBox(height: 17),
                const Divider(color: Color(0x33FFFFFF), height: 1),
                const SizedBox(height: 13),
                Row(
                  children: [
                    const Icon(
                      Icons.trending_up_rounded,
                      color: Color(0xFFFFD978),
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Lifetime earned',
                        style: TextStyle(
                          color: Color(0xFFD4E7FA),
                          fontSize: 12,
                        ),
                      ),
                    ),
                    Text(
                      earned,
                      style: const TextStyle(
                        color: Color(0xFFFFE5A0),
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
                if (snapshot.connectionState == ConnectionState.waiting) ...[
                  const SizedBox(height: 12),
                  const LinearProgressIndicator(
                    color: Color(0xFFFFD978),
                    backgroundColor: Color(0x33000000),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _imperialAction({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    const radius = _mgImperialRadius;
    final isCreator = icon == Icons.flag_outlined;
    final accent = isCreator
        ? const Color(0xFFB8860B)
        : const Color(0xFF06469C);

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: _motionEnabled
          ? const Duration(milliseconds: 550)
          : Duration.zero,
      curve: Curves.easeOutCubic,
      builder: (context, value, child) {
        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, 16 * (1 - value)),
            child: child,
          ),
        );
      },
      child: CustomPaint(
        foregroundPainter: _MyGamesEnergyBorder(
          animation: _imperialMotion,
          radius: radius,
          width: 1.8,
        ),
        child: DecoratedBox(
          decoration: const BoxDecoration(
            borderRadius: radius,
            boxShadow: [
              BoxShadow(
                color: Color(0x2006469C),
                blurRadius: 18,
                offset: Offset(0, 7),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: radius,
            clipBehavior: Clip.antiAlias,
            child: Ink(
              decoration: const BoxDecoration(
                borderRadius: radius,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Colors.white, Color(0xFFFFFFFF), Color(0xFFF0F7FF)],
                ),
              ),
              child: InkWell(
                onTap: onTap,
                splashColor: const Color(0x1806469C),
                child: Padding(
                  padding: const EdgeInsets.all(15),
                  child: Row(
                    children: [
                      Container(
                        width: 53,
                        height: 53,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          gradient: LinearGradient(
                            colors: isCreator
                                ? const [Color(0xFFFFF8E7), Color(0xFFFFE4A0)]
                                : const [Color(0xFFF2F8FF), Color(0xFFD6E9FF)],
                          ),
                          border: Border.all(
                            color: accent.withValues(alpha: 0.22),
                          ),
                        ),
                        child: Icon(icon, color: accent, size: 29),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: const TextStyle(
                                color: Color(0xFF102343),
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              subtitle,
                              style: const TextStyle(
                                color: Color(0xFF526B88),
                                fontSize: 12,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xFFEAF4FF),
                          border: Border.all(color: const Color(0xFFBDD5EF)),
                        ),
                        child: const Icon(
                          Icons.chevron_right_rounded,
                          color: Color(0xFF06469C),
                          size: 22,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final parentTheme = Theme.of(context);

    final theme = parentTheme.copyWith(
      colorScheme: parentTheme.colorScheme.copyWith(
        primary: const Color(0xFF06469C),
        surface: Colors.white,
        onSurface: const Color(0xFF102343),
        onSurfaceVariant: const Color(0xFF526B88),
      ),
      scaffoldBackgroundColor: Colors.transparent,
      textTheme: parentTheme.textTheme.apply(
        bodyColor: const Color(0xFF102343),
        displayColor: const Color(0xFF102343),
      ),
    );

    return Theme(
      data: theme,
      child: AuthBlueBackground(
        child: SizedBox.expand(
          child: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _imperialHeader(),

                      const Text(
                        'YOUR ADVENTURE COLLECTION',
                        style: TextStyle(
                          color: Color(0xFFB8860B),
                          fontSize: 10,
                          letterSpacing: 1.4,
                          fontWeight: FontWeight.w800,
                        ),
                      ),

                      const SizedBox(height: 8),

                      const Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: 'My ',
                              style: TextStyle(color: Color(0xFF102343)),
                            ),
                            TextSpan(
                              text: 'Games',
                              style: TextStyle(color: Color(0xFFB8860B)),
                            ),
                          ],
                        ),
                        style: TextStyle(
                          fontSize: 36,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -1.2,
                        ),
                      ),

                      const SizedBox(height: 5),

                      const Text(
                        'Every adventure tells your story.',
                        style: TextStyle(
                          color: Color(0xFF526B88),
                          fontSize: 13,
                        ),
                      ),

                      const SizedBox(height: 20),

                      _imperialBalance(),

                      const SizedBox(height: 23),

                      const Text(
                        'YOUR GAMING JOURNEY',
                        style: TextStyle(
                          color: Color(0xFF526B88),
                          fontSize: 10,
                          letterSpacing: 1.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),

                      const SizedBox(height: 12),

                      _imperialAction(
                        icon: Icons.explore_outlined,
                        title: 'Explore Games',
                        subtitle: 'Discover approved adventures',
                        onTap: () =>
                            const AppDestination(playGameRoute).open(context),
                      ),

                      const SizedBox(height: 13),

                      _imperialAction(
                        icon: Icons.sports_esports_outlined,
                        title: 'Played Games',
                        subtitle: 'Attempts and pending approvals',
                        onTap: () => const AppDestination(
                          myGameAttemptsRoute,
                        ).open(context),
                      ),

                      const SizedBox(height: 13),

                      _imperialAction(
                        icon: Icons.flag_outlined,
                        title: 'Created Games',
                        subtitle: 'Manage your own adventures',
                        onTap: () => Navigator.of(context).push<void>(
                          MaterialPageRoute<void>(
                            builder: (_) => CreatedGamesScreen(
                              loadHistory: widget.loadHistory,
                              enableDemo: widget.enableDemo,
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(height: 13),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class CreatedGamesScreen extends StatefulWidget {
  const CreatedGamesScreen({
    super.key,
    this.loadHistory,
    this.enableDemo = false,
  });

  final Future<List<CreatedGameSummary>> Function()? loadHistory;
  final bool enableDemo;

  @override
  State<CreatedGamesScreen> createState() => _CreatedGamesScreenState();
}

class _CreatedGamesScreenState extends State<CreatedGamesScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion;
  Timer? _refreshTimer;
  bool _showDemo = false;

  @override
  void initState() {
    super.initState();

    _motion = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    );

    _refreshTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (!mounted || ModalRoute.of(context)?.isCurrent != true || _showDemo) {
        return;
      }
      setState(() => _history = null);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final enabled =
        !const bool.fromEnvironment('WAYHUNTER_STATIC_DECORATIONS') &&
        !MediaQuery.of(context).disableAnimations;

    if (enabled) {
      if (!_motion.isAnimating) _motion.repeat();
    } else {
      _motion.stop();
      _motion.value = 0;
    }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _motion.dispose();
    super.dispose();
  }

  Widget _header() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: double.infinity,
          height: 125,
          child: Stack(
            alignment: Alignment.center,
            children: [
              const Positioned.fill(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 45),
                  child: Center(child: AuthBrand(compact: true)),
                ),
              ),
              Positioned(
                left: 0,
                top: 40,
                child: IconButton(
                  tooltip: 'Back',
                  onPressed: () => Navigator.of(context).maybePop(),
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: const Color(0xFF06469C),
                    fixedSize: const Size(44, 44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: const BorderSide(color: Color(0xFF438CD5)),
                    ),
                  ),
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
              ),
            ],
          ),
        ),
        const Text(
          'REAL WORLD. REAL ADVENTURES.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Color(0xFFB8860B),
            fontSize: 10,
            letterSpacing: 1.5,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }

  Widget _creatorBanner() {
    final radius = _mgImperialRadius;

    return CustomPaint(
      foregroundPainter: _MyGamesEnergyBorder(
        animation: _motion,
        radius: radius,
        width: 1.8,
      ),
      child: Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF071B46), Color(0xFF06469C), Color(0xFF147DC8)],
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x3306469C),
              blurRadius: 20,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          children: [
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'CREATOR COLLECTION',
                    style: TextStyle(
                      color: Color(0xFFFFE5A0),
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.4,
                    ),
                  ),
                  SizedBox(height: 12),
                  Text(
                    'My Adventures',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 25,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  SizedBox(height: 7),
                  Text(
                    'Track your game submissions and approval status.',
                    style: TextStyle(
                      color: Color(0xFFD4E7FA),
                      fontSize: 12,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            AnimatedBuilder(
              animation: _motion,
              builder: (context, child) => Transform.rotate(
                angle: 0.08 * (1 - 2 * (_motion.value - 0.5).abs()),
                child: child,
              ),
              child: const Icon(
                Icons.emoji_events_rounded,
                color: Color(0xFFFFD978),
                size: 65,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: AuthBlueBackground(
        child: SafeArea(
          child: RefreshIndicator(
            color: const Color(0xFF06469C),
            onRefresh: () async {
              final loader = widget.loadHistory;
              if (loader == null || _showDemo) return;
              final future = Future.sync(loader);
              setState(() => _history = future);
              try {
                await future;
              } catch (_) {
                // FutureBuilder displays the actual request error.
              }
            },
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 30),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _header(),
                      const SizedBox(height: 24),
                      const Text(
                        'CREATOR STUDIO',
                        style: TextStyle(
                          color: Color(0xFFB8860B),
                          fontSize: 10,
                          letterSpacing: 1.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 7),
                      const Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: 'Created ',
                              style: TextStyle(color: Color(0xFF102343)),
                            ),
                            TextSpan(
                              text: 'Games',
                              style: TextStyle(color: Color(0xFFB8860B)),
                            ),
                          ],
                        ),
                        style: TextStyle(
                          fontSize: 34,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -1,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Your adventures. Your legacy.',
                        style: TextStyle(
                          color: Color(0xFF526B88),
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 22),
                      _creatorBanner(),
                      const SizedBox(height: 25),
                      _imperialCreatedHistory(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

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

  Widget _imperialCreatedHistory() {
    if (_showDemo && widget.enableDemo) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          const WayhunterStatusIndicator(
            label: 'Development demo data',
            tone: WayhunterStatusTone.info,
          ),
          WayhunterButton.secondary(
            label: 'Return to My Games',
            onPressed: () => setState(() => _showDemo = false),
          ),
          for (final game in _examples)
            _GameHistoryCard(game: game, animation: _motion, demo: true),
        ],
      );
    }

    final loader = widget.loadHistory;

    if (loader == null) {
      return WayhunterUnavailableView(
        title: 'Game history unavailable',
        message:
            'Your games will appear when the '
            'history service is connected.',
        action: widget.enableDemo
            ? WayhunterButton.secondary(
                label: 'View development demo',
                onPressed: () => setState(() => _showDemo = true),
              )
            : null,
      );
    }

    return FutureBuilder<List<CreatedGameSummary>>(
      future: _history ??= Future.sync(loader),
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
                'Games you submit for creation review '
                'will appear here.',
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 13,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Created Games',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF102343),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Refresh created games',
                  color: const Color(0xFF06469C),
                  onPressed: () => setState(() => _history = null),
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ],
            ),
            for (final game in games)
              _GameHistoryCard(game: game, animation: _motion),
          ],
        );
      },
    );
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
  const _GameHistoryCard({
    required this.game,
    required this.animation,
    this.demo = false,
  });

  final CreatedGameSummary game;
  final Animation<double> animation;
  final bool demo;

  @override
  Widget build(BuildContext context) {
    final (label, accent, icon, message) = switch (game.status) {
      GameCreationStatus.pending => (
        'Pending Admin Review',
        const Color(0xFFB8860B),
        Icons.schedule_rounded,
        'Awaiting Admin creation review.',
      ),
      GameCreationStatus.approved => (
        'Approved',
        const Color(0xFF18764B),
        Icons.verified_rounded,
        'Creation approved by Admin.',
      ),
      GameCreationStatus.rejected => (
        'Rejected',
        const Color(0xFFB42318),
        Icons.cancel_outlined,
        game.rejectionReason ?? 'Review reason unavailable.',
      ),
      GameCreationStatus.archived => (
        'Archived',
        const Color(0xFF526B88),
        Icons.archive_outlined,
        'Retained in your history after expiry.',
      ),
      GameCreationStatus.draft => (
        'Draft',
        const Color(0xFF06469C),
        Icons.edit_note_rounded,
        'Your adventure is saved as a draft.',
      ),
      GameCreationStatus.disabled => (
        'Disabled',
        const Color(0xFF526B88),
        Icons.block_rounded,
        'Game currently disabled.',
      ),
    };

    return CustomPaint(
      foregroundPainter: _MyGamesEnergyBorder(
        animation: animation,
        radius: _mgImperialRadius,
        width: 1.8,
      ),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: const BoxDecoration(
          borderRadius: _mgImperialRadius,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFFFFFFF), Color(0xFFFFFFFF), Color(0xFFF5FAFF)],
          ),
          boxShadow: [
            BoxShadow(
              color: Color(0x3306469C),
              blurRadius: 20,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    color: const Color(0xFFEAF4FF),
                    border: Border.all(color: const Color(0x55FFD978)),
                  ),
                  child: const Icon(
                    Icons.sports_esports_rounded,
                    color: Color(0xFFB8860B),
                    size: 27,
                  ),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'YOUR ADVENTURE',
                        style: TextStyle(
                          color: Color(0xFFB8860B),
                          fontSize: 11,
                          letterSpacing: 1.3,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        game.title,
                        style: const TextStyle(
                          color: Color(0xFF102343),
                          fontSize: 23,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
                AnimatedBuilder(
                  animation: animation,
                  builder: (context, child) {
                    final glow = 1 - (animation.value * 2 - 1).abs();

                    return Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFFEAF4FF),
                        boxShadow: [
                          BoxShadow(
                            color: accent.withValues(alpha: 0.10 + glow * 0.23),
                            blurRadius: 10 + glow * 12,
                          ),
                        ],
                      ),
                      child: child,
                    );
                  },
                  child: Icon(icon, color: accent, size: 25),
                ),
              ],
            ),
            const SizedBox(height: 17),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: accent.withValues(alpha: 0.65)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, color: accent, size: 15),
                  const SizedBox(width: 7),
                  Flexible(
                    child: Text(
                      label,
                      style: TextStyle(
                        color: accent,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            const Divider(color: Color(0xFFD6E4F2), height: 1),
            const SizedBox(height: 13),
            Text(
              message,
              style: const TextStyle(
                color: Color(0xFF526B88),
                fontSize: 15,
                height: 1.6,
              ),
            ),
            if (game.expiresAt case final expiry?) ...[
              const SizedBox(height: 12),
              Text(
                'Expiry: ${MaterialLocalizations.of(context).formatMediumDate(expiry.toLocal())}',
                style: const TextStyle(color: Color(0xFFB8860B), fontSize: 11),
              ),
            ],
            if (demo) ...[
              const SizedBox(height: 8),
              const Text(
                'Development example',
                style: TextStyle(color: Color(0xFF526B88), fontSize: 11),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

const _mgImperialRadius = BorderRadius.only(
  topLeft: Radius.circular(9),
  topRight: Radius.circular(30),
  bottomLeft: Radius.circular(30),
  bottomRight: Radius.circular(9),
);

class _MyGamesEnergyBorder extends CustomPainter {
  _MyGamesEnergyBorder({
    required this.animation,
    required this.radius,
    required this.width,
  }) : super(repaint: animation);

  final Animation<double> animation;
  final BorderRadius radius;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= width || size.height <= width) {
      return;
    }

    final rect = (Offset.zero & size).deflate(width / 2);

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..isAntiAlias = true
      ..shader = SweepGradient(
        colors: const [
          Color(0xFF438CD5),
          Color(0xFF438CD5),
          Color(0xFF008CFF),
          Color(0xFF7DE3FF),
          Color(0xFFE1F9FF),
          Color(0xFF008CFF),
          Color(0xFF438CD5),
          Color(0xFF438CD5),
        ],
        stops: const [0, 0.15, 0.24, 0.30, 0.34, 0.40, 0.49, 1],
        transform: GradientRotation(animation.value * 12.566370614),
      ).createShader(rect);

    canvas.drawRRect(radius.toRRect(rect), paint);
  }

  @override
  bool shouldRepaint(covariant _MyGamesEnergyBorder oldDelegate) =>
      oldDelegate.animation != animation ||
      oldDelegate.radius != radius ||
      oldDelegate.width != width;
}
