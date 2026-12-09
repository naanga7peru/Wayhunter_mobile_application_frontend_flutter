import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:wayhunter_mobile/features/traveller/planning/data/traveller_discovery_api.dart';

class TravellerWeatherOverlay extends StatefulWidget {
  const TravellerWeatherOverlay({super.key, required this.details});

  final WeatherDetails details;

  @override
  State<TravellerWeatherOverlay> createState() =>
      _TravellerWeatherOverlayState();
}

class _TravellerWeatherOverlayState extends State<TravellerWeatherOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animation = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 20),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (const bool.fromEnvironment('WAYHUNTER_STATIC_DECORATIONS') ||
        MediaQuery.of(context).disableAnimations) {
      _animation.stop();
    } else if (!_animation.isAnimating) {
      _animation.repeat();
    }
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(
        child: SizedBox.expand(
          child: CustomPaint(
            painter: _WeatherPainter(
              details: widget.details,
              animation: _animation,
              reduceMotion: MediaQuery.of(context).disableAnimations,
            ),
          ),
        ),
      ),
    );
  }
}

class _WeatherPainter extends CustomPainter {
  _WeatherPainter({
    required this.details,
    required this.animation,
    required this.reduceMotion,
  }) : super(repaint: animation);

  final WeatherDetails details;
  final Animation<double> animation;
  final bool reduceMotion;

