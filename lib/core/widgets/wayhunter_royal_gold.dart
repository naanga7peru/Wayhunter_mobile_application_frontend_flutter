import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

enum RoyalGoldMode { background, logo, frame, button }

abstract final class ImperialDesign {
  static const navy = Color(0xFF102343);
  static const deepBlue = Color(0xFF081B40);
  static const blue = Color(0xFF06469C);
  static const sapphire = Color(0xFF438CD5);
  static const cyan = Color(0xFF63CFFF);
  static const ice = Color(0xFFEDF5FF);
  static const gold = Color(0xFFD4AF37);
  static const lightGold = Color(0xFFFFE5A0);
  static const darkGold = Color(0xFFB8860B);

  static const cardRadius = BorderRadius.only(
    topLeft: Radius.circular(8),
    topRight: Radius.circular(32),
    bottomLeft: Radius.circular(32),
    bottomRight: Radius.circular(8),
  );

  static bool motionEnabled(BuildContext context) =>
      !const bool.fromEnvironment('WAYHUNTER_STATIC_DECORATIONS') &&
      !(MediaQuery.maybeOf(context)?.disableAnimations ?? false);
}

class RoyalGoldEffect extends StatefulWidget {
  const RoyalGoldEffect({
    super.key,
    required this.child,
    required this.mode,
    this.radius = 24,
  });

  final Widget child;
  final RoyalGoldMode mode;
  final double radius;

  @override
  State<RoyalGoldEffect> createState() => _RoyalGoldEffectState();
}

class _RoyalGoldEffectState extends State<RoyalGoldEffect>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 12),
  );

  void _configure() {
    final enabled =
        ImperialDesign.motionEnabled(context) &&
        TickerMode.valuesOf(context).enabled;

    if (!enabled) {
      _controller.stop();
      return;
    }

    if (_controller.isAnimating) return;

    switch (widget.mode) {
      case RoyalGoldMode.background:
        _controller.duration = const Duration(seconds: 15);
        _controller.repeat();
        break;

      case RoyalGoldMode.logo:
        _controller.duration = const Duration(seconds: 9);
        _controller.repeat();
        break;

      case RoyalGoldMode.frame:
        _controller.duration = const Duration(milliseconds: 2400);
        if (!_controller.isCompleted) {
          _controller.forward();
        }
        break;

      case RoyalGoldMode.button:
        _controller.duration = const Duration(seconds: 4);
        _controller.repeat();
        break;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _configure();
  }

  @override
  void didUpdateWidget(covariant RoyalGoldEffect oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.mode != widget.mode) {
      _controller.stop();
      _controller.reset();
      _configure();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final front =
        widget.mode == RoyalGoldMode.frame ||
        widget.mode == RoyalGoldMode.button;

    final decoration = Positioned.fill(
      child: IgnorePointer(
        child: RepaintBoundary(
          child: CustomPaint(
            painter: RoyalGoldPainter(
              animation: _controller,
              mode: widget.mode,
              radius: widget.radius,
              animated: ImperialDesign.motionEnabled(context),
            ),
          ),
        ),
      ),
    );

    return Stack(
      fit: StackFit.passthrough,
      children: [if (!front) decoration, widget.child, if (front) decoration],
    );
  }
}

class RoyalGoldPainter extends CustomPainter {
  RoyalGoldPainter({
    required this.animation,
    required this.mode,
    this.radius = 24,
    this.animated = true,
  }) : super(repaint: animation);

  final Animation<double> animation;
  final RoyalGoldMode mode;
  final double radius;
  final bool animated;

  static const gold = ImperialDesign.gold;
  static const lightGold = ImperialDesign.lightGold;
  static const darkGold = ImperialDesign.darkGold;
  static const blue = ImperialDesign.sapphire;
  static const cyan = ImperialDesign.cyan;
  static const tau = math.pi * 2;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final t = animated ? animation.value : 0.28;

