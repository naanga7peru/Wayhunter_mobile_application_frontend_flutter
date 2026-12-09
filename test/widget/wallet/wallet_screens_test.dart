import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:wayhunter_mobile/app/bootstrap/foundation_services.dart';
import 'package:wayhunter_mobile/app/router/app_router.dart';
import 'package:wayhunter_mobile/app/router/app_routes.dart';
import 'package:wayhunter_mobile/core/auth/session_controller.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/storage/credential_store.dart';
import 'package:wayhunter_mobile/features/wallet/domain/repositories/wallet_reader.dart';
import 'package:wayhunter_mobile/features/wallet/domain/repositories/voucher_redemption_repository.dart';
import 'package:wayhunter_mobile/features/wallet/domain/voucher_redemption.dart';
import 'package:wayhunter_mobile/features/wallet/domain/wallet_preview.dart';
import 'package:wayhunter_mobile/features/wallet/presentation/wallet_screens.dart';
import 'package:wayhunter_mobile/shared/domain/models/navigation_refs.dart';

import '../../foundation/api_client_test.dart' show FakeTransport;
import '../../foundation/session_and_device_test.dart'
    show MemoryCredentialStore;

Future<void> tapLabel(WidgetTester tester, String label) async {
  final target = find.text(label);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

class _Reader implements WalletReader {
  Future<LiveWalletBalance?> Function() balance = () async =>
      (posted: 310, reserved: 10, spendable: 300, lifetimeEarned: 510);
  Future<WalletTransactionPage> Function(int, int) transactions =
      (page, size) async => (
        page: page,
        pageSize: size,
        totalCount: 0,
        items: <LiveWalletTransaction>[],
      );
  Future<List<LiveVoucherOffer>> Function() offers = () async => [];
  final pages = <int>[];

  @override
  Future<LiveWalletBalance?> readBalance() => balance();

  @override
  Future<WalletTransactionPage> readTransactions({
    int page = 1,
    int pageSize = 20,
    bool rewardsOnly = false,
  }) {
    pages.add(page);
    return transactions(page, pageSize);
  }

  @override
  Future<List<LiveVoucherOffer>> readOffers() => offers();

  @override
  Future<LiveVoucherOffer> readOffer(String id) async =>
      (await offers()).singleWhere((offer) => offer.id == id);
}

void main() {
  testWidgets('voucher lookup reveals QR only after issued status', (
    tester,
  ) async {
    final repository = _RedemptionRepository()..approved = true;
    await tester.pumpWidget(
      MaterialApp(
        home: WalletHomeScreen(
          reader: _Reader(),
          redemption: repository,
          allowRedemptionMutations: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tapLabel(tester, 'Find voucher request');
    await tester.enterText(find.byType(TextFormField), _requestId);
    await tapLabel(tester, 'Find request');
    expect(find.text('Approved'), findsOneWidget);
    expect(find.byType(QrImageView), findsNothing);
    await tapLabel(tester, 'Check voucher issuance');
    expect(find.text('Awaiting issuance'), findsOneWidget);
    expect(find.byType(QrImageView), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();

    repository.issued = true;
    await tapLabel(tester, 'Check voucher issuance');
    expect(find.text('Voucher issued'), findsOneWidget);
    expect(find.text('Voucher code: TEST-ONLY'), findsOneWidget);
    expect(find.byType(QrImageView), findsOneWidget);
    expect(find.text('Protected voucher image unavailable'), findsOneWidget);
  });
  testWidgets(
    'live redemption checks balance and reconciles an uncertain create',
    (tester) async {
      var spendable = 10099;
      final reader = _Reader();
      reader.balance = () async => (
        posted: spendable,
        reserved: 0,
        spendable: spendable,
        lifetimeEarned: spendable,
      );
      reader.offers = () async => [
        (
          id: 'test-offer',
          code: 'TEST-OFFER',
          cost: 10000,
          referenceValueLkr: 100,
          validUntil: DateTime.now().add(const Duration(days: 1)),
          availableStock: 1,
          isEligible: true,
        ),
      ];
      final repository = _RedemptionRepository();
      await tester.pumpWidget(
        MaterialApp(
          home: WalletHomeScreen(
            reader: reader,
            redemption: repository,
            allowRedemptionMutations: true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tapLabel(tester, 'Voucher Offers');
      await tapLabel(tester, 'TEST-OFFER');
      await tapLabel(tester, 'Review redemption');
      expect(
        find.text('At least 10,100 spendable Coins are required.'),
        findsOneWidget,
      );
      expect(repository.creates, 0);

      spendable = 10100;
      await tapLabel(tester, 'Review redemption');
      await tapLabel(tester, 'Request voucher');
      expect(repository.creates, 1);
      expect(find.text('Pending Admin review'), findsNothing);
      repository.missingOnNextRead = true;
      await tapLabel(tester, 'Check request status');
      expect(repository.creates, 1);
      expect(
        find.textContaining('request could not be confirmed'),
        findsOneWidget,
      );
      await tapLabel(tester, 'Check request status');
      expect(repository.creates, 1);
      expect(find.text('Pending Admin review'), findsOneWidget);
      expect(find.text('Check voucher issuance'), findsNothing);

      await tester.ensureVisible(find.byType(TextFormField));
      await tester.enterText(find.byType(TextFormField), 'Entered in error');
      await tapLabel(tester, 'Review cancellation');
      await tapLabel(tester, 'Cancel request');
      expect(repository.cancelReason, 'Entered in error');
      expect(find.text('Cancelled'), findsOneWidget);
    },
  );
  testWidgets('Wallet route uses the shared session and clears data on sign-out', (
    tester,
  ) async {
    final session = SessionController(MemoryCredentialStore());
    addTearDown(session.dispose);
    final transport = FakeTransport((request) async {
      final body = request.uri.path.endsWith('/transactions')
          ? '{"page":1,"pageSize":20,"totalCount":1,"items":[{"transactionId":"aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee","kind":1,"coinsAmount":777,"status":"Posted","rewardType":1,"recordedAtUtc":"2026-11-26T08:00:00Z"}]}'
          : '{"postedCoins":300,"reservedCoins":0,"spendableCoins":300,"lifetimeEarnedCoins":500}';
      return TransportResponse(200, utf8.encode(body));
    });
    final router = AppRouter((_) {});
    await tester.pumpWidget(
      FoundationServices(
        session: session,
        api: ApiClient(
          baseUrl: Uri.parse('https://example.invalid'),
          transport: transport,
          tokens: session,
        ),
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) =>
                  router.destination(context, AppRoutes.wallet),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Wallet balance unavailable'), findsOneWidget);
    expect(transport.requests, isEmpty);
    await session.authenticate(
      const SessionCredential(
        user: UserRef('test-user'),
        accessToken: 'route-test-token',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('300'), findsOneWidget);
    await tapLabel(tester, 'Transaction History');
    expect(find.text('+777 Coins'), findsOneWidget);
    expect(
      transport.requests.map((request) => request.headers['Authorization']),
      ['Bearer route-test-token', 'Bearer route-test-token'],
    );
    await session.clear();
    await tester.pumpAndSettle();
    expect(find.text('Wallet session changed'), findsOneWidget);
    expect(find.text('+777 Coins'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Wallet balance unavailable'), findsOneWidget);
    expect(find.text('300'), findsNothing);
  });

  testWidgets('live balance loads, retries and isolates the debug demo', (
    tester,
  ) async {
    final first = Completer<LiveWalletBalance?>();
    final reader = _Reader();
    final successfulBalance = reader.balance;
    reader.balance = () => first.future;
    await tester.pumpWidget(
      MaterialApp(home: WalletHomeScreen(reader: reader)),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    first.completeError(const ApiException(ApiError.server));
    await tester.pumpAndSettle();
    expect(find.text('Could not load Coins balance'), findsOneWidget);
    reader.balance = successfulBalance;
    await tapLabel(tester, 'Retry');
    expect(find.text('300'), findsOneWidget);
    expect(find.text('Reserved Coins · 10'), findsOneWidget);
    expect(find.text('Posted balance · 310 Coins'), findsOneWidget);
    expect(find.text('Lifetime-earned Coins · 510'), findsOneWidget);
    expect(find.text('10,500'), findsNothing);
    await tapLabel(tester, 'Open Wallet DEMO');
    expect(find.text('DEMO · Sample data'), findsOneWidget);
    expect(find.text('10,500'), findsOneWidget);
    expect(find.text('Lifetime-earned Coins · 510'), findsNothing);
    await tapLabel(tester, 'Transaction History');
    expect(reader.pages, isEmpty);
  });

  testWidgets('live wallet shows empty balance, history and offers', (
    tester,
  ) async {
    final reader = _Reader();
    reader.balance = () async => null;
    await tester.pumpWidget(
      MaterialApp(home: WalletHomeScreen(reader: reader)),
    );
    await tester.pumpAndSettle();
    expect(find.text('No Coins wallet found'), findsOneWidget);
    await tapLabel(tester, 'Transaction History');
    expect(find.text('No transactions on this page'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tapLabel(tester, 'Voucher Offers');
    expect(find.text('No voucher offers'), findsOneWidget);
  });

  testWidgets('history retries the same page and navigates both directions', (
    tester,
  ) async {
    final reader = _Reader();
    var failSecondPage = true;
    reader.transactions = (page, size) async {
      if (page == 2 && failSecondPage) {
        failSecondPage = false;
        throw const ApiException(ApiError.network);
      }
      return (
        page: page,
        pageSize: size,
        totalCount: size + 1,
        items: [
          (
            id: 'row-$page',
            kind: page == 1
                ? WalletTransactionKind.reward
                : WalletTransactionKind.hold,
            coins: page == 1 ? 100 : -10000,
            status: page == 1 ? 'Posted' : 'Pending',
            rewardType: page == 1 ? WalletRewardType.welcome : null,
            recordedAt: DateTime.utc(2026, 11, 26),
          ),
        ],
      );
    };
    await tester.pumpWidget(
      MaterialApp(home: WalletHomeScreen(reader: reader)),
    );
    await tester.pumpAndSettle();
    await tapLabel(tester, 'Transaction History');
    expect(find.text('Welcome reward'), findsOneWidget);
    expect(find.text('+100 Coins'), findsOneWidget);
    expect(find.text('Posted'), findsOneWidget);
    await tapLabel(tester, 'Next page');
    expect(find.text('Could not load transaction history'), findsOneWidget);
    await tapLabel(tester, 'Retry');
    expect(find.text('Page 2'), findsOneWidget);
    expect(find.text('−10,000 Coins'), findsOneWidget);
    expect(find.text('Pending'), findsOneWidget);
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Next page'))
          .onPressed,
      isNull,
    );
    await tapLabel(tester, 'Previous page');
    expect(reader.pages, [1, 2, 2, 1]);
  });

  testWidgets('live offers show backend details with redemption unavailable', (
    tester,
  ) async {
    final reader = _Reader();
    final result = Completer<List<LiveVoucherOffer>>();
    reader.offers = () => result.future;
    await tester.pumpWidget(
      MaterialApp(home: WalletHomeScreen(reader: reader)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Voucher Offers'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    result.complete([
      (
        id: 'offer-id',
        code: 'SAMPLE-OFFER',
        cost: 8000,
        referenceValueLkr: 50,
        validUntil: DateTime.utc(2027),
        availableStock: 2,
        isEligible: false,
      ),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('8,000 Coins'), findsOneWidget);
    expect(find.text('Available stock · 2'), findsOneWidget);
    expect(find.text('Not eligible'), findsOneWidget);
    await tapLabel(tester, 'SAMPLE-OFFER');
    expect(find.text('Reference value · LKR 50.00'), findsOneWidget);
    expect(find.text('Voucher redemption unavailable'), findsOneWidget);
    expect(find.text('Review redemption'), findsNothing);
    expect(find.text('DEMO · Sample data'), findsNothing);
  });

  testWidgets(
    'Authenticated Wallet keeps balance semantics and reads reward filters and offers',
    (tester) async {
      final wallet = _RoutedWallet()
        ..respond = (request) {
          switch (request.uri.path) {
            case '$_walletPath/me/transactions':
              expect(request.uri.queryParameters, {
                'page': '1',
                'pageSize': '20',
                'kind': 'Reward',
              });
              return _json(200, {
                'page': 1,
                'pageSize': 20,
                'totalCount': 0,
                'items': [],
              });
            case '$_walletPath/vouchers/offers':
              return _json(200, [_liveOffer]);
            case '$_walletPath/vouchers/offers/$_offerId':
              return _json(200, _liveOffer);
            default:
              fail('Unexpected Wallet read');
          }
        };
      await wallet.open(tester);
      expect(find.text('10,100'), findsOneWidget);
      expect(find.text('Reserved Coins · 10,000'), findsOneWidget);
      expect(find.text('Posted balance · 20,100 Coins'), findsOneWidget);
      expect(find.text('Lifetime-earned Coins · 25,000'), findsOneWidget);
      await tapLabel(tester, 'Reward History');
      expect(find.text('No rewards on this page'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tapLabel(tester, 'Voucher Offers');
      await tapLabel(tester, 'ACADEMIC-SAMPLE');
      expect(find.text('Voucher redemption unavailable'), findsOneWidget);
      expect(find.text('Review redemption'), findsNothing);
      expect(
        wallet.requests.map((request) => request.method),
        everyElement(ApiMethod.get),
      );
    },
  );

  testWidgets(
    'My Vouchers reads server requests and opens verified status details',
    (tester) async {
      final wallet = _RoutedWallet()
        ..respond = (request) {
          if (request.uri.path == _requestListPath) {
            if (request.uri.queryParameters['issuedOnly'] == 'true') {
              return _json(200, {
                'ownerUserId': 'owner',
                'page': 1,
                'pageSize': 50,
                'totalCount': 0,
                'items': <Object?>[],
              });
            }
            return _json(200, {
              'ownerUserId': 'owner',
              'page': 1,
              'pageSize': 50,
              'totalCount': 1,
              'items': [
                {
                  'requestId': _requestId,
                  'costCoins': 10000,
                  'status': 1,
                  'requestedAtUtc': _date,
                },
              ],
            });
          }
          expect(request.uri.path, _requestPath);
          return _json(200, _ownedRequest(1));
        };
      await wallet.open(tester);
      await tapLabel(tester, 'My Vouchers');
      expect(find.text('Pending review'), findsOneWidget);
      expect(wallet.requests.map((request) => request.uri.path), [
        '$_walletPath/me',
        _requestListPath,
      ]);
      await tapLabel(tester, 'Pending review');
      expect(find.text('Pending Admin review'), findsOneWidget);
      expect(find.text('Request ID: $_requestId'), findsOneWidget);
      expect(find.text('10,000 Coins'), findsOneWidget);
      expect(find.textContaining('Requested '), findsOneWidget);
      expect(find.text('Review cancellation'), findsNothing);
      expect(find.text('Check voucher issuance'), findsNothing);
      expect(wallet.requests.map((request) => request.uri.path), [
        '$_walletPath/me',
        _requestListPath,
        _requestPath,
      ]);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tapLabel(tester, 'Issued & used');
      expect(wallet.requests.last.uri.path, _requestListPath);
      expect(wallet.requests.last.uri.queryParameters['issuedOnly'], 'true');
      expect(find.text('No vouchers in this list'), findsOneWidget);
      await tapLabel(tester, 'All requests');
      expect(wallet.requests.last.uri.queryParameters['issuedOnly'], 'false');
      await tapLabel(tester, 'Find voucher request');
      await tester.enterText(find.byType(TextFormField), '../not-an-id');
      await tapLabel(tester, 'Find request');
      expect(find.text('Enter a valid request ID.'), findsOneWidget);
      expect(wallet.requests, hasLength(5));
      await tester.enterText(
        find.byType(TextFormField),
        '  ${_requestId.toUpperCase()}  ',
      );
      await tapLabel(tester, 'Find request');
      expect(find.text('Pending Admin review'), findsOneWidget);
      expect(find.text('Request ID: $_requestId'), findsOneWidget);
      expect(find.text('10,000 Coins'), findsOneWidget);
      expect(find.textContaining('Requested '), findsOneWidget);
      expect(find.text('Review cancellation'), findsNothing);
      expect(find.text('Check voucher issuance'), findsNothing);
      expect(wallet.requests.map((request) => request.uri.path), [
        '$_walletPath/me',
        _requestListPath,
        _requestPath,
        _requestListPath,
        _requestListPath,
        _requestPath,
      ]);
    },
  );

  for (final (status, title) in [
    (2, 'Approved'),
    (3, 'Rejected'),
    (4, 'Cancelled'),
  ]) {
    testWidgets('Known request keeps the server $title status', (tester) async {
      final wallet = _RoutedWallet()
        ..respond = (request) {
          expect(request.uri.path, _requestPath);
          return _json(200, _ownedRequest(status));
        };
      await wallet.open(tester);
      await _lookup(tester);
      expect(find.text(title), findsOneWidget);
      expect(find.textContaining('Decision '), findsOneWidget);
      expect(
        find.text('Check voucher issuance'),
        status == 2 ? findsOneWidget : findsNothing,
      );
      expect(find.byType(QrImageView), findsNothing);
      expect(find.text('Review cancellation'), findsNothing);
    });
  }

  for (final (status, title) in [
    (401, 'Session expired'),
    (403, 'Wallet access denied'),
    (404, 'Voucher request unavailable'),
  ]) {
    testWidgets('Voucher lookup HTTP $status hides the unverified ID', (
      tester,
    ) async {
      final wallet = _RoutedWallet()
        ..respond = (request) {
          expect(request.uri.path, _requestPath);
          return TransportResponse(status, []);
        };
      await wallet.open(tester);
      await _lookup(tester);
      expect(find.text(title), findsOneWidget);
      expect(find.textContaining(_requestId), findsNothing);
      expect(find.text('Retry'), findsNothing);
      expect(find.text('Review cancellation'), findsNothing);
    });
  }

  testWidgets(
    'Voucher unavailable, timeout and network errors retry only the same GET',
    (tester) async {
      final timeout = Completer<TransportResponse>();
      var reads = 0;
      final wallet = _RoutedWallet()
        ..respond = (request) {
          expect(request.uri.path, _requestPath);
          return switch (++reads) {
            1 => const TransportResponse(503, []),
            2 => timeout.future,
            3 => throw const TransportFailure(),
            _ => _json(200, _ownedRequest(1)),
          };
        };
      await wallet.open(tester);
      await _lookup(tester);
      expect(find.text('Wallet service unavailable'), findsOneWidget);
      expect(find.textContaining(_requestId), findsNothing);
      await tester.tap(find.text('Retry'));
      await tester.pump();
      expect(find.bySemanticsLabel('Loading voucher request'), findsOneWidget);
      await tester.pump(const Duration(seconds: 16));
      await tester.pumpAndSettle();
      expect(find.text('The request timed out. Try again.'), findsOneWidget);
      timeout.complete(_json(200, _ownedRequest(2)));
      await tester.pumpAndSettle();
      expect(find.text('Approved'), findsNothing);
      await tapLabel(tester, 'Retry');
      expect(find.text('Check your connection and try again.'), findsOneWidget);
      await tapLabel(tester, 'Retry');
      expect(find.text('Pending Admin review'), findsOneWidget);
      expect(
        wallet.requests
            .skip(1)
            .map((request) => (request.method, request.uri.path)),
        List.filled(4, (ApiMethod.get, _requestPath)),
      );
    },
  );

  testWidgets(
    'Issued details show code and QR, then hide both for used status',
    (tester) async {
      var issuanceReads = 0;
      final wallet = _RoutedWallet()
        ..respond = (request) => switch (request.uri.path) {
          _requestPath => _json(200, _ownedRequest(2)),
          '$_requestPath/issued-voucher' => _json(
            200,
            ++issuanceReads == 1
                ? _issuedVoucher
                : {..._issuedVoucher, 'status': 4, 'usedAtUtc': _date},
          ),
          _ => fail('Unexpected Wallet read'),
        };
      await wallet.open(tester);
      await _lookup(tester);
      expect(find.byType(QrImageView), findsNothing);
      await tapLabel(tester, 'Check voucher issuance');
      expect(find.text('Voucher issued'), findsOneWidget);
      expect(find.text('Voucher code: SYNTHETIC-CODE'), findsOneWidget);
      expect(find.byType(QrImageView), findsOneWidget);
      expect(find.text('Protected voucher image unavailable'), findsOneWidget);
      expect(find.textContaining('protected-image'), findsNothing);
      await tapLabel(tester, 'Refresh issuance');
      expect(find.text('Voucher used'), findsOneWidget);
      expect(find.byType(QrImageView), findsNothing);
      expect(find.textContaining('SYNTHETIC-CODE'), findsNothing);
      expect(wallet.requests.map((request) => request.uri.path), [
        '$_walletPath/me',
        _requestPath,
        '$_requestPath/issued-voucher',
        '$_requestPath/issued-voucher',
      ]);
    },
  );

  testWidgets(
    'Approved request with missing issuance keeps voucher credentials hidden',
    (tester) async {
      final wallet = _RoutedWallet()
        ..respond = (request) => switch (request.uri.path) {
          _requestPath => _json(200, _ownedRequest(2)),
          '$_requestPath/issued-voucher' => const TransportResponse(404, []),
          _ => fail('Unexpected Wallet read'),
        };
      await wallet.open(tester);
      await _lookup(tester);
      await tapLabel(tester, 'Check voucher issuance');
      expect(find.text('Voucher issuance unavailable'), findsOneWidget);
      expect(find.text('Awaiting issuance'), findsNothing);
      expect(find.byType(QrImageView), findsNothing);
      expect(find.textContaining('Voucher code'), findsNothing);
      expect(wallet.requests, hasLength(3));
    },
  );

  testWidgets(
    'Switching accounts clears private voucher views and ignores late issuance',
    (tester) async {
      var issuedReads = 0;
      final lateIssuance = Completer<TransportResponse>();
      final wallet = _RoutedWallet()
        ..respond = (request) => switch (request.uri.path) {
          _requestPath => _json(200, _ownedRequest(2)),
          '$_requestPath/issued-voucher' =>
            ++issuedReads == 1
                ? _json(200, _issuedVoucher)
                : lateIssuance.future,
          _ => fail('Unexpected Wallet read'),
        };
      await wallet.open(tester);
      await _lookup(tester);
      await tapLabel(tester, 'Check voucher issuance');
      expect(find.byType(QrImageView), findsOneWidget);
      final refresh = find.text('Refresh issuance');
      await tester.ensureVisible(refresh);
      await tester.pumpAndSettle();
      await tester.tap(refresh);
      await tester.pump();
      expect(find.bySemanticsLabel('Loading voucher issuance'), findsOneWidget);
      await wallet.signIn('replacement');
      lateIssuance.complete(_json(200, _issuedVoucher));
      await tester.pumpAndSettle();
      for (var i = 0; i < 3; i++) {
        expect(find.text('Wallet session changed'), findsOneWidget);
        expect(find.byType(QrImageView), findsNothing);
        expect(find.textContaining('SYNTHETIC-CODE'), findsNothing);
        expect(find.textContaining(_requestId), findsNothing);
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
      await tapLabel(tester, 'Find voucher request');
      expect(find.textContaining(_requestId), findsNothing);
      expect(
        wallet.requests.where(
          (r) => r.uri.path.startsWith('$_walletPath/vouchers'),
        ),
        hasLength(3),
      );
      expect(
        wallet.requests
            .where(
              (r) => r.headers['Authorization'] == 'Bearer replacement-token',
            )
            .map((r) => r.uri.path),
        ['$_walletPath/me'],
      );
    },
  );

  testWidgets('balance loads, retries after failure, and shows empty state', (
    tester,
  ) async {
    final firstRead = Completer<WalletBalance?>();
    var reads = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: walletPreview(
          () => reads++ == 0 ? firstRead.future : Future.value(null),
        ),
      ),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    firstRead.completeError(StateError('fixture read failed'));
    await tester.pumpAndSettle();
    expect(find.text('Could not load Coins balance'), findsOneWidget);
    await tapLabel(tester, 'Retry');
    expect(reads, 2);
    expect(find.text('No sample balance'), findsOneWidget);
  });

  testWidgets(
    'demo wallet shows distinct balances and signed transaction details',
    (tester) async {
      await tester.pumpWidget(const MaterialApp(home: WalletHomeScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Wallet balance unavailable'), findsOneWidget);
      await tapLabel(tester, 'Open Wallet DEMO');
      expect(find.text('DEMO · Sample data'), findsOneWidget);
      expect(find.text('10,500'), findsOneWidget);
      expect(find.text('Reserved Coins · 10,000'), findsOneWidget);
      expect(find.text('Posted balance · 20,500 Coins'), findsOneWidget);
      await tapLabel(tester, 'Transaction History');
      expect(find.text('+200 Coins'), findsOneWidget);
      await tapLabel(tester, 'DEMO · Voucher redemption');
      expect(find.text('−10,000 Coins'), findsOneWidget);
      expect(find.text('Posted debit'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Transaction History'), findsOneWidget);
    },
  );

  for (final spendable in [10099, 10100]) {
    testWidgets('sample offer checks eligibility at $spendable Coins', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: walletPreview(
            () async => (spendable: spendable, reserved: 0, posted: spendable),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tapLabel(tester, 'Voucher Offers');
      await tapLabel(tester, 'LKR 100 sample voucher');
      if (spendable < 10100) {
        expect(find.text('Insufficient Coins'), findsOneWidget);
        expect(find.text('Review redemption'), findsNothing);
      } else {
        await tapLabel(tester, 'Review redemption');
        expect(find.text('DEMO · Confirm redemption preview'), findsOneWidget);
        await tapLabel(tester, 'Close preview');
        expect(find.text('Eligible in this preview'), findsOneWidget);
      }
    });
  }

  testWidgets(
    'voucher status previews gate the issued shell and retry keeps the demo error',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(home: walletPreview(() async => demoBalance)),
      );
      await tester.pumpAndSettle();
      await tapLabel(tester, 'My Vouchers');
      for (final status in RedemptionStatus.values) {
        await tapLabel(tester, status.label);
        expect(find.text('DEMO · Sample data'), findsOneWidget);
        expect(find.text(status.description), findsOneWidget);
        expect(
          find.text('QR preview placeholder'),
          status == RedemptionStatus.issued ? findsOneWidget : findsNothing,
        );
        if (status == RedemptionStatus.issuanceError) {
          await tapLabel(tester, 'Retry');
          expect(find.text(status.description), findsOneWidget);
        }
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
    },
  );
}

const _walletPath = '/api/mobile/coins-wallet';
const _requestId = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee';
const _offerId = '22222222-2222-3333-4444-555555555555';
const _requestPath = '$_walletPath/vouchers/requests/$_requestId';
const _requestListPath = '$_walletPath/vouchers/requests';
const _date = '2026-11-21T09:00:00Z';
const _liveOffer = {
  'offerId': _offerId,
  'offerCode': 'ACADEMIC-SAMPLE',
  'costCoins': 10000,
  'referenceValueLkr': 100,
  'validUntilUtc': '2027-06-01T09:00:00Z',
  'availableStock': 2,
  'isEligible': true,
};
const _issuedVoucher = {
  'requestId': _requestId,
  'status': 3,
  'referenceValueLkr': 100,
  'voucherCode': 'SYNTHETIC-CODE',
  'qrPayload': 'synthetic-qr',
  'sampleImageReference': 'https://example.invalid/protected-image',
  'issuedAtUtc': _date,
  'expiresAtUtc': '2027-06-01T09:00:00Z',
  'usedAtUtc': null,
};

Map<String, Object?> _ownedRequest(int status) => {
  'requestId': _requestId,
  'offerId': _offerId,
  'ownerUserId': 'owner',
  'ownerName': 'Synthetic owner',
  'costCoins': 10000,
  'status': status,
  'requestedAtUtc': _date,
  'decidedAtUtc': status == 1 ? null : _date,
  'decisionReason': status == 3 ? 'Synthetic review reason' : null,
};

TransportResponse _json(int status, Object body) =>
    TransportResponse(status, utf8.encode(jsonEncode(body)));

Future<void> _lookup(WidgetTester tester) async {
  await tapLabel(tester, 'Find voucher request');
  await tester.enterText(find.byType(TextFormField), _requestId);
  await tapLabel(tester, 'Find request');
}

class _RoutedWallet {
  final session = SessionController(MemoryCredentialStore());
  final requests = <TransportRequest>[];
  late FutureOr<TransportResponse> Function(TransportRequest) respond;

  Future<void> signIn(String id) => session.authenticate(
    SessionCredential(user: UserRef(id), accessToken: '$id-token'),
  );

  Future<void> open(WidgetTester tester) async {
    addTearDown(session.dispose);
    await signIn('owner');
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
            expect(request.body, isNull);
            expect(
              request.headers['Authorization'],
              'Bearer ${session.accessToken}',
            );
            if (request.uri.path == '$_walletPath/me') {
              return _json(200, {
                'postedCoins': 20100,
                'reservedCoins': 10000,
                'spendableCoins': 10100,
                'lifetimeEarnedCoins': 25000,
              });
            }
            return respond(request);
          }),
        ),
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) =>
                  router.destination(context, AppRoutes.wallet),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }
}

class _RedemptionRepository implements VoucherRedemptionRepository {
  int creates = 0;
  bool approved = false;
  bool issued = false;
  String? cancelReason;
  bool missingOnNextRead = false;

  @override
  VoucherRedemptionIntent prepareCreate(String offerId) => _Intent(offerId);

  @override
  Future<VoucherRedemptionRequest> create(
    VoucherRedemptionIntent intent,
  ) async {
    creates++;
    throw const ApiException(ApiError.timeout);
  }

  @override
  Future<VoucherRedemptionRequest> readRequest(String requestId) async {
    if (missingOnNextRead) {
      missingOnNextRead = false;
      throw const ApiException(ApiError.notFound);
    }
    return (
      requestId: requestId,
      offerId: 'test-offer',
      ownerUserId: 'test-user',
      ownerName: 'Test User',
      costCoins: 10000,
      status: approved
          ? VoucherRequestStatus.approved
          : cancelReason == null
          ? VoucherRequestStatus.pending
          : VoucherRequestStatus.cancelled,
      requestedAtUtc: DateTime.utc(2026),
      decidedAtUtc: null,
      decisionReason: cancelReason,
    );
  }

  @override
  Future<VoucherRedemptionRequestPage> listRequests({
    int page = 1,
    int pageSize = 20,
    bool issuedOnly = false,
  }) async => (
    page: page,
    pageSize: pageSize,
    totalCount: 0,
    items: const <VoucherRedemptionRequestSummary>[],
  );

  @override
  Future<VoucherRedemptionRequest> cancel(String requestId, String reason) {
    cancelReason = reason;
    return readRequest(requestId);
  }

  @override
  Future<IssuedVoucher> readIssuedVoucher(String requestId) async =>
      _TestVoucher(requestId, issued);
}

class _Intent implements VoucherRedemptionIntent {
  const _Intent(this.offerId);

  @override
  final String offerId;

  @override
  String get requestId => 'test-request';
}

class _TestVoucher implements IssuedVoucher {
  const _TestVoucher(this.requestId, this.issued);

  @override
  final String requestId;
  final bool issued;

  @override
  VoucherIssuanceStatus get status =>
      issued ? VoucherIssuanceStatus.issued : VoucherIssuanceStatus.unissued;

  @override
  num get referenceValueLkr => 100;

  @override
  DateTime? get expiresAtUtc => null;

  @override
  DateTime? get issuedAtUtc => null;

  @override
  DateTime? get usedAtUtc => null;

  @override
  String? get voucherCode => issued ? 'TEST-ONLY' : null;

  @override
  String? get qrPayload => issued ? 'synthetic-test-payload' : null;
}
