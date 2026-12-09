import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'game_imperial_ui.dart';
import 'package:wayhunter_mobile/features/auth/presentation/auth_visuals.dart';
import 'package:wayhunter_mobile/app/router/app_routes.dart';
import 'package:wayhunter_mobile/core/theme/wayhunter_tokens.dart';

const createGameRoute = 'games.create';
const playGameRoute = 'games.play';
const gameDetailsRoute = 'games.details';
const myGameAttemptsRoute = 'games.myAttempts';
const gameAttemptPreviewRoute = 'games.attemptPreview';

const _arenaNavy = Color(0xFF102343);
const _arenaBlue = Color(0xFF06469C);
const _arenaSapphire = Color(0xFF438CD5);
const _arenaGold = Color(0xFFB8860B);

const _arenaRadius = BorderRadius.only(
  topLeft: Radius.circular(9),
  topRight: Radius.circular(32),
  bottomLeft: Radius.circular(32),
  bottomRight: Radius.circular(9),
);

bool _arenaMotion(BuildContext context) {
  return !const bool.fromEnvironment('WAYHUNTER_STATIC_DECORATIONS') &&
      !MediaQuery.of(context).disableAnimations;
}

// ============================================================
// IMPERIAL GAMING ARENA
// ============================================================

class GameZoneScreen extends StatefulWidget {
  const GameZoneScreen({super.key, this.onBack});

  final VoidCallback? onBack;

  @override
  State<GameZoneScreen> createState() => _GameZoneScreenState();
}