    canvas.save();
    canvas.clipRect(Offset.zero & size);

    switch (mode) {
      case RoyalGoldMode.background:
        _fusion(canvas, size, t);
        break;
      case RoyalGoldMode.logo:
        _logo(canvas, size, t);
        break;
      case RoyalGoldMode.frame:
        _card(canvas, size, t);
        break;
      case RoyalGoldMode.button:
        _button(canvas, size, t);
        break;
    }

    canvas.restore();
  }

  void _glow(
    Canvas canvas,
    Offset point,
    double r,
    Color color,
    double opacity,
  ) {
    if (r <= 0) return;

    final alpha = opacity.clamp(0.0, 1.0).toDouble();

    canvas.drawCircle(
      point,
      r,
      Paint()
        ..shader = RadialGradient(
          colors: [
            color.withValues(alpha: alpha),
            color.withValues(alpha: alpha * 0.24),
            Colors.transparent,
          ],
        ).createShader(Rect.fromCircle(center: point, radius: r)),
    );
  }

  void _star(
    Canvas canvas,
    Offset point,
    double r,
    Color color,
    double opacity,
  ) {
    final path = Path();

    for (var i = 0; i < 8; i++) {
      final angle = i * math.pi / 4;
      final length = i.isEven ? r : r * 0.16;

      final x = point.dx + math.cos(angle) * length;

      final y = point.dy + math.sin(angle) * length;

      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }

    path.close();

    canvas.drawPath(
      path,
      Paint()
        ..color = color.withValues(alpha: opacity.clamp(0.0, 1.0).toDouble()),
    );
  }

  // APPROVED LIQUID GOLD AND SAPPHIRE SILK.

  void _silk(
    Canvas canvas,
    Size size,
    double t,
    double base,
    bool sapphire,
    double offset,
  ) {
    final w = size.width;
    final h = size.height;
    final phase = t * tau + offset;

    final amplitude = math.min(h * 0.085, 42.0);

    final colors = sapphire
        ? const [
            Color(0x00438CD5),
            Color(0xFF438CD5),
            Color(0xFFBCE8FF),
            Color(0xFF478ABF),
            Color(0x00438CD5),
          ]
        : const [
            Color(0x00D4AF37),
            Color(0xFFB8860B),
            Color(0xFFFFE5A0),
            Color(0xFFD4AF37),
            Color(0x00D4AF37),
          ];

    for (var j = 0; j < 18; j++) {
      final path = Path();

      for (var i = 0; i <= 44; i++) {
        final p = i / 44;
        final x = -10 + p * (w + 20);

        final spread =
            math.sin(p * math.pi) * math.sin(p * 4 + phase) * j * 1.65;

        final y =
            h * base +
            math.sin(p * 6 + phase) * amplitude +
            math.cos(p * 3 - phase) * amplitude * 0.55 +
            spread;

        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }

      final opacity = 0.17 + j * 0.025;

      final shader = LinearGradient(
        colors: colors.map((c) => c.withValues(alpha: c.a * opacity)).toList(),
        stops: const [0, 0.24, 0.48, 0.72, 1],
      ).createShader(Offset.zero & size);

      canvas.drawPath(
        path,
        Paint()
          ..shader = shader
          ..style = PaintingStyle.stroke
          ..strokeWidth = j % 6 == 0 ? 1.6 : 0.65
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  // ROTATING 3D PARTICLE SCULPTURE.

  void _sphere(Canvas canvas, Size size, double t, double strength) {
    const count = 220;

    final w = size.width;
    final h = size.height;

    final rx = w * 0.43;
    final ry = math.min(h * 0.34, w * 0.60);

    for (var i = 0; i < count; i++) {
      final u = (i + 0.5) / count;
      final phi = math.acos(1 - 2 * u);

      final theta = i * 2.399963 + t * tau;

      final x = math.sin(phi) * math.cos(theta);

      final y = math.cos(phi);

      final z = math.sin(phi) * math.sin(theta);

      final yy = y * math.cos(0.4) - z * math.sin(0.4);

      final zz = y * math.sin(0.4) + z * math.cos(0.4);

      final depth = 2.6 / (2.6 - zz * 0.45);

      final point = Offset(
        w * 0.5 + x * rx * depth,
        h * 0.48 + yy * ry * depth,
      );

      final alpha = (0.10 + (zz + 1) * 0.25) * strength;

      canvas.drawCircle(
        point,
        depth * (i % 9 == 0 ? 1.7 : 0.75),
        Paint()..color = (i % 7 == 0 ? blue : gold).withValues(alpha: alpha),
      );
    }
  }

  void _particles(Canvas canvas, Size size, double t, int count) {
    final phase = t * tau;

    for (var i = 0; i < count; i++) {
      final x =
          size.width *
          ((i * 0.6180339887 + math.sin(phase + i) * 0.025 + 2) % 1);

      final y = size.height * ((i * 0.137 - t + 3) % 1);

      final pulse = (math.sin(phase * 2 + i * 1.9) + 1) / 2;

      final point = Offset(x, y);

      if (i % 5 == 0) {
        _glow(canvas, point, 8, lightGold, pulse * 0.23);

        _star(canvas, point, 1.7 + pulse * 2.8, gold, 0.25 + pulse * 0.50);
      } else {
        canvas.drawCircle(
          point,
          0.5 + pulse,
          Paint()
            ..color = (i % 4 == 0 ? blue : gold).withValues(
              alpha: 0.16 + pulse * 0.32,
            ),
        );
      }
    }
  }

  void _travel(
    Canvas canvas,
    Path path,
    double time,
    Color color,
    double length,
    double width,
  ) {
    for (final metric in path.computeMetrics()) {
      final total = metric.length;

      if (total <= 0) continue;

      final point = (time % 1.0) * total;
      final tail = math.min(length, total * 0.2);

      final start = point - tail;
      final end = point + tail;

      final segment = metric.extractPath(
        math.max(0.0, start),
        math.min(total, end),
      );

      if (start < 0) {
        segment.addPath(metric.extractPath(total + start, total), Offset.zero);
      }

      if (end > total) {
        segment.addPath(metric.extractPath(0, end - total), Offset.zero);
      }

      canvas.drawPath(
        segment,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width * 3
          ..strokeCap = StrokeCap.round
          ..color = color.withValues(alpha: 0.7)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );

      canvas.drawPath(
        segment,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round
          ..color = color,
      );

      final tangent = metric.getTangentForOffset(point);

      if (tangent != null) {
        _glow(canvas, tangent.position, 7, color, 0.6);

        canvas.drawCircle(tangent.position, 1.5, Paint()..color = Colors.white);
      }
    }
  }

  // FULL APPROVED IMPERIAL ROYAL FUSION.

  void _fusion(Canvas canvas, Size size, double t) {
    final w = size.width;
    final h = size.height;

    _glow(canvas, Offset(w * 0.5, h * 0.40), w * 0.70, lightGold, 0.15);

    _glow(canvas, Offset(w * 0.12, h * 0.15), w * 0.60, cyan, 0.12);

    _silk(canvas, size, t, 0.16, false, 0);
    _silk(canvas, size, t, 0.16, true, 0.35);

    _silk(canvas, size, t, 0.82, false, math.pi);

    _silk(canvas, size, t, 0.82, true, math.pi + 0.35);

    _sphere(canvas, size, t, 0.70);
    _particles(canvas, size, t, 32);
  }

  void _logo(Canvas canvas, Size size, double t) {
    final w = size.width;
    final h = size.height;

    _glow(
      canvas,
      Offset(w * 0.5, h * 0.48),
      math.min(w * 0.43, h * 0.9),
      lightGold,
      0.28 + math.sin(t * tau) * 0.07,
    );

    _silk(canvas, size, t, 0.15, false, 0);
    _silk(canvas, size, t, 0.78, true, math.pi);

    _particles(canvas, size, t, 16);
  }

  // APPROVED SAPPHIRE PRECISION CUT CARD.

  void _card(Canvas canvas, Size size, double t) {
    if (size.width < 5 || size.height < 5) return;

    final frame = RRect.fromRectAndCorners(
      Rect.fromLTWH(0.8, 0.8, size.width - 1.6, size.height - 1.6),
      topLeft: const Radius.circular(8),
      topRight: const Radius.circular(32),
      bottomLeft: const Radius.circular(32),
      bottomRight: const Radius.circular(8),
    ).scaleRadii();

    canvas.save();
    canvas.clipRRect(frame);

    final corners = [
      Offset.zero,
      Offset(size.width, 0),
      Offset(0, size.height),
      Offset(size.width, size.height),
    ];

    for (var i = 0; i < corners.length; i++) {
      final pulse = (math.sin(t * tau + i * 1.57) + 1) / 2;

      _glow(
        canvas,
        corners[i],
        48,
        i.isEven ? cyan : lightGold,
        0.05 + pulse * 0.16,
      );
    }

    canvas.restore();

    canvas.drawRRect(
      frame,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.25
        ..color = blue,
    );

    final path = Path()..addRRect(frame);

    _travel(canvas, path, t, lightGold, 15, 1.15);
  }

  // APPROVED IMPERIAL ENERGY BUTTON.

  void _button(Canvas canvas, Size size, double t) {
    if (size.width < 5 || size.height < 5) return;

    final frame = RRect.fromRectAndRadius(
      Rect.fromLTWH(1.3, 1.3, size.width - 2.6, size.height - 2.6),
      Radius.circular(radius),
    ).scaleRadii();

    final path = Path()..addRRect(frame);

    canvas.drawRRect(
      frame,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = blue,
    );

    _travel(canvas, path, t, cyan, 30, 2.0);

    _travel(canvas, path, (t + 0.5) % 1, lightGold, 25, 1.8);

    canvas.save();
    canvas.clipRRect(frame);

    final shine = Rect.fromLTWH(
      -65 + t * (size.width + 130),
      0,
      65,
      size.height,
    );

    canvas.drawRect(
      shine,
      Paint()
        ..shader = const LinearGradient(
          colors: [Colors.transparent, Color(0x22FFFFFF), Colors.transparent],
        ).createShader(shine),
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant RoyalGoldPainter oldDelegate) =>
      oldDelegate.animation != animation ||
      oldDelegate.mode != mode ||
      oldDelegate.radius != radius ||
      oldDelegate.animated != animated;
}

class RoyalGoldButton extends StatefulWidget {
  const RoyalGoldButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;

  @override
  State<RoyalGoldButton> createState() => _RoyalGoldButtonState();
}

class _RoyalGoldButtonState extends State<RoyalGoldButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null && !widget.loading;

    final animate = ImperialDesign.motionEnabled(context);

    final button = Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: enabled
              ? const [Color(0xFF081B40), Color(0xFF06469C), Color(0xFF082B70)]
              : const [Color(0xFFE2E8F0), Color(0xFFCBD5E1)],
        ),
        boxShadow: enabled
            ? const [
                BoxShadow(
                  color: Color(0x3806469C),
                  blurRadius: 15,
                  offset: Offset(0, 6),
                ),
              ]
            : null,
      ),
      child: Listener(
        onPointerDown: (_) {
          if (enabled && mounted) {
            setState(() => _pressed = true);
          }
        },
        onPointerUp: (_) {
          if (mounted) {
            setState(() => _pressed = false);
          }
        },
        onPointerCancel: (_) {
          if (mounted) {
            setState(() => _pressed = false);
          }
        },
        child: FilledButton(
          onPressed: enabled ? widget.onPressed : null,
          style: FilledButton.styleFrom(
            backgroundColor: Colors.transparent,
            disabledBackgroundColor: Colors.transparent,
            foregroundColor: Colors.white,
            disabledForegroundColor: const Color(0xFF64748B),
            minimumSize: const Size(48, 54),
            elevation: 0,
            shadowColor: Colors.transparent,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            side: const BorderSide(color: ImperialDesign.sapphire),
            textStyle: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          child: widget.loading
              ? ImperialLoadingIndicator(size: 24, label: widget.label)
              : Text(widget.label, textAlign: TextAlign.center),
        ),
      ),
    );

    return AnimatedScale(
      scale: animate && enabled && _pressed ? 0.97 : 1,
      duration: animate ? const Duration(milliseconds: 130) : Duration.zero,
      child: enabled
          ? RoyalGoldEffect(
              mode: RoyalGoldMode.button,
              radius: 16,
              child: button,
            )
          : button,
    );
  }
}

