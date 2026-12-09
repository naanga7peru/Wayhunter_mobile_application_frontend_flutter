import 'package:flutter/material.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_royal_gold.dart';
import 'package:wayhunter_mobile/core/theme/wayhunter_tokens.dart';

class WayhunterPageScaffold extends StatelessWidget {
  const WayhunterPageScaffold({
    super.key,
    required this.body,
    this.appBar,
    this.bottomNavigationBar,
    this.resizeToAvoidBottomInset,
  });

  final Widget body;
  final PreferredSizeWidget? appBar;
  final Widget? bottomNavigationBar;
  final bool? resizeToAvoidBottomInset;

  @override
  Widget build(BuildContext context) {
    final originalTheme = Theme.of(context);

    final transparentTheme = originalTheme.copyWith(
      scaffoldBackgroundColor: Colors.transparent,
      appBarTheme: originalTheme.appBarTheme.copyWith(
        backgroundColor: Colors.transparent,
        foregroundColor: ImperialDesign.navy,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        systemOverlayStyle: ImperialFullScreenBackground.overlayStyle,
      ),
    );

    return ImperialFullScreenBackground(
      child: Theme(
        data: transparentTheme,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: appBar,
          bottomNavigationBar: bottomNavigationBar,
          resizeToAvoidBottomInset: resizeToAvoidBottomInset,
          body: body,
        ),
      ),
    );
  }
}

class WayhunterHeader extends StatelessWidget {
  const WayhunterHeader({super.key, required this.title, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: theme.textTheme.headlineMedium),
        ),
        if (subtitle case final text?) ...[
          const SizedBox(height: WayhunterLayout.small),
          Text(text, style: theme.textTheme.bodyMedium),
        ],
      ],
    );
  }
}