  double get time => reduceMotion ? 0.0 : animation.value;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || details.weatherCode == null) {
      return;
    }

    canvas.save();
    canvas.clipRect(Offset.zero & size);

    if (details.isDay == false) {
      canvas.drawRect(
        Offset.zero & size,
        Paint()..color = const Color(0x40102048),
      );
    }

    if (details.isClear) {
      if (details.isDay == true) {
        _sun(canvas, size);
      } else if (details.isDay == false) {
        _moon(canvas, size);
      }
    }

    if (details.isCloudy ||
        details.isRainy ||
        details.isSnowy ||
        details.isThunderstorm) {
      if (details.isCloudy && details.weatherCode != 3) {
        if (details.isDay == true) {
          _sun(canvas, size);
        } else if (details.isDay == false) {
          _moon(canvas, size);
        }
      }

      _clouds(canvas, size);
    }

    if (details.isFog) {
      _fog(canvas, size);
    }

    if (details.isRainy) {
      _rain(canvas, size);
    }

    if (details.isSnowy) {
      _snow(canvas, size);
    }

    if (details.isThunderstorm) {
      _lightning(canvas, size);
    }

    final windSpeed = details.windSpeedKmh;

    if (windSpeed != null && windSpeed >= 15) {
      _wind(canvas, size);
    }

    canvas.restore();
  }

  void _sun(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.69, size.height * 0.65);

    final pulse = 1 + math.sin(time * math.pi * 4) * 0.06;

    final glowRadius = 155.0 * pulse;

    final glow = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xAAFFDA65),
          const Color(0x55FFCA3A),
          Colors.transparent,
        ],
      ).createShader(Rect.fromCircle(center: center, radius: glowRadius));

    canvas.drawCircle(center, glowRadius, glow);

    canvas.drawCircle(center, 24, Paint()..color = const Color(0xFFFFCC35));

    final rayPaint = Paint()
      ..color = const Color(0xFFEFB62A)
      ..strokeWidth = 4.0
      ..strokeCap = StrokeCap.round;

    for (var i = 0; i < 12; i++) {
      final angle = i * math.pi / 6 + time * math.pi * 2;

      final direction = Offset(math.cos(angle), math.sin(angle));

      canvas.drawLine(
        center + direction * 45,
        center + direction * 65,
        rayPaint,
      );
    }
  }

  void _moon(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.69, size.height * 0.65);

    final glow = Paint()
      ..shader = const RadialGradient(
        colors: [Color(0x99DCEBFF), Colors.transparent],
      ).createShader(Rect.fromCircle(center: center, radius: 105));

    canvas.drawCircle(center, 105, glow);

    final outer = Path()..addOval(Rect.fromCircle(center: center, radius: 24));

    final inner = Path()
      ..addOval(
        Rect.fromCircle(center: center + const Offset(10, -8), radius: 22),
      );

    final crescent = Path.combine(PathOperation.difference, outer, inner);

    canvas.drawPath(crescent, Paint()..color = const Color(0xE8FFF0B0));
  }

  void _clouds(Canvas canvas, Size size) {
    final dark =
        details.isRainy || details.isThunderstorm || details.isDay == false;

    final coverage = details.cloudCoverPercent;
    final count = coverage == null
        ? 3
        : (coverage / 20).ceil().clamp(1, 5).toInt();

    for (var i = 0; i < count; i++) {
      final offset = (time * (i.isEven ? 1 : 2) + i * 0.29) % 1;

      final x = offset * (size.width + 190) - 95;

      final y = size.height * (0.48 + (i % 3) * 0.12);

      final scale = 1.05 + (i % 3) * 0.22;

      canvas.save();
      canvas.translate(x, y);
      canvas.scale(scale);

      final paint = Paint()
        ..color = dark ? const Color(0xE6677C93) : const Color(0xF0FFFFFF);

      final cloud = Path()
        ..addOval(const Rect.fromLTWH(-47, -12, 58, 38))
        ..addOval(const Rect.fromLTWH(-22, -37, 65, 57))
        ..addOval(const Rect.fromLTWH(14, -17, 59, 43))
        ..addRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(-32, 1, 92, 27),
            const Radius.circular(14),
          ),
        );

      canvas.drawPath(cloud, paint);
      canvas.restore();
    }
  }

  void _rain(Canvas canvas, Size size) {
    final code = details.weatherCode;

    final heavy = const [55, 65, 67, 82, 95, 96, 99].contains(code);

    final drizzle = const [51, 53, 55, 56, 57].contains(code);

    final count = heavy ? 200 : (drizzle ? 85 : 135);

    final random = math.Random(2026);

    final speed = details.windSpeedKmh ?? 0;

    final slant = (speed / 10).clamp(0.5, 7.0).toDouble();

    final paint = Paint()
      ..color = heavy ? const Color(0xDD2868BA) : const Color(0xBB2585DF)
      ..strokeWidth = heavy ? 2.4 : 1.8
      ..strokeCap = StrokeCap.round;

    for (var i = 0; i < count; i++) {
      final startX = random.nextDouble();
      final startY = random.nextDouble();

      final rate = 12 + random.nextInt(9);
      final length = (drizzle ? 12.0 : 23.0) + random.nextDouble() * 7;

      final x = ((startX + time * 0.1) % 1) * size.width;

      final y = ((startY + time * rate) % 1) * (size.height + 40) - 20;

      canvas.drawLine(Offset(x, y), Offset(x - slant, y + length), paint);
    }
  }

  void _fog(Canvas canvas, Size size) {
    for (var i = 0; i < 5; i++) {
      final y = size.height * (0.3 + i * 0.14);

      final shift = math.sin(time * math.pi * 2 + i) * 45;

      final rect = Rect.fromLTWH(-50 + shift, y, size.width + 100, 60);

      final paint = Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.transparent,
            Color(0x99FFFFFF),
            Color(0xAA98AEC3),
            Colors.transparent,
          ],
        ).createShader(rect);

      canvas.drawRect(rect, paint);
    }
  }

  void _snow(Canvas canvas, Size size) {
    final random = math.Random(85);

    for (var i = 0; i < 65; i++) {
      final startX = random.nextDouble();
      final startY = random.nextDouble();

      final x = startX * size.width + math.sin(time * math.pi * 4 + i) * 12;

      final y = ((startY + time * 3) % 1) * size.height;

      canvas.drawCircle(
        Offset(x, y),
        1.5 + random.nextDouble() * 2,
        Paint()..color = const Color(0xD9FFFFFF),
      );
    }
  }

  void _lightning(Canvas canvas, Size size) {
    final phase = (time * 2) % 1;

    final opacity = reduceMotion
        ? 0.75
        : phase < 0.05
        ? 0.9
        : 0.25;

    final x = size.width * 0.70;
    final y = size.height * 0.60;

    final bolt = Path()
      ..moveTo(x, y)
      ..lineTo(x - 16, y + 31)
      ..lineTo(x - 1, y + 31)
      ..lineTo(x - 12, y + 57)
      ..lineTo(x + 23, y + 20)
      ..lineTo(x + 7, y + 20)
      ..lineTo(x + 17, y)
      ..close();

    canvas.drawPath(
      bolt,
      Paint()..color = const Color(0xFFFFD84A).withValues(alpha: opacity),
    );
  }

  void _wind(Canvas canvas, Size size) {
    final random = math.Random(27);

    final degrees = details.windDirectionDegrees;
    final angle = degrees == null ? 0.0 : (degrees + 90) * math.pi / 180;

    final direction = Offset(math.cos(angle), math.sin(angle));

    final paint = Paint()
      ..color = const Color(0x557FADC7)
      ..strokeWidth = 1.3
      ..strokeCap = StrokeCap.round;

    for (var i = 0; i < 18; i++) {
      final startX = random.nextDouble();
      final startY = random.nextDouble();

      final x = ((startX + time * direction.dx * 2) % 1) * size.width;

      final y = ((startY + time * direction.dy * 2) % 1) * size.height;

      final point = Offset(x, y);

      canvas.drawLine(point, point + direction * 23, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _WeatherPainter oldDelegate) {
    return oldDelegate.details != details ||
        oldDelegate.animation != animation ||
        oldDelegate.reduceMotion != reduceMotion;
  }
}
