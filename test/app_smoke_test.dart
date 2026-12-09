import 'package:wayhunter_mobile/app/navigation/wayhunter_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wayhunter_mobile/app/wayhunter_app.dart';

void main() {
  testWidgets('home can select a module and updates the second tab', (
    tester,
  ) async {
    await tester.pumpWidget(const WayhunterApp());
    await tester.pumpAndSettle();

    for (final module in ['traveler', 'hunter', 'game']) {
      expect(find.byKey(ValueKey('home-module-$module')), findsOneWidget);
    }

    final hunterCard = find.byKey(const ValueKey('home-module-hunter'));

    await tester.ensureVisible(hunterCard);
    expect(hunterCard.hitTestable(), findsOneWidget);
    await tester.tap(hunterCard);
    await tester.pumpAndSettle();
    expect(find.text('Add a new place'), findsOneWidget);
    expect(find.byType(WayhunterAnimatedNavigationBar), findsOneWidget);
  });
}
