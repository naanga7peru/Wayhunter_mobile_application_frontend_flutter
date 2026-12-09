import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:wayhunter_mobile/features/auth/presentation/auth_visuals.dart';

class GameImperial {
  static const navy = Color(0xFF102343);
  static const blue = Color(0xFF06469C);
  static const sapphire = Color(0xFF438CD5);
  static const gold = Color(0xFFB8860B);
  static const muted = Color(0xFF526B88);

  static const radius = BorderRadius.only(
    topLeft: Radius.circular(9),
    topRight: Radius.circular(30),
    bottomLeft: Radius.circular(30),
    bottomRight: Radius.circular(9),
  );

  static const gradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF071B46), Color(0xFF06469C), Color(0xFF147DC8)],
  );

  static bool motion(BuildContext context) =>
      !const bool.fromEnvironment('WAYHUNTER_STATIC_DECORATIONS') &&
      !MediaQuery.of(context).disableAnimations;

  static ThemeData theme(ThemeData parent) {
    return parent.copyWith(
      scaffoldBackgroundColor: Colors.transparent,
      colorScheme: parent.colorScheme.copyWith(
        primary: blue,
        onPrimary: Colors.white,
        secondary: gold,
        surface: Colors.white,
        onSurface: navy,
        onSurfaceVariant: muted,
      ),
      textTheme: parent.textTheme.apply(bodyColor: navy, displayColor: navy),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: blue,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      inputDecorationTheme: const InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(14)),
          borderSide: BorderSide(color: Color(0xFFBDD5EF)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(14)),
          borderSide: BorderSide(color: Color(0xFFBDD5EF)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(14)),
          borderSide: BorderSide(color: sapphire, width: 1.6),
        ),
      ),
    );
  }
}

class GameImperialPage extends StatelessWidget {
  const GameImperialPage({
    super.key,
    required this.children,
    this.scrollable = true,
  });

  final List<Widget> children;
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: children,
    );

    return Theme(
      data: GameImperial.theme(Theme.of(context)),
      child: AuthBlueBackground(
        child: SizedBox.expand(
          child: SafeArea(
            child: scrollable
                ? SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 560),
                        child: content,
                      ),
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 560),
                        child: content,
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class GameImperialHeader extends StatelessWidget {
  const GameImperialHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.compact = false,
    this.showBack = true,
  });

  final String title;
  final String subtitle;
  final bool compact;
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    final parts = title.split(' ');
    final last = parts.removeLast();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: compact ? 82 : 108,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Center(
                child: LayoutBuilder(
                  builder: (context, constraints) => Image.asset(
                    'assets/images/branding/wayhunter_logo.png',
                    width: (constraints.maxWidth * (showBack ? .55 : .75))
                        .clamp(0.0, 135.0),
                    height: compact ? 64 : 70,
                    fit: BoxFit.contain,
                    semanticLabel: 'WAYHUNTER',
                  ),
                ),
              ),
              if (showBack)
                Positioned(
                  left: 0,
                  child: IconButton(
                    tooltip: 'Back',
                    onPressed: () => Navigator.of(context).maybePop(),
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: GameImperial.blue,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(13),
                        side: const BorderSide(color: GameImperial.sapphire),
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
            color: GameImperial.gold,
            fontSize: 9,
            letterSpacing: 1.5,
            fontWeight: FontWeight.w800,
          ),
        ),
        SizedBox(height: compact ? 12 : 20),
        Text.rich(
          TextSpan(
            children: [
              if (parts.isNotEmpty)
                TextSpan(
                  text: '${parts.join(' ')} ',
                  style: const TextStyle(color: GameImperial.navy),
                ),
              TextSpan(
                text: last,
                style: const TextStyle(color: GameImperial.gold),
              ),
            ],
          ),
          style: TextStyle(
            fontSize: compact ? 28 : 32,
            height: 1.12,
            fontWeight: FontWeight.w900,
            letterSpacing: -0.9,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          subtitle,
          style: const TextStyle(
            color: GameImperial.muted,
            fontSize: 13,
            height: 1.4,
          ),
        ),
      ],
    );
  }
}

