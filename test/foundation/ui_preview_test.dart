import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wayhunter_mobile/app/bootstrap/foundation_services.dart';
import 'package:wayhunter_mobile/dev/ui_preview_main.dart' as preview;

const _banner = 'UI PREVIEW — NO BACKEND';

Future<void> _tap(WidgetTester tester, String label) async {
  final matches = find.text(label);
  if (matches.evaluate().isEmpty &&
      find.text('Preview screens').evaluate().isNotEmpty) {
    await tester.scrollUntilVisible(matches, 90);
  }
  expect(matches, findsWidgets, reason: 'Missing preview control: $label');
  final target = matches.first;
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
  expect(find.text(_banner).hitTestable(), findsOneWidget);
  expect(tester.takeException(), isNull);
}

Future<void> _back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
  expect(find.text(_banner).hitTestable(), findsOneWidget);
}

Future<void> _openMenu(WidgetTester tester) async {
  await tester.tap(find.byIcon(Icons.list_alt));
  await tester.pumpAndSettle();
  expect(find.text('Preview screens'), findsOneWidget);
}

void main() {
  testWidgets('entrypoint does not launch under the normal test flavor', (
    tester,
  ) async {
    expect(appFlavor, isNot('preview'));
    preview.main();
    await tester.pump();
    expect(find.byType(preview.UiPreviewApp), findsNothing);
  });

  testWidgets('compact preview opens local modules and blocks live routes', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final calls = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    const channels = [
      MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      MethodChannel('flutter.baseflow.com/geolocator'),
      MethodChannel('flutter.baseflow.com/geolocator_updates'),
      MethodChannel('wayhunter/maps_smoke'),
      MethodChannel('plugins.flutter.io/url_launcher'),
    ];
    for (final channel in channels) {
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(channel.name);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    }

    await HttpOverrides.runZoned(
      () async {
        await tester.pumpWidget(const preview.UiPreviewApp());
        await tester.pumpAndSettle();
        expect(find.byType(FoundationServices), findsNothing);
        expect(find.text('Choose your adventure'), findsOneWidget);

        await _tap(tester, 'Traveler');
        await _tap(tester, 'Create New Trip');
        expect(find.text('Unavailable in UI preview'), findsOneWidget);
        await _back(tester);
        await _tap(tester, 'Home');
        await _tap(tester, 'Location Hunter');
        await _tap(tester, 'Add New Place');
        expect(find.textContaining('Demo', findRichText: true), findsWidgets);
        await _back(tester);
        await _tap(tester, 'Home');
        await _tap(tester, 'Game');
        await _tap(tester, 'Play Game');
        await _tap(tester, 'Browse DEMO games');
        expect(find.text('Coastal Clues'), findsOneWidget);
        await _back(tester);
        await _back(tester);

        for (final (link, title) in [
          ('Active Trip', 'Active Trip unavailable'),
          ('Notifications', 'Notifications unavailable'),
          ('Wallet', 'Open Wallet DEMO'),
        ]) {
          await _openMenu(tester);
          await _tap(tester, link);
          expect(find.text(title), findsOneWidget);
          await _back(tester);
        }
        expect(calls, isEmpty);
        expect(tester.takeException(), isNull);
      },
      createHttpClient: (_) {
        calls.add('HTTP');
        throw StateError('Preview must not create an HTTP client');
      },
    );
  });

  testWidgets('auth forms retain the label and never complete sign in or OTP', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(const preview.UiPreviewApp());
    await _openMenu(tester);
    await _tap(tester, 'Sign In');
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.first, 'sample@example.invalid');
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await tester.pumpAndSettle();
    await tester.ensureVisible(fields.last);
    await tester.enterText(fields.last, 'Sample text');
    await tester.pumpAndSettle();
    final submit = find.widgetWithText(FilledButton, 'Sign In');
    await tester.ensureVisible(submit);
    await tester.pumpAndSettle();
    expect(submit.hitTestable(), findsOneWidget);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(
      find.text('Authentication is unavailable on this app configuration.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    tester.view.resetViewInsets();
    await _back(tester);

    await _openMenu(tester);
    await _tap(tester, 'OTP form');
    await _tap(tester, 'Resend OTP');
    expect(find.text('Resend API not connected yet'), findsOneWidget);
    await _back(tester);
    expect(find.text('Choose your adventure'), findsOneWidget);
  });
}
