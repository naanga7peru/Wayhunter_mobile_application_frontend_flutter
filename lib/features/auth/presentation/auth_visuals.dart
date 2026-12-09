import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_royal_gold.dart';

abstract final class AuthBlue {
  static const navy = Color(0xFF102343);
  static const blue = Color(0xFF06469C);
  static const cyan = Color(0xFF00B4E6);
  static const pale = Color(0xFFEAF7FF);
  static const mist = Color(0xFFD5EEFA);
  static const white = Colors.white;

  static const gold = Color(0xFFD4AF37);
  static const lightGold = Color(0xFFFFE5A0);
  static const darkGold = Color(0xFFB8860B);
}

class AuthBlueBackground extends StatefulWidget {
  const AuthBlueBackground({super.key, required this.child});

  final Widget child;

  @override
  State<AuthBlueBackground> createState() => _AuthBlueBackgroundState();
}

class _AuthBlueBackgroundState extends State<AuthBlueBackground> {
  @override
  void initState() {
    super.initState();

    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: ImperialFullScreenBackground.overlayStyle,
      child: Stack(
        fit: StackFit.passthrough,
        clipBehavior: Clip.none,
        children: [
          Positioned(
            top: -media.viewPadding.top,
            bottom: -media.viewPadding.bottom,
            left: 0,
            right: 0,
            child: const IgnorePointer(
              child: ImperialFullScreenBackground(child: SizedBox.expand()),
            ),
          ),
          Material(type: MaterialType.transparency, child: widget.child),
        ],
      ),
    );
  }
}

class AuthBrand extends StatelessWidget {
  const AuthBrand({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final animate = ImperialDesign.motionEnabled(context);

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: animate ? const Duration(milliseconds: 650) : Duration.zero,
      curve: Curves.easeOutCubic,
      builder: (context, value, child) {
        return Opacity(
          opacity: value,
          child: Transform.scale(scale: 0.94 + value * 0.06, child: child),
        );
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          RoyalGoldEffect(
            mode: RoyalGoldMode.logo,
            child: SizedBox(
              width: double.infinity,
              height: compact ? 100 : 175,
              child: Center(
                child: Image.asset(
                  'assets/images/branding/wayhunter_logo.png',
                  height: compact ? 84 : 145,
                  width: compact ? 210 : 310,
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.high,
                  semanticLabel: 'Official Wayhunter logo',
                  errorBuilder: (context, error, stackTrace) {
                    return Text(
                      'WAYHUNTER',
                      style: TextStyle(
                        color: AuthBlue.navy,
                        fontSize: compact ? 22 : 34,
                        fontWeight: FontWeight.w900,
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
          if (!compact) ...[
            const SizedBox(height: 6),
            const Text(
              'TRAVEL • HUNT • PLAY • EXPLORE',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AuthBlue.navy,
                fontSize: 10,
                letterSpacing: 1.5,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}

class AuthGlassCard extends StatelessWidget {
  const AuthGlassCard({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return RoyalGoldEffect(
      mode: RoyalGoldMode.frame,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          borderRadius: ImperialDesign.cardRadius,
          boxShadow: [
            BoxShadow(
              color: Color(0x2006469C),
              blurRadius: 19,
              offset: Offset(0, 7),
            ),
          ],
        ),
        child: Material(
          color: Colors.white,
          surfaceTintColor: Colors.transparent,
          shape: const RoundedRectangleBorder(
            borderRadius: ImperialDesign.cardRadius,
            side: BorderSide(color: ImperialDesign.sapphire, width: 1.2),
          ),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: padding ?? const EdgeInsets.all(22),
            child: child,
          ),
        ),
      ),
    );
  }
}

InputDecoration authInputDecoration(
  String label,
  IconData icon, {
  String? hint,
  Widget? suffix,
}) {
  final radius = BorderRadius.circular(16);

  return InputDecoration(
    labelText: label,
    hintText: hint,
    prefixIcon: Icon(icon, color: AuthBlue.blue, size: 23),
    suffixIcon: suffix,
    suffixIconColor: AuthBlue.blue,
    filled: true,
    fillColor: Colors.white,
    labelStyle: const TextStyle(
      color: AuthBlue.navy,
      fontWeight: FontWeight.w600,
    ),
    floatingLabelStyle: const TextStyle(
      color: AuthBlue.blue,
      fontWeight: FontWeight.w700,
    ),
    hintStyle: const TextStyle(color: Color(0xFF607D8C), fontSize: 14),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
    border: OutlineInputBorder(
      borderRadius: radius,
      borderSide: const BorderSide(color: ImperialDesign.sapphire),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: radius,
      borderSide: const BorderSide(color: ImperialDesign.sapphire, width: 1.2),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: radius,
      borderSide: const BorderSide(color: AuthBlue.blue, width: 2),
    ),
    errorBorder: OutlineInputBorder(
      borderRadius: radius,
      borderSide: const BorderSide(color: Color(0xFFD84343), width: 1.5),
    ),
    focusedErrorBorder: OutlineInputBorder(
      borderRadius: radius,
      borderSide: const BorderSide(color: Color(0xFFD84343), width: 2),
    ),
    disabledBorder: OutlineInputBorder(
      borderRadius: radius,
      borderSide: const BorderSide(color: Color(0xFFD3E4EF)),
    ),
  );
}

ButtonStyle authPrimaryStyle() => FilledButton.styleFrom(
  backgroundColor: AuthBlue.blue,
  foregroundColor: Colors.white,
  disabledBackgroundColor: const Color(0xFFD2DAE4),
  disabledForegroundColor: const Color(0xFF64748B),
  minimumSize: const Size.fromHeight(56),
  elevation: 0,
  side: const BorderSide(color: ImperialDesign.sapphire, width: 1.3),
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
  textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
);

class AuthAnimatedPrimaryButton extends StatelessWidget {
  const AuthAnimatedPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: RoyalGoldButton(
        label: label,
        onPressed: onPressed,
        loading: loading,
      ),
    );
  }
}

class AuthSecondaryButton extends StatelessWidget {
  const AuthSecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: AuthBlue.navy,
        backgroundColor: Colors.white,
        minimumSize: const Size.fromHeight(52),
        side: const BorderSide(color: ImperialDesign.sapphire, width: 1.3),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
      ),
      child: Text(label),
    );
  }
}

class AuthBrightPresentation extends InheritedWidget {
  const AuthBrightPresentation({super.key, required super.child});

  static bool enabled(BuildContext context) => true;

  @override
  bool updateShouldNotify(AuthBrightPresentation oldWidget) => false;
}
