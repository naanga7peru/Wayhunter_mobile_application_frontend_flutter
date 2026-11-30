import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wayhunter_mobile/app/bootstrap/foundation_services.dart';
import 'package:wayhunter_mobile/app/router/app_router.dart';
import 'package:wayhunter_mobile/app/router/app_routes.dart';
import 'package:wayhunter_mobile/app/wayhunter_app.dart';
import 'package:wayhunter_mobile/core/auth/session_controller.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/storage/credential_store.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_controls.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_states.dart';
import 'package:wayhunter_mobile/features/hunter/data/hunter_preview_drafts.dart';
import 'package:wayhunter_mobile/features/hunter/domain/hunter_draft.dart';
import 'package:wayhunter_mobile/features/hunter/domain/hunter_history.dart';
import 'package:wayhunter_mobile/features/hunter/presentation/hunter_draft_screen.dart';
import 'package:wayhunter_mobile/features/hunter/presentation/hunter_screens.dart';
import 'package:wayhunter_mobile/shared/domain/models/navigation_refs.dart';

import '../../foundation/api_client_test.dart' show FakeTransport;
import '../../foundation/session_and_device_test.dart'
    show MemoryCredentialStore;

void main() {
  testWidgets(
    'Hunter validates, creates, edits and discards a separate demo draft',
    (tester) async {
      await tester.pumpWidget(const WayhunterApp());
      await tester.tap(find.text('Location Hunter'));
      await tester.pumpAndSettle();
      expect(find.text('Published discoveries unavailable'), findsOneWidget);

      await _tap(tester, 'Add New Place');
      await _enter(tester, 'Place name', '   ');
      await _enter(tester, 'Description', 'x' * 2001);
      await _enter(tester, 'Latitude', 'NaN');
      await _enter(tester, 'Longitude', '181');
      await _tap(tester, 'Review place details');
      expect(find.text('Enter a place name.'), findsOneWidget);
      expect(find.text('Enter a district.'), findsOneWidget);
      expect(find.text('Use at most 2000 characters.'), findsOneWidget);
      expect(
        find.text('Enter a coordinate between -90 and 90.'),
        findsOneWidget,
      );
      expect(
        find.text('Enter a coordinate between -180 and 180.'),
        findsOneWidget,
      );

      await _fillDraft(tester);
      await _tap(tester, 'Review place details');
      expect(find.text('Hill lookout'), findsOneWidget);
      expect(find.text('Claimed district Test district'), findsOneWidget);
      expect(
        find.textContaining('Evidence verification is unavailable'),
        findsOneWidget,
      );
      expect(find.text('Preview submission'), findsNothing);
      await _tap(tester, 'Save demo draft');
      expect(find.text('Demo draft saved for this session'), findsOneWidget);
      await _openConfirmation(tester, 'Preview submission');
      expect(find.text('Preview submission intent?'), findsOneWidget);
      expect(find.textContaining('Submission preview complete'), findsNothing);
      await tester.tap(_dialogText('Confirm intent'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Submission preview complete'),
        findsOneWidget,
      );
      expect(find.text('Pending'), findsNothing);
      expect(find.text('Approved'), findsNothing);
      expect(find.textContaining('Coins'), findsNothing);

      await _tap(tester, 'Edit draft');
      await _enter(tester, 'Place name', 'Updated lookout');
      await _tap(tester, 'Review place details');
      await _tap(tester, 'Save demo draft');
      await _back(tester);
      await _back(tester);
      await _tap(tester, 'My Hunts');
      expect(find.text('Hunt history unavailable'), findsOneWidget);
      expect(find.text('Demo drafts'), findsOneWidget);
      expect(find.text('Hill lookout'), findsNothing);
      await _tap(tester, 'Updated lookout');
      expect(find.text('Edit demo draft'), findsOneWidget);
      expect(find.text('Test district'), findsOneWidget);
      expect(find.text('80.1'), findsOneWidget);
      await _tap(tester, 'Review place details');
      await _openConfirmation(tester, 'Discard draft');
      await tester.tap(_dialogText('Discard draft'));
      await tester.pumpAndSettle();
      expect(find.text('My Hunts'), findsOneWidget);
      expect(find.text('No demo drafts yet.'), findsOneWidget);
    },
  );

  testWidgets('Hunter history keeps development examples separate', (
    tester,
  ) async {
    await tester.pumpWidget(const WayhunterApp());
    await tester.tap(find.text('Location Hunter'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('My Hunts'));
    await tester.pumpAndSettle();
    expect(find.text('Hunt history unavailable'), findsOneWidget);
    expect(find.text('Approved'), findsNothing);

    await tester.tap(find.text('View development demo'));
    await tester.pumpAndSettle();
    expect(find.text('Development demo data'), findsOneWidget);
    for (final status in ['Pending', 'Approved', 'Rejected']) {
      expect(find.text(status), findsOneWidget);
    }
    await tester.tap(find.text('Sample lakeside path'));
    await tester.pumpAndSettle();
    expect(find.text('Development demo data'), findsOneWidget);
    expect(find.textContaining('Sample reason:'), findsOneWidget);
    expect(find.textContaining('Coins'), findsNothing);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Return to My Hunts'));
    await tester.pumpAndSettle();
    expect(find.text('Hunt history unavailable'), findsOneWidget);
    expect(find.text('Development demo data'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Add New Place'), findsOneWidget);
  });

  testWidgets('My Hunts loads, handles a read error, and retries to empty', (
    tester,
  ) async {
    final history = _RetryHistory();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: MyHuntsScreen(history: history)),
      ),
    );
    expect(find.byType(WayhunterLoadingView), findsOneWidget);

    history.firstRead.completeError(const ApiException(ApiError.network));
    await tester.pumpAndSettle();
    expect(find.text('Could not load hunts'), findsOneWidget);
    expect(find.text('Check your connection and try again.'), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('No hunts yet'), findsOneWidget);
  });

  testWidgets('Hunter Add New Place rejects unexpected route arguments', (
    tester,
  ) async {
    await tester.pumpWidget(const WayhunterApp());
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .pushNamed<void>(hunterAddNewPlaceRoute, arguments: 'unexpected');
    await tester.pumpAndSettle();
    expect(find.text('This destination is unavailable.'), findsOneWidget);
  });

  for (final (kind, title) in [
    (ApiError.unauthorized, 'Session expired'),
    (ApiError.forbidden, 'Hunt access denied'),
    (ApiError.notFound, 'Hunt unavailable'),
  ]) {
    testWidgets('Owner detail handles ${kind.name} without unsafe retry', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MyHuntsScreen(
              history: const _OwnerHistory(),
              readStatus: (_) async => throw ApiException(kind),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _tap(tester, 'Owned place');
      expect(find.text(title), findsOneWidget);
      expect(find.text('Pending'), findsNothing);
      expect(find.text('Retry'), findsNothing);
    });
  }

  testWidgets('Preview intent is guarded while an operation is pending', (
    tester,
  ) async {
    final workspace = _DelayedPreview();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AddNewPlaceScreen(workspace: workspace, isCurrent: () => true),
        ),
      ),
    );
    await _fillDraft(tester);
    await _tap(tester, 'Review place details');
    await _tap(tester, 'Save demo draft');
    final button = find.widgetWithText(WayhunterButton, 'Preview submission');
    final preview = tester.widget<WayhunterButton>(button).onPressed!;
    preview();
    preview();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(_dialogText('Confirm intent'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(workspace.requests, 1);
    expect(find.bySemanticsLabel('Updating demo draft'), findsOneWidget);
    preview();
    expect(workspace.requests, 1);
    workspace.complete.complete();
    await tester.pumpAndSettle();
    expect(find.textContaining('Submission preview complete'), findsOneWidget);
    expect(find.text('Pending'), findsNothing);
  });

  for (final (kind, message) in [
    (
      ApiError.conflict,
      'This draft changed. Open Demo drafts again before editing.',
    ),
    (
      ApiError.network,
      'The change could not be confirmed. Check Demo drafts before trying again.',
    ),
  ]) {
    testWidgets('Demo save reports ${kind.name} and blocks repeat writes', (
      tester,
    ) async {
      final workspace = _FailedSave(kind);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AddNewPlaceScreen(
              workspace: workspace,
              isCurrent: () => true,
            ),
          ),
        ),
      );
      await _fillDraft(tester);
      await _tap(tester, 'Review place details');
      final save = find.widgetWithText(WayhunterButton, 'Save demo draft');
      final action = tester.widget<WayhunterButton>(save).onPressed!;
      await _tap(tester, 'Save demo draft');
      expect(find.text(message), findsOneWidget);
      expect(tester.widget<WayhunterButton>(save).onPressed, isNull);
      action();
      expect(workspace.requests, 1);
      expect(find.text('Hill lookout'), findsOneWidget);
    });
  }

  testWidgets(
    'Authenticated demo drafts use no HTTP writes and are isolated on account switch',
    (tester) async {
      final session = SessionController(MemoryCredentialStore());
      addTearDown(session.dispose);
      await session.authenticate(
        const SessionCredential(
          user: UserRef('hunter-one'),
          accessToken: 'hunter-one-token',
        ),
      );
      final requests = <TransportRequest>[];
      final router = AppRouter((_) {});
      await tester.pumpWidget(
        FoundationServices(
          session: session,
          api: ApiClient(
            baseUrl: Uri.https('example.invalid'),
            tokens: session,
            transport: FakeTransport((request) async {
              requests.add(request);
              expect(request.method, ApiMethod.get);
              expect(
                request.uri.path,
                anyOf(
                  '/api/mobile/hunter/places',
                  '/api/mobile/hunter/submissions',
                ),
              );
              return TransportResponse(200, utf8.encode('[]'));
            }),
          ),
          child: MaterialApp(
            onGenerateRoute: router.onGenerateRoute,
            home: Scaffold(
              body: Builder(
                builder: (context) =>
                    router.destination(context, AppRoutes.hunter),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _tap(tester, 'Add New Place');
      await _fillDraft(tester);
      await _tap(tester, 'Review place details');
      await _tap(tester, 'Save demo draft');
      await _openConfirmation(tester, 'Preview submission');
      await tester.tap(_dialogText('Confirm intent'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Submission preview complete'),
        findsOneWidget,
      );
      expect(requests, hasLength(1));
      await _back(tester);
      await _back(tester);
      await _tap(tester, 'My Hunts');
      expect(find.text('No hunts yet'), findsOneWidget);
      await _tap(tester, 'Hill lookout');
      expect(find.text('Edit demo draft'), findsOneWidget);
      await session.authenticate(
        const SessionCredential(
          user: UserRef('hunter-two'),
          accessToken: 'hunter-two-token',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Hill lookout'), findsNothing);
      expect(find.text('Demo draft unavailable'), findsOneWidget);
      await _back(tester);
      expect(find.text('No demo drafts yet.'), findsOneWidget);
      expect(
        requests.every((request) => request.method == ApiMethod.get),
        isTrue,
      );
    },
  );

  testWidgets(
    'authenticated Hunter routes retry discovery and refresh owner status',
    (tester) async {
      const id = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee';
      const stamp = '2026-11-26T08:00:00Z';
      const summary = {
        'placeName': 'Owned lookout',
        'district': 'Kandy',
        'createdAtUtc': stamp,
        'submittedAtUtc': stamp,
      };
      final session = SessionController(MemoryCredentialStore());
      addTearDown(session.dispose);
      await session.authenticate(
        const SessionCredential(
          user: UserRef('owner-one'),
          accessToken: 'hunter-route-session',
        ),
      );
      var placesCalls = 0;
      final transport = FakeTransport((request) async {
        expect(request.method, ApiMethod.get);
        expect(request.headers['Authorization'], 'Bearer hunter-route-session');
        final Object data;
        switch (request.uri.path) {
          case '/api/mobile/hunter/places':
            if (placesCalls++ == 0) return const TransportResponse(503, []);
            data = [
              {
                'submissionId': id,
                'placeName': 'Published trail',
                'district': 'Kandy',
                'latitude': 7,
                'longitude': 80,
                'approvedAtUtc': stamp,
              },
            ];
          case '/api/mobile/hunter/submissions':
            data = [
              {...summary, 'submissionId': id, 'status': 1},
            ];
          case '/api/mobile/hunter/submissions/$id':
            data = {...summary, 'status': 3};
          default:
            fail('Unexpected Hunter endpoint');
        }
        return TransportResponse(200, utf8.encode(jsonEncode(data)));
      });
      final router = AppRouter((_) {});
      await tester.pumpWidget(
        FoundationServices(
          session: session,
          api: ApiClient(
            baseUrl: Uri.https('example.invalid'),
            transport: transport,
            tokens: session,
          ),
          child: MaterialApp(
            onGenerateRoute: router.onGenerateRoute,
            home: Scaffold(
              body: Builder(
                builder: (context) =>
                    router.destination(context, AppRoutes.hunter),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> tap(String label) async {
        final target = find.text(label);
        await tester.ensureVisible(target);
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      expect(find.text('Could not load published discoveries'), findsOneWidget);
      await tap('Retry');
      expect(find.text('Published trail'), findsOneWidget);
      await tap('My Hunts');
      expect(find.text('Pending'), findsOneWidget);
      await tap('Owned lookout');
      expect(find.text('Approved'), findsOneWidget);
      expect(find.text('Pending'), findsNothing);
      await session.clear();
      await tester.pumpAndSettle();
      expect(find.text('Hunt status unavailable'), findsOneWidget);
      expect(find.text('Owned lookout'), findsNothing);
    },
  );
}

Future<void> _tap(WidgetTester tester, String label) async {
  final target = find.text(label);
  await tester.pumpAndSettle();
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _enter(WidgetTester tester, String label, String value) async {
  final target = find.widgetWithText(TextFormField, label);
  await tester.ensureVisible(target);
  await tester.enterText(target, value);
  await tester.pump();
}

Future<void> _fillDraft(WidgetTester tester) async {
  await _enter(tester, 'Place name', '  Hill lookout  ');
  await _enter(tester, 'Description', '');
  await _enter(tester, 'Claimed district', 'Test district');
  await _enter(tester, 'Latitude', '7.1');
  await _enter(tester, 'Longitude', '80.1');
}

Future<void> _back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

Finder _dialogText(String label) =>
    find.descendant(of: find.byType(AlertDialog), matching: find.text(label));

Future<void> _openConfirmation(WidgetTester tester, String label) async {
  final target = find.text(label);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
}

class _OwnerHistory implements HunterHistory {
  const _OwnerHistory();

  @override
  Future<List<HuntSummary>> load() async => const [
    HuntSummary(
      id: 'owner-id',
      name: 'Owned place',
      status: HuntStatus.pending,
    ),
  ];
}

class _DelayedPreview extends HunterPreviewDrafts {
  final complete = Completer<void>();
  int requests = 0;

  @override
  Future<void> previewSubmission(HunterPreviewDraft draft) async {
    requests++;
    await complete.future;
    await super.previewSubmission(draft);
  }
}

class _FailedSave extends HunterPreviewDrafts {
  _FailedSave(this.kind);
  final ApiError kind;
  int requests = 0;

  @override
  Future<HunterPreviewDraft> save(
    HunterDraftInput input, {
    HunterPreviewDraft? current,
  }) async {
    requests++;
    throw ApiException(kind);
  }
}

class _RetryHistory implements HunterHistory {
  final firstRead = Completer<List<HuntSummary>>();
  bool _hasLoaded = false;

  @override
  Future<List<HuntSummary>> load() {
    if (_hasLoaded) return Future.value(const []);
    _hasLoaded = true;
    return firstRead.future;
  }
}
