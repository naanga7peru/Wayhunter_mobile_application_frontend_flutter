import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_royal_gold.dart';
import 'package:wayhunter_mobile/app/router/app_router.dart';
import 'package:wayhunter_mobile/app/router/app_routes.dart';
import 'package:wayhunter_mobile/app/wayhunter_module.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_page.dart';
import 'package:wayhunter_mobile/features/auth/presentation/auth_visuals.dart';
import 'package:wayhunter_mobile/features/games/presentation/game_navigation.dart';

class WayhunterShell extends StatelessWidget {
  const WayhunterShell({
    super.key,
    required this.router,
    required this.module,
    required this.tab,
    required this.onSelectTab,
    this.onSelectModule,
  });

  final AppRouter router;
  final ModuleId? module;
  final int tab;

  final ValueChanged<int> onSelectTab;

  // Preserve compatibility with the parent controller.
  final ValueChanged<ModuleId>? onSelectModule;

  @override
  Widget build(BuildContext context) {
    final selected = module;

    // Permanent rule:
    // Home and Profile contain only two destinations.
    final compactNavigation = tab == 0 || tab == 3;

    final body = switch (tab) {
      1 when selected == ModuleId.game => GameZoneScreen(
        onBack: () => onSelectTab(0),
      ),

      1 when selected != null => router.destination(
        context,
        AppRoutes.moduleHome(selected),
      ),

      2 when selected != null => router.destination(
        context,
        AppRoutes.leaderboard,
        selected,
      ),

      2 => const Center(
        child: Text('Choose a module to view its leaderboard.'),
      ),

      3 => router.destination(context, AppRoutes.profile),

      _ => router.destination(context, AppRoutes.home),
    };

    final labels = compactNavigation
        ? const ['Home', 'Profile']
        : ['Home', selected?.title ?? 'Modules', 'Leaderboard', 'Profile'];

    final icons = compactNavigation
        ? const [Icons.home_outlined, Icons.person_outline_rounded]
        : [
            Icons.home_outlined,

            switch (selected) {
              ModuleId.traveler => Icons.luggage_outlined,

              ModuleId.hunter => Icons.gps_fixed_rounded,

              ModuleId.game => Icons.sports_esports_outlined,

              null => Icons.explore_outlined,
            },

            Icons.emoji_events_outlined,

            Icons.person_outline_rounded,
          ];

    return WayhunterPageScaffold(
      body: body,

      bottomNavigationBar: WayhunterAnimatedNavigationBar(
        labels: labels,
        icons: icons,

        selectedIndex: compactNavigation ? (tab == 0 ? 0 : 1) : tab,

        onSelected: (index) {
          if (compactNavigation) {
            onSelectTab(index == 0 ? 0 : 3);
          } else {
            onSelectTab(index);
          }
        },
      ),
    );
  }
}

// =====================================================
// COMMON VIDEO-STYLE NAVIGATION BAR
// =====================================================

class WayhunterAnimatedNavigationBar extends StatefulWidget {
  const WayhunterAnimatedNavigationBar({
    super.key,
    required this.labels,
    required this.icons,
    required this.selectedIndex,
    required this.onSelected,
  }) : assert(labels.length == icons.length),
       assert(labels.length > 1),
       assert(selectedIndex >= 0),
       assert(selectedIndex < labels.length);

  final List<String> labels;
  final List<IconData> icons;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  State<WayhunterAnimatedNavigationBar> createState() =>
      _WayhunterAnimatedNavigationBarState();
}