class _GameZoneScreenState extends State<GameZoneScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion;

  @override
  void initState() {
    super.initState();

    _motion = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (_arenaMotion(context)) {
      if (!_motion.isAnimating) {
        _motion.repeat();
      }
    } else {
      _motion.stop();
      _motion.value = 0;
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  void _showGameRules(BuildContext context) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const _HowToPlayScreen()),
    );
  }

  Widget _entrance(Widget child, int milliseconds) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: _arenaMotion(context)
          ? Duration(milliseconds: milliseconds)
          : Duration.zero,
      curve: Curves.easeOutCubic,
      builder: (context, value, content) {
        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, 16 * (1 - value)),
            child: content,
          ),
        );
      },
      child: child,
    );
  }

  Widget _header() {
    return Column(
      children: [
        SizedBox(
          height: 120,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 54),
                  child: Image.asset(
                    'assets/images/branding/wayhunter_logo.png',
                    width: 150,
                    height: 120,
                    fit: BoxFit.contain,
                    semanticLabel: 'WAYHUNTER',
                  ),
                ),
              ),
              Positioned(
                left: 0,
                child: IconButton(
                  tooltip: 'Back to home',
                  onPressed: widget.onBack ?? () => Navigator.maybePop(context),
                  style: IconButton.styleFrom(
                    foregroundColor: _arenaBlue,
                    backgroundColor: Colors.white,
                    fixedSize: const Size(46, 46),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: const BorderSide(color: _arenaSapphire),
                    ),
                  ),
                  icon: const Icon(Icons.arrow_back_rounded, size: 23),
                ),
              ),
            ],
          ),
        ),

        const Text(
          'REAL WORLD. REAL ADVENTURES.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: _arenaGold,
            fontSize: 10,
            letterSpacing: 1.8,
            fontWeight: FontWeight.w800,
          ),
        ),

        const SizedBox(height: 18),
      ],
    );
  }

  Widget _title() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          label: 'Game Zone',
          child: const Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: 'Game ',
                  style: TextStyle(color: _arenaNavy),
                ),
                TextSpan(
                  text: 'Arena',
                  style: TextStyle(color: _arenaGold),
                ),
              ],
            ),
            style: TextStyle(
              fontSize: 36,
              height: 1.1,
              fontWeight: FontWeight.w900,
              letterSpacing: -1.2,
            ),
          ),
        ),

        const SizedBox(height: 7),

        const Text(
          'Your next adventure starts here.',
          style: TextStyle(
            color: Color(0xFF526B88),
            fontSize: 13,
            height: 1.4,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  Widget _hero() {
    return Container(
      decoration: const BoxDecoration(
        borderRadius: _arenaRadius,
        boxShadow: [
          BoxShadow(
            color: Color(0x3206469C),
            blurRadius: 24,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: _arenaRadius,
        child: Stack(
          children: [
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFF081D49),
                      Color(0xFF06469C),
                      Color(0xFF147DC8),
                    ],
                  ),
                ),
              ),
            ),

            Positioned.fill(
              child: IgnorePointer(
                child: RepaintBoundary(
                  child: CustomPaint(painter: _ArenaHeroPainter(_motion)),
                ),
              ),
            ),

            Padding(
              padding: const EdgeInsets.all(19),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'EXPLORE  •  DISCOVER  •  WIN',
                    style: TextStyle(
                      color: Color(0xFFFFE5A0),
                      fontSize: 9,
                      letterSpacing: 1,
                      fontWeight: FontWeight.w800,
                    ),
                  ),

                  const SizedBox(height: 18),

                  LayoutBuilder(
                    builder: (context, constraints) {
                      final largeText =
                          MediaQuery.textScalerOf(context).scale(16) > 20;

                      const description = Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Ready for your next challenge?',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 25,
                              fontWeight: FontWeight.w900,
                              height: 1.18,
                            ),
                          ),

                          SizedBox(height: 10),

                          Text(
                            'Explore real places. Follow clues.',
                            style: TextStyle(
                              color: Color(0xFFD4E7FA),
                              fontSize: 12,
                              height: 1.4,
                            ),
                          ),
                        ],
                      );

                      if (largeText || constraints.maxWidth < 235) {
                        return Column(
                          children: [
                            _ArenaTrophy(animation: _motion, size: 90),
                            const SizedBox(height: 14),
                            description,
                          ],
                        );
                      }

                      return Row(
                        children: [
                          const Expanded(child: description),

                          const SizedBox(width: 6),

                          _ArenaTrophy(animation: _motion, size: 96),
                        ],
                      );
                    },
                  ),

                  const SizedBox(height: 22),

                  _ArenaGoldButton(
                    animation: _motion,
                    label: 'Play game',
                    onTap: () =>
                        const AppDestination(playGameRoute).open(context),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _actions() {
    final largeText = MediaQuery.textScalerOf(context).scale(16) > 20;

    final create = _ArenaMenuCard(
      icon: Icons.add_circle_outline_rounded,
      title: 'Create game',
      subtitle: 'Build a challenge',
      animation: _motion,
      onTap: () => const AppDestination(createGameRoute).open(context),
    );

    final games = _ArenaMenuCard(
      icon: Icons.description_outlined,
      title: 'My Games',
      subtitle: 'Manage challenges',
      animation: _motion,
      phase: 0.5,
      onTap: () => const AppDestination(AppRoutes.myGames).open(context),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (largeText || constraints.maxWidth < 270) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [create, const SizedBox(height: 12), games],
          );
        }

        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: create),
              const SizedBox(width: 12),
              Expanded(child: games),
            ],
          ),
        );
      },
    );
  }

  Widget _guide() {
    return _ArenaPress(
      onTap: () => _showGameRules(context),
      radius: BorderRadius.circular(15),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: _arenaSapphire),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1406469C),
              blurRadius: 12,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: const Row(
          children: [
            Icon(Icons.info_outline_rounded, color: _arenaBlue, size: 23),

            SizedBox(width: 12),

            Expanded(
              child: Text(
                'How to play',
                style: TextStyle(
                  color: _arenaNavy,
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),

            Icon(Icons.arrow_forward_rounded, size: 19, color: _arenaBlue),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AuthBlueBackground(
      child: SizedBox.expand(
        child: SafeArea(
          bottom: false,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final horizontal = constraints.maxWidth < 380 ? 14.0 : 18.0;

              return SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(horizontal, 0, horizontal, 22),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: WayhunterLayout.contentWidth,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _entrance(_header(), 300),

                        const SizedBox(height: 4),

                        _entrance(_title(), 400),

                        const SizedBox(height: 16),

                        _entrance(_hero(), 550),

                        const SizedBox(height: 16),

                        _entrance(_actions(), 650),

                        const SizedBox(height: 12),

                        _entrance(_guide(), 750),

                        const SizedBox(height: 10),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

// ============================================================
// SMOOTH PRESS ANIMATION
// ============================================================

class _ArenaPress extends StatefulWidget {
  const _ArenaPress({
    required this.child,
    required this.onTap,
    required this.radius,
  });

  final Widget child;
  final VoidCallback onTap;
  final BorderRadius radius;

  @override
  State<_ArenaPress> createState() => _ArenaPressState();
}

class _ArenaPressState extends State<_ArenaPress> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: _pressed ? 0.96 : 1,
      duration: _arenaMotion(context)
          ? const Duration(milliseconds: 150)
          : Duration.zero,
      curve: Curves.easeOutCubic,
      child: Semantics(
        button: true,
        child: Material(
          color: Colors.transparent,
          borderRadius: widget.radius,
          child: InkWell(
            borderRadius: widget.radius,
            onTap: widget.onTap,
            splashFactory: NoSplash.splashFactory,
            highlightColor: Colors.transparent,
            onHighlightChanged: (pressed) {
              if (mounted) {
                setState(() {
                  _pressed = pressed;
                });
              }
            },
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

// ============================================================
// GOLD PLAY BUTTON
// BLUE BORDER ANIMATION ONLY
// NO SURFACE SHINE OR MOVING OVERLAY
// ============================================================

class _ArenaGoldButton extends StatelessWidget {
  const _ArenaGoldButton({
    required this.animation,
    required this.label,
    required this.onTap,
  });

  final Animation<double> animation;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(15);

    return _ArenaPress(
      radius: radius,
      onTap: onTap,
      child: CustomPaint(
        foregroundPainter: _ArenaEnergyBorder(
          animation: animation,
          radius: radius,
          width: 2.4,
          electric: true,
        ),
        child: Container(
          constraints: const BoxConstraints(minHeight: 55),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
          decoration: BoxDecoration(
            borderRadius: radius,
            gradient: const LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [Color(0xFFBC8A25), Color(0xFFE6C66F), Color(0xFFFFEAB0)],
            ),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.play_arrow_rounded,
                color: Color(0xFF352500),
                size: 25,
              ),

              const SizedBox(width: 8),

              Expanded(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFF352500),
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),

              const Icon(
                Icons.arrow_forward_rounded,
                color: Color(0xFF352500),
                size: 21,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
// WHITE SAPPHIRE PRECISION CUT MENU CARDS
// ============================================================

class _ArenaMenuCard extends StatelessWidget {
  const _ArenaMenuCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.animation,
    required this.onTap,
    this.phase = 0,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Animation<double> animation;
  final VoidCallback onTap;
  final double phase;

  @override
  Widget build(BuildContext context) {
    return _ArenaPress(
      radius: _arenaRadius,
      onTap: onTap,
      child: CustomPaint(
        foregroundPainter: _ArenaEnergyBorder(
          animation: animation,
          radius: _arenaRadius,
          width: 1.4,
          phase: phase,
          electric: false,
        ),
        child: Container(
          constraints: const BoxConstraints(minHeight: 140),
          padding: const EdgeInsets.all(16),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: _arenaRadius,
            boxShadow: [
              BoxShadow(
                color: Color(0x1806469C),
                blurRadius: 15,
                offset: Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 43,
                height: 43,
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF3FF),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, size: 27, color: _arenaBlue),
              ),

              const SizedBox(height: 13),

              Text(
                title,
                style: const TextStyle(
                  color: _arenaNavy,
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                ),
              ),

              const SizedBox(height: 6),

              Text(
                subtitle,
                style: const TextStyle(
                  color: Color(0xFF526B88),
                  fontSize: 11,
                  height: 1.4,
                ),
              ),

              const SizedBox(height: 9),

              const Align(
                alignment: Alignment.centerRight,
                child: Icon(
                  Icons.arrow_outward_rounded,
                  color: _arenaBlue,
                  size: 19,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
// SINGLE BLUE MOVING ENERGY BORDER
// ============================================================

class _ArenaEnergyBorder extends CustomPainter {
  _ArenaEnergyBorder({
    required this.animation,
    required this.radius,
    required this.width,
    required this.electric,
    this.phase = 0,
  }) : super(repaint: animation);

  final Animation<double> animation;
  final BorderRadius radius;
  final double width;
  final bool electric;
  final double phase;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= width || size.height <= width) {
      return;
    }

    final rect = (Offset.zero & size).deflate(width / 2);

    final shape = radius.toRRect(rect);

    final angle = ((animation.value * 4 + phase) % 1) * math.pi * 2;

    final colors = electric
        ? const [
            Color(0xFF74B5DF),
            Color(0xFF74B5DF),
            Color(0xFF007BFF),
            Color(0xFF52D9FF),
            Color(0xFFE1F9FF),
            Color(0xFF008CFF),
            Color(0xFF74B5DF),
            Color(0xFF74B5DF),
          ]
        : const [
            _arenaSapphire,
            _arenaSapphire,
            Color(0xFF008CFF),
            Color(0xFF85DFFF),
            Color(0xFFE5F8FF),
            _arenaSapphire,
            _arenaSapphire,
            _arenaSapphire,
          ];

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..isAntiAlias = true
      ..shader = SweepGradient(
        colors: colors,
        stops: const [0, 0.12, 0.20, 0.26, 0.30, 0.35, 0.45, 1],
        transform: GradientRotation(angle),
      ).createShader(rect);

    // Draw the border only.
    // No animated fill, shine or outer glow.
    canvas.drawRRect(shape, paint);
  }

  @override
  bool shouldRepaint(covariant _ArenaEnergyBorder oldDelegate) {
    return oldDelegate.animation != animation ||
        oldDelegate.radius != radius ||
        oldDelegate.width != width ||
        oldDelegate.electric != electric ||
        oldDelegate.phase != phase;
  }
}

// ============================================================
// GOLDEN FLOATING TROPHY
// ============================================================

class _ArenaTrophy extends StatelessWidget {
  const _ArenaTrophy({required this.animation, required this.size});

  final Animation<double> animation;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: AnimatedBuilder(
        animation: animation,
        builder: (context, child) {
          final angle = animation.value * math.pi * 8;

          return Transform.translate(
            offset: Offset(0, math.sin(angle) * 4.5),
            child: Transform.rotate(
              angle: math.sin(angle) * 0.045,
              child: child,
            ),
          );
        },
        child: RepaintBoundary(
          child: CustomPaint(
            painter: const _ArenaTrophyPainter(),
            size: Size.square(size),
          ),
        ),
      ),
    );
  }
}

class _ArenaTrophyPainter extends CustomPainter {
  const _ArenaTrophyPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();

    canvas.scale(size.width / 120, size.height / 120);

    final gold = Paint()
      ..shader = const LinearGradient(
        colors: [
          Color(0xFF9D6911),
          Color(0xFFFFE8A0),
          Color(0xFFFFCB45),
          Color(0xFFAC7314),
        ],
        stops: [0, 0.32, 0.64, 1],
      ).createShader(const Rect.fromLTWH(12, 0, 96, 120));

    final handles = Path()
      ..moveTo(34, 26)
      ..lineTo(19, 26)
      ..quadraticBezierTo(7, 26, 15, 43)
      ..quadraticBezierTo(21, 56, 39, 57)
      ..moveTo(86, 26)
      ..lineTo(101, 26)
      ..quadraticBezierTo(113, 26, 105, 43)
      ..quadraticBezierTo(99, 56, 81, 57);

    canvas.drawPath(
      handles,
      Paint()
        ..color = const Color(0xFFFFCE59)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round,
    );

    final cup = Path()
      ..moveTo(30, 14)
      ..lineTo(90, 14)
      ..lineTo(85, 44)
      ..quadraticBezierTo(83, 65, 66, 75)
      ..lineTo(66, 89)
      ..lineTo(82, 89)
      ..lineTo(82, 98)
      ..lineTo(38, 98)
      ..lineTo(38, 89)
      ..lineTo(54, 89)
      ..lineTo(54, 75)
      ..quadraticBezierTo(37, 65, 35, 44)
      ..close();

    canvas.drawPath(cup, gold);

    canvas.drawPath(
      cup,
      Paint()
        ..color = const Color(0xFFFFE6A0)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    final star = Path();

    for (var i = 0; i < 10; i++) {
      final angle = -math.pi / 2 + i * math.pi / 5;

      final radius = i.isEven ? 15.0 : 6.8;

      final point = Offset(
        60 + math.cos(angle) * radius,
        43 + math.sin(angle) * radius,
      );

      if (i == 0) {
        star.moveTo(point.dx, point.dy);
      } else {
        star.lineTo(point.dx, point.dy);
      }
    }

    star.close();

    canvas.drawPath(star, Paint()..color = const Color(0xFFFFF0B9));

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(27, 98, 66, 13),
        const Radius.circular(3),
      ),
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF73501A), Color(0xFFD5A43B), Color(0xFF916014)],
        ).createShader(const Rect.fromLTWH(27, 98, 66, 13)),
    );

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(46, 101, 28, 6),
        const Radius.circular(1),
      ),
      Paint()..color = const Color(0xFFFFDF87),
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ArenaTrophyPainter oldDelegate) => false;
}

// ============================================================
// HERO ROTATING ENERGY RINGS
// ============================================================

class _ArenaHeroPainter extends CustomPainter {
  _ArenaHeroPainter(this.animation) : super(repaint: animation);

  final Animation<double> animation;

  @override
  void paint(Canvas canvas, Size size) {
    final t = animation.value * math.pi * 2;

    final center = Offset(size.width * 0.79, size.height * 0.36);

    for (var i = 0; i < 4; i++) {
      final radius = 48.0 + i * 14;

      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.035 + i * 0.007)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 10,
      );
    }

    final ringPaint = Paint()
      ..color = const Color(0xBBFFD36A)
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    for (var i = 0; i < 48; i++) {
      final start = i * math.pi * 2 / 48 + t;

      canvas.drawArc(
        Rect.fromCircle(center: center, radius: 67),
        start,
        0.045,
        false,
        ringPaint,
      );
    }

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: 82),
      -t,
      math.pi * 0.75,
      false,
      Paint()
        ..color = const Color(0x5589D8FF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8,
    );
  }

  @override
  bool shouldRepaint(covariant _ArenaHeroPainter oldDelegate) {
    return oldDelegate.animation != animation;
  }
}

// ============================================================
// IMPERIAL FUSION ADVENTURE BACKGROUND
// SILK WAVES + GOLDEN PARTICLES + DECORATIVE ROUTE
// ============================================================

// ============================================================
// EXISTING HOW TO PLAY SCREEN - PRESERVED
// ============================================================

class _HowToPlayScreen extends StatelessWidget {
  const _HowToPlayScreen();

  static const _navy = Color(0xFF102343);
  static const _blue = Color(0xFF0755A5);
  static const _gold = Color(0xFFB8860B);
  static const _muted = Color(0xFF506985);

  static const _rules = <(IconData, String, String)>[
    (
      Icons.map_outlined,
      'Choose a Game',
      'Browse approved, active challenges.',
    ),
    (
      Icons.lightbulb_outline,
      'Follow the Clues',
      'Solve the clues in stage order.',
    ),
    (
      Icons.camera_alt_outlined,
      'Capture Live Proof',
      'Take a live photo at the location.',
    ),
    (
      Icons.send_outlined,
      'Submit for Verification',
      'Send your proof for Admin review.',
    ),
    (
      Icons.emoji_events_outlined,
      'Win & Earn Coins',
      'One verified winner earns 100 Coins.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: GameImperialPage(
        children: [
          const GameImperialHeader(
            title: 'How to Play',
            subtitle: 'Your next real-world adventure starts here.',
          ),

          _adventureHero(),

          const Text(
            'ADVENTURE REWARDS',
            style: TextStyle(
              color: _muted,
              fontSize: 11,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.6,
            ),
          ),

          LayoutBuilder(
            builder: (context, constraints) {
              final cards = [
                _rewardCard(
                  icon: Icons.workspace_premium_outlined,
                  title: 'Creator reward',
                  description: 'On Admin approval',
                ),
                _rewardCard(
                  icon: Icons.emoji_events_outlined,
                  title: 'Winner reward',
                  description: 'One verified winner',
                ),
              ];

              if (constraints.maxWidth < 290) {
                return Column(spacing: 10, children: cards);
              }

              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: cards[0]),
                  const SizedBox(width: 10),
                  Expanded(child: cards[1]),
                ],
              );
            },
          ),

          const Text(
            'YOUR ADVENTURE JOURNEY',
            style: TextStyle(
              color: _navy,
              fontSize: 13,
              letterSpacing: 1.5,
              fontWeight: FontWeight.w900,
            ),
          ),

          for (var i = 0; i < _rules.length; i++)
            _journeyStep(
              index: i,
              icon: _rules[i].$1,
              title: _rules[i].$2,
              description: _rules[i].$3,
            ),

          _safetyNotice(),

          GameImperialButton(
            label: 'Start Your Adventure',
            icon: const Icon(Icons.play_circle_outline_rounded),
            onPressed: () => const AppDestination(playGameRoute).open(context),
          ),

          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text(
              'REAL WORLD. REAL ADVENTURES.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _gold,
                fontWeight: FontWeight.w800,
                fontSize: 9,
                letterSpacing: 1.8,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // PREMIUM ADVENTURE HERO
  // ==========================================

  Widget _adventureHero() {
    return Container(
      clipBehavior: Clip.antiAlias,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF061B3F), Color(0xFF104781), Color(0xFF0875B5)],
        ),
        borderRadius: GameImperial.radius,
        border: Border.all(color: const Color(0xFFDBB75D)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x22103E77),
            blurRadius: 18,
            offset: Offset(0, 7),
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
                  'THE ADVENTURE BEGINS',
                  style: TextStyle(
                    color: Color(0xFFFFD87D),
                    fontSize: 9,
                    letterSpacing: 1.4,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                SizedBox(height: 10),
                Text(
                  'Explore.\nHunt.\nConquer.',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 25,
                    height: 1.12,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                SizedBox(height: 9),
                Text(
                  'Follow the clues and become a WayHunter.',
                  style: TextStyle(
                    color: Color(0xFFD0E6FF),
                    fontSize: 11,
                    height: 1.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(width: 8),

          SizedBox(
            width: 106,
            height: 122,
            child: GameImperialMotion(
              builder: (animation) {
                return AnimatedBuilder(
                  animation: animation,
                  builder: (context, child) {
                    final value = animation.value;

                    return Stack(
                      alignment: Alignment.center,
                      children: [
                        Transform.rotate(
                          angle: value * 6.283185,
                          child: Container(
                            width: 100,
                            height: 100,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: const Color(0x66FFD36A),
                              ),
                            ),
                            child: const Align(
                              alignment: Alignment.topCenter,
                              child: Icon(
                                Icons.auto_awesome,
                                color: Color(0xFFFFE5A0),
                                size: 16,
                              ),
                            ),
                          ),
                        ),

                        Transform(
                          alignment: Alignment.center,
                          transform: Matrix4.identity()
                            ..setEntry(3, 2, 0.002)
                            ..rotateY(value * 6.283185),
                          child: child,
                        ),
                      ],
                    );
                  },
                  child: Container(
                    width: 76,
                    height: 76,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Color(0xFFFFF3B5),
                          Color(0xFFE9B747),
                          Color(0xFFA86B0D),
                        ],
                      ),
                      border: Border.all(
                        color: const Color(0xFFFFE4A0),
                        width: 3,
                      ),
                      boxShadow: const [
                        BoxShadow(color: Color(0x55FFD36A), blurRadius: 15),
                      ],
                    ),
                    child: Center(
                      child: Container(
                        width: 58,
                        height: 58,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: const Color(0xFFFFE9A5),
                            width: 2,
                          ),
                        ),
                        child: const Text(
                          'W',
                          style: TextStyle(
                            color: Color(0xFFFFF1C2),
                            fontSize: 36,
                            fontWeight: FontWeight.w900,
                            shadows: [
                              Shadow(
                                color: Color(0xFF70450B),
                                offset: Offset(1, 2),
                                blurRadius: 2,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // REWARD CARDS
  // ==========================================

  Widget _rewardCard({
    required IconData icon,
    required String title,
    required String description,
  }) {
    return GameImperialCard(
      padding: const EdgeInsets.all(13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFFFF5D2), Color(0xFFF5DC99)],
              ),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: const Color(0xFFE0B85D)),
            ),
            child: Icon(icon, color: _gold, size: 25),
          ),

          Text(
            title,
            style: const TextStyle(
              color: _muted,
              fontWeight: FontWeight.w700,
              fontSize: 12,
            ),
          ),

          const Text(
            '+100 Coins',
            style: TextStyle(
              color: _gold,
              fontSize: 20,
              fontWeight: FontWeight.w900,
            ),
          ),

          Text(
            description,
            style: const TextStyle(
              color: _navy,
              fontWeight: FontWeight.w600,
              fontSize: 11,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // ANIMATED JOURNEY STEPS
  // ==========================================

  Widget _journeyStep({
    required int index,
    required IconData icon,
    required String title,
    required String description,
  }) {
    final isFinal = index == _rules.length - 1;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 34,
          height: 34,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              colors: [Color(0xFF0B2B59), Color(0xFF0875B5)],
            ),
            border: Border.all(color: const Color(0xFF7AC7FF)),
            boxShadow: const [
              BoxShadow(color: Color(0x220755A5), blurRadius: 8),
            ],
          ),
          child: Text(
            (index + 1).toString().padLeft(2, '0'),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),

        const SizedBox(width: 9),

        Expanded(
          child: GameImperialCard(
            padding: const EdgeInsets.all(13),
            child: Row(
              children: [
                GameImperialMotion(
                  builder: (animation) {
                    return AnimatedBuilder(
                      animation: animation,
                      builder: (context, child) => Transform.translate(
                        offset: Offset(0, -animation.value * 3),
                        child: child,
                      ),
                      child: Container(
                        width: 43,
                        height: 43,
                        decoration: BoxDecoration(
                          color: isFinal
                              ? const Color(0xFFFFF4D3)
                              : const Color(0xFFEAF3FF),
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: Icon(
                          icon,
                          color: isFinal ? _gold : _blue,
                          size: 25,
                        ),
                      ),
                    );
                  },
                ),

                const SizedBox(width: 12),

                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: _navy,
                          fontSize: 14,
                          fontWeight: FontWeight.w900,
                        ),
                      ),

                      const SizedBox(height: 5),

                      Text(
                        description,
                        style: const TextStyle(
                          color: _muted,
                          fontSize: 11,
                          height: 1.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ==========================================
  // SAFETY NOTICE
  // ==========================================

  Widget _safetyNotice() {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: const Color(0xFFF0F7FF),
        borderRadius: GameImperial.radius,
        border: Border.all(color: const Color(0xFFADCFF2)),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.verified_user_outlined, color: _blue, size: 25),

          SizedBox(width: 10),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'PLAY SAFE. EXPLORE SMART.',
                  style: TextStyle(
                    color: _navy,
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.6,
                  ),
                ),

                SizedBox(height: 5),

                Text(
                  'Games expire 30 days after approval. '
                  'Live camera only. Play safely.',
                  style: TextStyle(color: _muted, fontSize: 11, height: 1.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// EXISTING SHARED GAME CONTENT - PRESERVED
// ============================================================

class GameContent extends StatelessWidget {
  const GameContent({
    super.key,
    required this.children,
    this.scrollable = true,
  });

  final List<Widget> children;
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final parent = Theme.of(context);

    return Theme(
      data: parent.copyWith(
        colorScheme: parent.colorScheme.copyWith(
          primary: const Color(0xFF6636B2),
          secondary: const Color(0xFFA36AF0),
          surface: const Color(0xFFF7F2FC),
          onSurface: const Color(0xFF281747),
        ),
        scaffoldBackgroundColor: const Color(0xFFF7F2FC),
        textTheme: parent.textTheme.apply(
          bodyColor: const Color(0xFF281747),
          displayColor: const Color(0xFF281747),
        ),
        inputDecorationTheme: const InputDecorationTheme(
          filled: true,
          fillColor: Color(0xFFFBF8FE),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.all(Radius.circular(16)),
            borderSide: BorderSide(color: Color(0xFFB9A2D5)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.all(Radius.circular(16)),
            borderSide: BorderSide(color: Color(0xFFB9A2D5)),
          ),
        ),
      ),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFEAE0F4), Color(0xFFF7F2FC), Color(0xFFD5C3E8)],
          ),
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final content = Padding(
                padding: EdgeInsets.fromLTRB(
                  constraints.maxWidth < 360 ? 16 : 18,
                  4,
                  constraints.maxWidth < 360 ? 16 : 18,
                  scrollable ? 18 : 6,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      spacing: scrollable
                          ? WayhunterLayout.large
                          : WayhunterLayout.small,
                      children: children,
                    ),
                  ),
                ),
              );

              return scrollable
                  ? SingleChildScrollView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      child: content,
                    )
                  : content;
            },
          ),
        ),
      ),
    );
  }
}