class GameImperialCard extends StatelessWidget {
  const GameImperialCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(15),
    this.color = Colors.white,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: GameImperial.radius,
        border: Border.all(color: GameImperial.sapphire),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1606469C),
            blurRadius: 14,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: child,
    );
  }
}

class GameImperialMotion extends StatefulWidget {
  const GameImperialMotion({super.key, required this.builder});

  final Widget Function(Animation<double>) builder;

  @override
  State<GameImperialMotion> createState() => _GameImperialMotionState();
}

class _GameImperialMotionState extends State<GameImperialMotion>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (GameImperial.motion(context)) {
      if (!_controller.isAnimating) {
        _controller.repeat();
      }
    } else {
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(_controller);
}

class GameImperialButton extends StatelessWidget {
  const GameImperialButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final Widget? icon;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final radius = BorderRadius.circular(14);

    return GameImperialMotion(
      builder: (animation) => CustomPaint(
        foregroundPainter: enabled
            ? _GameEnergyPainter(animation, radius)
            : null,
        child: Material(
          color: Colors.transparent,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: Ink(
            decoration: BoxDecoration(
              color: enabled ? null : const Color(0xFFD9E3EE),
              gradient: enabled ? GameImperial.gradient : null,
              borderRadius: radius,
            ),
            child: InkWell(
              onTap: onPressed,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 15,
                  vertical: 15,
                ),
                child: Semantics(
                  button: true,
                  enabled: enabled,
                  child: Row(
                    children: [
                      IconTheme(
                        data: IconThemeData(
                          color: enabled ? Colors.white : GameImperial.muted,
                          size: 21,
                        ),
                        child: icon ?? const Icon(Icons.arrow_forward_rounded),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          label,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: enabled ? Colors.white : GameImperial.muted,
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Icon(
                        enabled
                            ? Icons.chevron_right_rounded
                            : Icons.lock_outline,
                        color: enabled ? Colors.white : GameImperial.muted,
                        size: 20,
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
}

class _GameEnergyPainter extends CustomPainter {
  _GameEnergyPainter(this.animation, this.radius) : super(repaint: animation);

  final Animation<double> animation;
  final BorderRadius radius;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width < 4 || size.height < 4) return;

    final rect = (Offset.zero & size).deflate(1);

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..shader = SweepGradient(
        colors: const [
          GameImperial.sapphire,
          GameImperial.sapphire,
          Color(0xFF008CFF),
          Color(0xFF8DE6FF),
          Color(0xFFE1F9FF),
          Color(0xFF008CFF),
          GameImperial.sapphire,
        ],
        stops: const [0, .15, .24, .30, .34, .40, 1],
        transform: GradientRotation(animation.value * math.pi * 4),
      ).createShader(rect);

    canvas.drawRRect(radius.toRRect(rect), paint);
  }

  @override
  bool shouldRepaint(covariant _GameEnergyPainter oldDelegate) =>
      oldDelegate.animation != animation || oldDelegate.radius != radius;
}

class GameImperialHero extends StatelessWidget {
  const GameImperialHero({
    super.key,
    required this.eyebrow,
    required this.title,
    required this.subtitle,
    required this.icon,
    this.mode = 'radar',
  });

  final String eyebrow;
  final String title;
  final String subtitle;
  final IconData icon;
  final String mode;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(17),
      decoration: const BoxDecoration(
        gradient: GameImperial.gradient,
        borderRadius: GameImperial.radius,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  eyebrow,
                  style: const TextStyle(
                    color: Color(0xFFFFE5A0),
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    height: 1.2,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 9),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: Color(0xFFD4E7FA),
                    fontSize: 11,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          GameImperialMotion(
            builder: (animation) => SizedBox.square(
              dimension: 90,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _GameRadarPainter(animation, mode),
                    ),
                  ),
                  AnimatedBuilder(
                    animation: animation,
                    builder: (context, child) => Transform.translate(
                      offset: Offset(
                        0,
                        math.sin(animation.value * math.pi * 4) * 4,
                      ),
                      child: child,
                    ),
                    child: Icon(icon, size: 43, color: const Color(0xFFFFE5A0)),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GameRadarPainter extends CustomPainter {
  _GameRadarPainter(this.animation, this.mode) : super(repaint: animation);

  final Animation<double> animation;
  final String mode;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - 2;

    for (var i = 1; i <= 3; i++) {
      canvas.drawCircle(
        center,
        radius * i / 3,
        Paint()
          ..color = const Color(0x557BD8FF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
    }

    final angle = animation.value * math.pi * 4;

    if (mode == 'radar') {
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = SweepGradient(
            colors: const [
              Color(0x0052D9FF),
              Color(0x0052D9FF),
              Color(0x8852D9FF),
            ],
            stops: const [0, .75, 1],
            transform: GradientRotation(angle),
          ).createShader(Rect.fromCircle(center: center, radius: radius)),
      );
    }

    for (var i = 0; i < 32; i++) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        i * math.pi / 16 + angle,
        .065,
        false,
        Paint()
          ..color = const Color(0xBBFFD36A)
          ..strokeWidth = 1.3
          ..style = PaintingStyle.stroke,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _GameRadarPainter oldDelegate) =>
      oldDelegate.animation != animation || oldDelegate.mode != mode;
}

class GameImperialScanner extends StatelessWidget {
  const GameImperialScanner({super.key});

  @override
  Widget build(BuildContext context) {
    return GameImperialMotion(
      builder: (animation) => Container(
        height: 145,
        decoration: BoxDecoration(
          gradient: GameImperial.gradient,
          borderRadius: BorderRadius.circular(15),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          alignment: Alignment.center,
          children: [
            const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.camera_alt_outlined,
                    color: Color(0xFFA9E5FF),
                    size: 46,
                  ),
                  SizedBox(height: 10),
                  Text(
                    'Live camera required',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Capture proof at the real location',
                    style: TextStyle(color: Color(0xFFD4E7FA), fontSize: 11),
                  ),
                ],
              ),
            ),
            AnimatedBuilder(
              animation: animation,
              builder: (context, child) => Positioned(
                left: 15,
                right: 15,
                top: 12 + (math.sin(animation.value * math.pi * 4) + 1) * 59,
                child: Container(
                  height: 1.5,
                  decoration: const BoxDecoration(
                    color: Color(0xFF8DE9FF),
                    boxShadow: [
                      BoxShadow(
                        color: Color(0xAA8DE9FF),
                        blurRadius: 12,
                        spreadRadius: 2,
                      ),
                    ],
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

class GameImperialCoin extends StatelessWidget {
  const GameImperialCoin({super.key});

  @override
  Widget build(BuildContext context) {
    return GameImperialMotion(
      builder: (animation) => AnimatedBuilder(
        animation: animation,
        builder: (context, child) => Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, .0015)
            ..rotateY(animation.value * math.pi * 2),
          child: child,
        ),
        child: Container(
          width: 67,
          height: 67,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              colors: [Color(0xFF976512), Color(0xFFFFEDB0), Color(0xFFD4A237)],
            ),
            border: Border.all(color: const Color(0xFFFFD978), width: 3),
          ),
          child: const Center(
            child: Text(
              'W',
              style: TextStyle(
                color: Color(0xFF90600D),
                fontSize: 38,
                fontWeight: FontWeight.w900,
                fontStyle: FontStyle.italic,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class GameImperialSuccess extends StatelessWidget {
  const GameImperialSuccess({super.key});

  @override
  Widget build(BuildContext context) {
    return GameImperialMotion(
      builder: (animation) => SizedBox.square(
        dimension: 130,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _GameRadarPainter(animation, 'celebration'),
              ),
            ),
            AnimatedBuilder(
              animation: animation,
              builder: (context, child) => Transform.scale(
                scale: 1 + math.sin(animation.value * math.pi * 4) * .05,
                child: child,
              ),
              child: Container(
                width: 80,
                height: 80,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [Color(0xFF18764B), Color(0xFF46BC80)],
                  ),
                  boxShadow: [
                    BoxShadow(color: Color(0x4046BC80), blurRadius: 18),
                  ],
                ),
                child: const Icon(
                  Icons.check_rounded,
                  color: Colors.white,
                  size: 51,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