class _WayhunterAnimatedNavigationBarState
    extends State<WayhunterAnimatedNavigationBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _bounce;

  @override
  void initState() {
    super.initState();

    _bounce = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    );
  }

  @override
  void didUpdateWidget(covariant WayhunterAnimatedNavigationBar oldWidget) {
    super.didUpdateWidget(oldWidget);

    if ((oldWidget.selectedIndex != widget.selectedIndex ||
            oldWidget.labels.length != widget.labels.length) &&
        !MediaQuery.of(context).disableAnimations) {
      _bounce.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _bounce.dispose();

    super.dispose();
  }

  Widget _activeCircle(double diameter) {
    return AnimatedBuilder(
      animation: _bounce,

      builder: (context, child) {
        final value = _bounce.isAnimating
            ? 0.84 + Curves.easeOutBack.transform(_bounce.value) * 0.16
            : 1.0;

        return Transform.scale(scale: value, child: child);
      },

      child: Container(
        width: diameter,
        height: diameter,

        decoration: BoxDecoration(
          shape: BoxShape.circle,

          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,

            colors: [Color(0xFF63CFFF), Color(0xFF06469C), Color(0xFF081B40)],
          ),

          border: Border.all(color: ImperialDesign.sapphire, width: 2),

          boxShadow: const [
            BoxShadow(
              color: Color(0x5506469C),
              blurRadius: 13,
              spreadRadius: 1,
              offset: Offset(0, 4),
            ),
          ],
        ),

        child: Icon(
          widget.icons[widget.selectedIndex],

          color: Colors.white,
          size: diameter * 0.51,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.labels.length;

    final duration = MediaQuery.of(context).disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 380);

    return ColoredBox(
      color: ImperialDesign.ice,

      child: SafeArea(
        top: false,

        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 0, 10, 5),

          child: LayoutBuilder(
            builder: (context, constraints) {
              final itemWidth = constraints.maxWidth / count;

              final diameter = math.min(49.0, itemWidth * 0.65);

              final center = itemWidth * (widget.selectedIndex + 0.5);

              return SizedBox(
                height: 76,

                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(end: center),

                  duration: duration,
                  curve: Curves.easeInOutCubic,

                  builder: (context, animatedCenter, _) {
                    final safeCenter = animatedCenter
                        .clamp(
                          itemWidth / 2,
                          constraints.maxWidth - itemWidth / 2,
                        )
                        .toDouble();

                    return Stack(
                      clipBehavior: Clip.none,

                      children: [
                        Positioned.fill(
                          child: CustomPaint(
                            painter: _NavBarPainter(
                              center: safeCenter,
                              circleDiameter: diameter,
                            ),
                          ),
                        ),

                        Positioned(
                          top: 0,
                          left: safeCenter - diameter / 2,

                          child: IgnorePointer(child: _activeCircle(diameter)),
                        ),

                        Positioned.fill(
                          child: Row(
                            children: [
                              for (int index = 0; index < count; index++)
                                Expanded(
                                  child: _navigationItem(index, duration),
                                ),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _navigationItem(int index, Duration duration) {
    final selected = widget.selectedIndex == index;

    return Semantics(
      button: true,
      selected: selected,

      child: Material(
        color: Colors.transparent,

        child: InkWell(
          borderRadius: BorderRadius.circular(18),

          onTap: () => widget.onSelected(index),

          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),

            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,

              children: [
                AnimatedOpacity(
                  opacity: selected ? 0 : 1,

                  duration: duration,

                  child: Icon(
                    widget.icons[index],

                    color: AuthBlue.navy,
                    size: 24,
                  ),
                ),

                const SizedBox(height: 7),

                AnimatedDefaultTextStyle(
                  duration: duration,

                  style: TextStyle(
                    color: selected ? ImperialDesign.blue : AuthBlue.navy,

                    fontSize: 11,

                    fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                  ),

                  child: Text(
                    widget.labels[index],

                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),

                const SizedBox(height: 11),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// =====================================================
// ANIMATED CURVED NOTCH
// =====================================================

class _NavBarPainter extends CustomPainter {
  const _NavBarPainter({required this.center, required this.circleDiameter});

  final double center;
  final double circleDiameter;

  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width;

    const top = 23.0;

    final bottom = size.height - 2;

    final halfWidth = circleDiameter / 2 + 7;

    final left = center - halfWidth;
    final right = center + halfWidth;

    const corner = 12.0;

    final path = Path()
      ..moveTo(2, bottom - corner)
      ..lineTo(2, top + corner)
      ..quadraticBezierTo(2, top, 2 + corner, top)
      ..lineTo(left, top)
      ..cubicTo(
        center - halfWidth * 0.55,
        top,
        center - halfWidth * 0.80,
        top + 29,
        center,
        top + 29,
      )
      ..cubicTo(
        center + halfWidth * 0.80,
        top + 29,
        center + halfWidth * 0.55,
        top,
        right,
        top,
      )
      ..lineTo(width - 2 - corner, top)
      ..quadraticBezierTo(width - 2, top, width - 2, top + corner)
      ..lineTo(width - 2, bottom - corner)
      ..quadraticBezierTo(width - 2, bottom, width - 2 - corner, bottom)
      ..lineTo(2 + corner, bottom)
      ..quadraticBezierTo(2, bottom, 2, bottom - corner)
      ..close();

    canvas.drawShadow(path, const Color(0x44314F70), 5, false);

    final fill = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,

        colors: [Colors.white, Color(0xFFF4FAFF)],
      ).createShader(Offset.zero & size);

    canvas.drawPath(path, fill);

    final border = Paint()
      ..color = ImperialDesign.sapphire.withValues(alpha: 0.90)
      ..strokeWidth = 1.3
      ..style = PaintingStyle.stroke;

    canvas.drawPath(path, border);
  }

  @override
  bool shouldRepaint(covariant _NavBarPainter oldDelegate) {
    return oldDelegate.center != center ||
        oldDelegate.circleDiameter != circleDiameter;
  }
}