class ImperialLoadingIndicator extends StatefulWidget {
  const ImperialLoadingIndicator({super.key, this.size = 42, this.label});

  final double size;
  final String? label;

  @override
  State<ImperialLoadingIndicator> createState() =>
      _ImperialLoadingIndicatorState();
}

class _ImperialLoadingIndicatorState extends State<ImperialLoadingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1250),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (ImperialDesign.motionEnabled(context) &&
        TickerMode.valuesOf(context).enabled) {
      if (!_controller.isAnimating) {
        _controller.repeat();
      }
    } else {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: widget.label,
      child: RepaintBoundary(
        child: SizedBox(
          width: widget.size,
          height: widget.size,
          child: CustomPaint(painter: _LoadingPainter(_controller)),
        ),
      ),
    );
  }
}

class _LoadingPainter extends CustomPainter {
  _LoadingPainter(this.animation) : super(repaint: animation);

  final Animation<double> animation;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final r = math.min(size.width, size.height) / 2;

    if (r < 4) return;

    final a = animation.value * math.pi * 2;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: r - 2),
      a,
      math.pi * 1.45,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.7
        ..strokeCap = StrokeCap.round
        ..color = ImperialDesign.blue,
    );

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: r * 0.60),
      -a,
      math.pi * 1.2,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..color = ImperialDesign.gold,
    );

    canvas.drawCircle(center, 2, Paint()..color = ImperialDesign.sapphire);
  }

  @override
  bool shouldRepaint(covariant _LoadingPainter oldDelegate) =>
      oldDelegate.animation != animation;
}

class ImperialPageTransition extends PageTransitionsBuilder {
  const ImperialPageTransition();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (!ImperialDesign.motionEnabled(context)) {
      return child;
    }

    final curved = animation.drive(CurveTween(curve: Curves.easeOutCubic));

    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: curved.drive(
          Tween<Offset>(begin: const Offset(0.025, 0.015), end: Offset.zero),
        ),
        child: child,
      ),
    );
  }
}

class ImperialFullScreenBackground extends StatelessWidget {
  const ImperialFullScreenBackground({super.key, required this.child});

  final Widget child;

  static const overlayStyle = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
    statusBarBrightness: Brightness.light,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarDividerColor: Colors.transparent,
    systemNavigationBarIconBrightness: Brightness.dark,
    systemStatusBarContrastEnforced: false,
    systemNavigationBarContrastEnforced: false,
  );

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayStyle,
      child: SizedBox.expand(
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFFDDEBFC),
                Colors.white,
                Color(0xFFF7FAFF),
                Color(0xFFDDEBFC),
              ],
              stops: [0.0, 0.32, 0.65, 1.0],
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              const Positioned.fill(
                child: IgnorePointer(
                  child: RoyalGoldEffect(
                    mode: RoyalGoldMode.background,
                    child: SizedBox.expand(),
                  ),
                ),
              ),
              child,
            ],
          ),
        ),
      ),
    );
  }
}
