import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_royal_gold.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:wayhunter_mobile/app/bootstrap/foundation_services.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/network/api_dto.dart';
import 'package:wayhunter_mobile/core/theme/wayhunter_tokens.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_controls.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_page.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_states.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_surface.dart';
import 'package:wayhunter_mobile/shared/presentation/person2_content.dart';

import '../domain/repositories/wallet_reader.dart';
import '../domain/wallet_preview.dart';
import '../domain/voucher_redemption.dart';
import '../domain/repositories/voucher_redemption_repository.dart';

part 'wallet_redemption_screens.dart';

class WalletHomeScreen extends StatelessWidget {
  const WalletHomeScreen({
    super.key,
    this.embedded = false,
    this.reader,
    this.redemption,
    this.allowRedemptionMutations = false,
  });

  final WalletReader? reader;
  final VoucherRedemptionRepository? redemption;
  final bool allowRedemptionMutations;

  final bool embedded;

  @override
  Widget build(BuildContext context) => _WalletHome(
    demo: false,
    reader: reader,
    redemption: redemption,
    allowRedemptionMutations: allowRedemptionMutations,
    embedded: embedded,
    readBalance: () async => null,
  );
}

/// An independent preview with no live service or mutation capability.
@visibleForTesting
Widget walletPreview(Future<WalletBalance?> Function() readBalance) {
  if (!kDebugMode) return const WalletHomeScreen();
  return _WalletHome(demo: true, readBalance: readBalance);
}

class _WalletHome extends StatefulWidget {
  const _WalletHome({
    required this.demo,
    required this.readBalance,
    this.reader,
    this.redemption,
    this.allowRedemptionMutations = false,
    this.embedded = false,
  });

  final bool demo;
  final Future<WalletBalance?> Function() readBalance;
  final WalletReader? reader;
  final VoucherRedemptionRepository? redemption;
  final bool allowRedemptionMutations;
  final bool embedded;

  @override
  State<_WalletHome> createState() => _WalletHomeState();
}

class _WalletHomeState extends State<_WalletHome> {
  late Future<WalletBalance?> _balance = widget.readBalance();

  void _retry() {
    final balance = widget.readBalance();
    setState(() {
      _balance = balance;
    });
  }

  @override
  Widget build(BuildContext context) => _WalletPage(
    title: 'Wallet',
    demo: widget.demo,
    embedded: widget.embedded,
    children: [
      const _PremiumWalletReveal(order: 0, child: _PremiumWalletHeader()),
      if (widget.reader case final reader?)
        _WalletRead<LiveWalletBalance?>(
          key: ValueKey((reader, _balance)),
          label: 'Coins balance',
          read: reader.readBalance,
          content: (balance) => balance == null
              ? const WayhunterEmptyView(title: 'No Coins wallet found')
              : _BalanceCard(
                  spendable: balance.spendable,
                  reserved: balance.reserved,
                  posted: balance.posted,
                  lifetimeEarned: balance.lifetimeEarned,
                ),
        )
      else
        FutureBuilder<WalletBalance?>(
          future: _balance,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const WayhunterLoadingView(label: 'Loading Coins balance');
            }
            if (snapshot.hasError) {
              return WayhunterErrorView(
                title: 'Could not load Coins balance',
                onRetry: _retry,
              );
            }
            final balance = snapshot.data;
            if (balance == null) {
              return widget.demo
                  ? const WayhunterEmptyView(title: 'No sample balance')
                  : const WayhunterUnavailableView(
                      title: 'Wallet balance unavailable',
                    );
            }
            return _BalanceCard(
              spendable: balance.spendable,
              reserved: balance.reserved,
              posted: balance.posted,
            );
          },
        ),
      _PremiumWalletRedeemButton(
        label: 'Redeem Rewards',
        onPressed: () async {
          await _open(
            context,
            _RedeemMethodScreen(
              reader: widget.reader,
              redemption: widget.allowRedemptionMutations
                  ? widget.redemption
                  : null,
              demo: widget.demo,
              balance: _balance,
            ),
          );
          if (mounted && widget.allowRedemptionMutations) _retry();
        },
      ),
      const SizedBox(height: 5),
      const Text(
        'Quick Actions',
        style: TextStyle(
          color: Color(0xFF102343),
          fontSize: 20,
          fontWeight: FontWeight.w800,
        ),
      ),
      _PremiumWalletActionGrid(
        children: [
          _PremiumWalletAction(
            title: 'Transaction History',
            icon: Icons.receipt_long_outlined,
            onTap: () => _open(
              context,
              widget.reader != null
                  ? _LiveHistory(reader: widget.reader!)
                  : _History(demo: widget.demo),
            ),
          ),
          if (widget.reader case final reader?)
            _PremiumWalletAction(
              title: 'Reward History',
              icon: Icons.stars_outlined,
              onTap: () => _open(
                context,
                _LiveHistory(reader: reader, rewardsOnly: true),
              ),
            ),
          _PremiumWalletAction(
            title: 'Voucher Offers',
            icon: Icons.local_offer_outlined,
            onTap: () async {
              await _open(
                context,
                widget.reader != null
                    ? _LiveOffers(
                        reader: widget.reader!,
                        redemption: widget.allowRedemptionMutations
                            ? widget.redemption
                            : null,
                      )
                    : _Offers(demo: widget.demo, balance: _balance),
              );
              if (mounted && widget.allowRedemptionMutations) _retry();
            },
          ),
          _PremiumWalletAction(
            title: 'My Vouchers',
            icon: Icons.card_giftcard_outlined,
            onTap: () => _open(
              context,
              _MyVouchers(demo: widget.demo, redemption: widget.redemption),
            ),
          ),
        ],
      ),
      if (widget.redemption case final redemption?)
        _WalletLink(
          title: 'Find voucher request',
          icon: Icons.search,
          onTap: () => _open(context, _VoucherLookup(repository: redemption)),
        ),
      if (!widget.demo &&
          kDebugMode &&
          const bool.fromEnvironment('WAYHUNTER_SHOW_WALLET_DEMO'))
        WayhunterButton.secondary(
          label: 'Open Wallet DEMO',
          onPressed: () =>
              _open(context, walletPreview(() async => demoBalance)),
        ),
    ],
  );
}

class _WalletRead<T> extends StatefulWidget {
  const _WalletRead({
    super.key,
    required this.label,
    required this.read,
    required this.content,
    this.initialData,
    this.refreshLabel,
    this.notFoundTitle,
    this.notFoundMessage,
  });

  final String label;
  final Future<T> Function() read;
  final Widget Function(T) content;
  final T? initialData;
  final String? refreshLabel;
  final String? notFoundTitle;
  final String? notFoundMessage;

  @override
  State<_WalletRead<T>> createState() => _WalletReadState<T>();
}

class _WalletReadState<T> extends State<_WalletRead<T>> {
  late Future<AsyncSnapshot<T>> _result = _load(initial: widget.initialData);
  bool _loading = false;

  Future<AsyncSnapshot<T>> _load({T? initial}) async {
    _loading = true;
    try {
      return AsyncSnapshot.withData(
        ConnectionState.done,
        initial ?? await widget.read(),
      );
    } catch (error, stack) {
      return AsyncSnapshot.withError(ConnectionState.done, error, stack);
    } finally {
      _loading = false;
    }
  }

  void _retry() {
    if (!mounted || _loading) return;
    final result = _load();
    setState(() {
      _result = result;
    });
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<AsyncSnapshot<T>>(
    key: ObjectKey(_result),
    future: _result,
    builder: (context, response) {
      final snapshot = response.data;
      if (snapshot == null) {
        return WayhunterLoadingView(label: 'Loading ${widget.label}');
      }
      if (snapshot.hasError) {
        return switch (snapshot.error) {
          ApiException(kind: ApiError.unauthorized) =>
            const WayhunterUnavailableView(
              title: 'Session expired',
              message: 'Sign in again to access your Wallet.',
            ),
          ApiException(kind: ApiError.forbidden) =>
            const WayhunterUnavailableView(title: 'Wallet access denied'),
          ApiException(kind: ApiError.notFound) => WayhunterUnavailableView(
            title: widget.notFoundTitle ?? '${widget.label} unavailable',
            message: widget.notFoundMessage,
          ),
          ApiException(kind: ApiError.unavailable) ||
          ApiException(statusCode: 503) => WayhunterUnavailableView(
            title: 'Wallet service unavailable',
            action: WayhunterButton.secondary(
              label: 'Retry',
              onPressed: _retry,
            ),
          ),
          final error => WayhunterErrorView(
            title: 'Could not load ${widget.label}',
            message: switch (error) {
              ApiException(kind: ApiError.network) =>
                'Check your connection and try again.',
              ApiException(kind: ApiError.timeout) =>
                'The request timed out. Try again.',
              ApiException(kind: ApiError.invalidResponse) =>
                'The Wallet service returned unexpected data.',
              _ => null,
            },
            onRetry: _retry,
          ),
        };
      }
      final content = widget.content(snapshot.data as T);
      final refresh = widget.refreshLabel;
      if (refresh == null) return content;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: WayhunterLayout.small,
        children: [
          content,
          WayhunterButton.secondary(label: refresh, onPressed: _retry),
        ],
      );
    },
  );
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({
    required this.spendable,
    required this.reserved,
    required this.posted,
    this.lifetimeEarned,
  });

  final int spendable;
  final int reserved;
  final int posted;
  final int? lifetimeEarned;

  Widget _metric(String label, int amount) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: Color(0xFFD5E8FF),
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            formatCoins(amount),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 19,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final animate = _walletAnimationsEnabled(context);

    return _PremiumWalletReveal(
      order: 1,
      child: RoyalGoldEffect(
        mode: RoyalGoldMode.frame,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: ImperialDesign.cardRadius,
            boxShadow: const [
              BoxShadow(
                color: Color(0x3506469C),
                blurRadius: 22,
                offset: Offset(0, 9),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: ImperialDesign.cardRadius,
            child: Stack(
              children: [
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Color(0xFF081B40),
                          Color(0xFF06469C),
                          Color(0xFF146BC0),
                        ],
                      ),
                      borderRadius: ImperialDesign.cardRadius,
                      border: Border.all(
                        color: ImperialDesign.sapphire,
                        width: 1.3,
                      ),
                    ),
                  ),
                ),
                const Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(painter: _PremiumWalletPattern()),
                  ),
                ),
                const Positioned.fill(
                  child: IgnorePointer(child: _PremiumWalletShine()),
                ),
                Padding(
                  padding: const EdgeInsets.all(19),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(
                            Icons.account_balance_wallet_outlined,
                            color: Color(0xFFFFE5A0),
                            size: 19,
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'WAYHUNTER REWARDS',
                              style: TextStyle(
                                color: Color(0xFFFFE5A0),
                                letterSpacing: 1.6,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 22),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Spendable Coins',
                                  style: TextStyle(
                                    color: Color(0xFFD5E8FF),
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Semantics(
                                  label: '${formatCoins(spendable)} Coins',
                                  excludeSemantics: true,
                                  child: TweenAnimationBuilder<int>(
                                    tween: IntTween(
                                      begin: animate ? 0 : spendable,
                                      end: spendable,
                                    ),
                                    duration: animate
                                        ? const Duration(milliseconds: 950)
                                        : Duration.zero,
                                    curve: Curves.easeOutCubic,
                                    builder: (context, value, child) {
                                      return FittedBox(
                                        fit: BoxFit.scaleDown,
                                        alignment: Alignment.centerLeft,
                                        child: Text(
                                          formatCoins(value),
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 44,
                                            fontWeight: FontWeight.w900,
                                            height: 1.1,
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                                const SizedBox(height: 4),
                                const Text(
                                  'AVAILABLE BALANCE',
                                  style: TextStyle(
                                    color: Color(0xFFFFE5A0),
                                    fontSize: 10,
                                    letterSpacing: 1,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          const _PremiumWalletCoin(),
                        ],
                      ),
                      const SizedBox(height: 22),
                      const Divider(color: Color(0x66FFE5A0), height: 1),
                      const SizedBox(height: 16),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _metric('Reserved', reserved),
                          const SizedBox(width: 8),
                          _metric('Posted balance', posted),
                          if (lifetimeEarned case final earned?) ...[
                            const SizedBox(width: 8),
                            _metric('Total earned', earned),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _History extends StatelessWidget {
  const _History({required this.demo});

  final bool demo;

  @override
  Widget build(BuildContext context) => _WalletPage(
    title: 'Transaction History',
    demo: demo,
    children: [
      if (!demo)
        const WayhunterUnavailableView(
          title: 'Transaction history unavailable',
        ),
      if (demo)
        for (final transaction in demoTransactions)
          _WalletLink(
            title: 'DEMO · ${transaction.title}',
            icon: transaction.coins > 0
                ? Icons.add_circle_outline
                : Icons.remove_circle_outline,
            subtitle: _TransactionAmount(coins: transaction.coins),
            onTap: () => _open(
              context,
              _WalletPage(
                title: 'Transaction details',
                demo: true,
                children: [
                  WayhunterHeader(
                    title: transaction.title,
                    subtitle: transaction.status,
                  ),
                  _TransactionAmount(coins: transaction.coins),
                ],
              ),
            ),
          ),
    ],
  );
}

class _LiveHistory extends StatefulWidget {
  const _LiveHistory({required this.reader, this.rewardsOnly = false});

  final WalletReader reader;
  final bool rewardsOnly;

  @override
  State<_LiveHistory> createState() => _LiveHistoryState();
}

class _LiveHistoryState extends State<_LiveHistory> {
  int _page = 1;
  int _pageSize = 20;
  int _revision = 0;

  void _goTo(int page, int pageSize) {
    setState(() {
      _page = page;
      _pageSize = pageSize;
    });
  }

  void _refresh() {
    setState(() => _revision++);
  }

  String get _title =>
      widget.rewardsOnly ? 'Reward History' : 'Transaction History';

  String _kind(LiveWalletTransaction entry) {
    return switch (entry.kind) {
      WalletTransactionKind.reward => entry.rewardType?.label ?? 'Reward',
      WalletTransactionKind.hold => 'Hold',
      WalletTransactionKind.debit => 'Debit',
      WalletTransactionKind.release => 'Release',
      WalletTransactionKind.correction => 'Correction',
    };
  }

  String _date(BuildContext context, DateTime value) {
    final localizations = MaterialLocalizations.of(context);
    final date = value.toLocal();

    return '${localizations.formatMediumDate(date)} '
        '${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(date), alwaysUse24HourFormat: MediaQuery.of(context).alwaysUse24HourFormat)}';
  }

  IconData _transactionIcon(LiveWalletTransaction entry) {
    return switch (entry.kind) {
      WalletTransactionKind.reward => Icons.card_giftcard_rounded,
      WalletTransactionKind.hold => Icons.lock_outline_rounded,
      WalletTransactionKind.debit => Icons.south_west_rounded,
      WalletTransactionKind.release => Icons.lock_open_rounded,
      WalletTransactionKind.correction => Icons.sync_rounded,
    };
  }

  Widget _header() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RoyalGoldEffect(
          mode: RoyalGoldMode.logo,
          child: SizedBox(
            height: 110,
            child: Center(
              child: Image.asset(
                'assets/images/branding/wayhunter_logo.png',
                width: 230,
                height: 100,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.high,
                semanticLabel: 'Official WAYHUNTER logo',
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          _title,
          style: const TextStyle(
            color: ImperialDesign.navy,
            fontSize: 27,
            fontWeight: FontWeight.w900,
            letterSpacing: -0.7,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          widget.rewardsOnly
              ? 'Explore your earned adventure rewards.'
              : 'Track your coins and adventure rewards.',
          style: const TextStyle(
            color: Color(0xFF526B88),
            fontSize: 13,
            height: 1.5,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 7),
      ],
    );
  }

  Widget _summary(WalletTransactionPage result) {
    final received = result.items.fold<int>(
      0,
      (sum, entry) => sum + (entry.coins > 0 ? entry.coins : 0),
    );

    final debited = result.items.fold<int>(
      0,
      (sum, entry) => sum + (entry.coins < 0 ? entry.coins.abs() : 0),
    );

    final animate = ImperialDesign.motionEnabled(context);

    return RoyalGoldEffect(
      mode: RoyalGoldMode.frame,
      child: Container(
        decoration: const BoxDecoration(
          borderRadius: ImperialDesign.cardRadius,
          boxShadow: [
            BoxShadow(
              color: Color(0x3506469C),
              blurRadius: 20,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: ImperialDesign.cardRadius,
          child: Stack(
            children: [
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: ImperialDesign.cardRadius,
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color(0xFF071B46),
                        Color(0xFF06469C),
                        Color(0xFF146BC0),
                      ],
                    ),
                    border: Border.all(
                      color: ImperialDesign.sapphire,
                      width: 1.3,
                    ),
                  ),
                ),
              ),
              const Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(painter: _PremiumWalletPattern()),
                ),
              ),
              const Positioned.fill(
                child: IgnorePointer(child: _PremiumWalletShine()),
              ),
              Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Row(
                      children: [
                        Icon(
                          Icons.account_balance_wallet_outlined,
                          color: ImperialDesign.lightGold,
                          size: 20,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'TRANSACTION SUMMARY',
                            style: TextStyle(
                              color: ImperialDesign.lightGold,
                              fontSize: 11,
                              letterSpacing: 1.6,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Positive coin entries',
                                style: TextStyle(
                                  color: Color(0xFFD5E8FF),
                                  fontSize: 12,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Semantics(
                                label: '${formatCoins(received)} Coins',
                                excludeSemantics: true,
                                child: TweenAnimationBuilder<int>(
                                  tween: IntTween(
                                    begin: animate ? 0 : received,
                                    end: received,
                                  ),
                                  duration: animate
                                      ? const Duration(milliseconds: 900)
                                      : Duration.zero,
                                  curve: Curves.easeOutCubic,
                                  builder: (context, amount, child) {
                                    return FittedBox(
                                      alignment: Alignment.centerLeft,
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        '+${formatCoins(amount)}',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 42,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                              const Text(
                                'COINS',
                                style: TextStyle(
                                  color: ImperialDesign.lightGold,
                                  fontSize: 12,
                                  letterSpacing: 1.8,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        const _PremiumWalletCoin(),
                      ],
                    ),
                    const SizedBox(height: 18),
                    const Divider(color: Color(0x66FFE5A0), height: 1),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: _summaryMetric(
                            'Transactions',
                            '${result.items.length}',
                            Icons.receipt_long_outlined,
                          ),
                        ),
                        Container(width: 1, height: 42, color: Colors.white24),
                        const SizedBox(width: 13),
                        Expanded(
                          child: _summaryMetric(
                            'Negative coins',
                            formatCoins(debited),
                            Icons.south_west_rounded,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Summary of this page only',
                      style: TextStyle(
                        color: Color(0xFFD5E8FF),
                        fontSize: 10,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _summaryMetric(String label, String value, IconData icon) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 15, color: ImperialDesign.lightGold),
            const SizedBox(width: 5),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(color: Color(0xFFD5E8FF), fontSize: 11),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
      ],
    );
  }

  Widget _status(String status) {
    final normalized = status.trim().toLowerCase();

    final color = switch (normalized) {
      'posted' || 'completed' || 'approved' => const Color(0xFF18764B),
      'pending' || 'held' => const Color(0xFF996B12),
      'failed' || 'rejected' || 'cancelled' => const Color(0xFFB42318),
      _ => ImperialDesign.blue,
    };

    final icon = switch (normalized) {
      'posted' ||
      'completed' ||
      'approved' => Icons.check_circle_outline_rounded,
      'pending' || 'held' => Icons.schedule_rounded,
      'failed' || 'rejected' || 'cancelled' => Icons.error_outline_rounded,
      _ => Icons.info_outline_rounded,
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 13),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              status,
              style: TextStyle(
                color: color,
                fontSize: 10,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _amount(int amount) {
    final color = amount > 0
        ? const Color(0xFF18764B)
        : amount < 0
        ? const Color(0xFFB42318)
        : ImperialDesign.navy;

    final sign = amount > 0
        ? '+'
        : amount < 0
        ? '\u2212'
        : '';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.23)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$sign${formatCoins(amount.abs())}',
            style: TextStyle(
              color: color,
              fontSize: 18,
              fontWeight: FontWeight.w900,
            ),
          ),
          Text(
            'Coins',
            style: TextStyle(
              color: color,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  void _openDetails(LiveWalletTransaction entry) {
    final amount = entry.coins;
    final positive = amount > 0;
    final sign = positive
        ? '+'
        : amount < 0
        ? '\u2212'
        : '';
    final animate = ImperialDesign.motionEnabled(context);
    final recorded = entry.recordedAt.toLocal();
    final localizations = MaterialLocalizations.of(context);

    final dateText = localizations.formatFullDate(recorded);
    final timeText = localizations.formatTimeOfDay(
      TimeOfDay.fromDateTime(recorded),
      alwaysUse24HourFormat: MediaQuery.of(context).alwaysUse24HourFormat,
    );

    Widget detailRow(IconData icon, String label, String value) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: const Color(0xFFFFF5D8),
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: const Color(0xFFE4C675)),
              ),
              child: Icon(icon, color: const Color(0xFFAA7918), size: 22),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF64748B),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    value,
                    style: const TextStyle(
                      color: ImperialDesign.navy,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final receipt = RoyalGoldEffect(
      mode: RoyalGoldMode.frame,
      child: Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF041B32), Color(0xFF083F83), Color(0xFF1767AF)],
          ),
          borderRadius: BorderRadius.circular(25),
          border: Border.all(color: const Color(0xFFE8C76D), width: 1.3),
          boxShadow: const [
            BoxShadow(
              color: Color(0x26052F65),
              blurRadius: 22,
              offset: Offset(0, 9),
            ),
          ],
        ),
        child: Column(
          children: [
            const Text(
              'WAYHUNTER REWARDS',
              style: TextStyle(
                color: Color(0xFFFFDB83),
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 2,
              ),
            ),
            const SizedBox(height: 20),
            TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0.65, end: 1),
              duration: animate
                  ? const Duration(milliseconds: 850)
                  : Duration.zero,
              curve: Curves.easeOutBack,
              builder: (context, scale, child) {
                return Transform.scale(scale: scale, child: child);
              },
              child: Container(
                width: 94,
                height: 94,
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFFFFF4BA),
                      Color(0xFFE4B643),
                      Color(0xFFA87312),
                    ],
                  ),
                  border: Border.all(color: const Color(0xFFFFE69C), width: 2),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x55FFD45B),
                      blurRadius: 26,
                      spreadRadius: 3,
                    ),
                  ],
                ),
                child: Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFFAE7E20),
                      width: 2,
                    ),
                  ),
                  child: const Center(
                    child: Text(
                      'W',
                      style: TextStyle(
                        color: Color(0xFF80530D),
                        fontSize: 43,
                        fontWeight: FontWeight.w900,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              positive
                  ? 'COINS CREDITED'
                  : amount < 0
                  ? 'COINS DEBITED'
                  : 'COIN TRANSACTION',
              style: const TextStyle(
                color: Color(0xFFFFD77B),
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.7,
              ),
            ),
            const SizedBox(height: 7),
            TweenAnimationBuilder<int>(
              tween: IntTween(
                begin: animate ? 0 : amount.abs(),
                end: amount.abs(),
              ),
              duration: animate
                  ? const Duration(milliseconds: 950)
                  : Duration.zero,
              curve: Curves.easeOutCubic,
              builder: (context, value, child) {
                return FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '$sign${formatCoins(value)}',
                    style: TextStyle(
                      color: amount < 0
                          ? const Color(0xFFFFB4B4)
                          : Colors.white,
                      fontSize: 48,
                      fontWeight: FontWeight.w900,
                      height: 1.1,
                    ),
                  ),
                );
              },
            ),
            const Text(
              'Coins',
              style: TextStyle(
                color: Color(0xFFD9EBFF),
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 17),
            Text(
              _kind(entry),
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 19,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(30),
              ),
              child: _status(entry.status),
            ),
          ],
        ),
      ),
    );

    _open(
      context,
      _WalletPage(
        title: 'Transaction details',
        demo: false,
        showHeader: false,
        children: [
          RoyalGoldEffect(
            mode: RoyalGoldMode.logo,
            child: SizedBox(
              height: 90,
              child: Image.asset(
                'assets/images/branding/wayhunter_logo.png',
                fit: BoxFit.contain,
                filterQuality: FilterQuality.high,
              ),
            ),
          ),
          const WayhunterHeader(
            title: 'Transaction Details',
            subtitle: 'Your recorded coin activity',
          ),
          const SizedBox(height: 12),
          TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: 1),
            duration: animate
                ? const Duration(milliseconds: 450)
                : Duration.zero,
            curve: Curves.easeOutCubic,
            child: receipt,
            builder: (context, value, child) {
              return Opacity(
                opacity: value,
                child: Transform.translate(
                  offset: Offset(0, 18 * (1 - value)),
                  child: child,
                ),
              );
            },
          ),
          const SizedBox(height: 18),
          RoyalGoldEffect(
            mode: RoyalGoldMode.frame,
            child: Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: const Color(0xFFE4C675)),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x1406469C),
                    blurRadius: 15,
                    offset: Offset(0, 5),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Transaction Information',
                    style: TextStyle(
                      color: ImperialDesign.navy,
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 8),
                  detailRow(
                    Icons.receipt_long_rounded,
                    'Transaction type',
                    _kind(entry),
                  ),
                  const Divider(color: Color(0xFFE4EDF7), height: 1),
                  detailRow(
                    Icons.calendar_today_rounded,
                    'Recorded date',
                    dateText,
                  ),
                  const Divider(color: Color(0xFFE4EDF7), height: 1),
                  detailRow(
                    Icons.access_time_rounded,
                    'Recorded time',
                    timeText,
                  ),
                  const Divider(color: Color(0xFFE4EDF7), height: 1),
                  detailRow(
                    Icons.account_balance_wallet_outlined,
                    'Coin amount',
                    '$sign${formatCoins(amount.abs())} Coins',
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          Builder(
            builder: (pageContext) {
              return SizedBox(
                width: double.infinity,
                height: 52,
                child: _WalletAnimatedSurface(
                  child: ElevatedButton.icon(
                    onPressed: () => Navigator.of(pageContext).pop(),
                    icon: const Icon(Icons.arrow_back_rounded),
                    label: const Text(
                      'Back to Transactions',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF083F83),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: const BorderSide(color: Color(0xFFE5C268)),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _liveTransaction(LiveWalletTransaction entry, int index) {
    final animate = ImperialDesign.motionEnabled(context);

    final card = RoyalGoldEffect(
      mode: RoyalGoldMode.frame,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          borderRadius: ImperialDesign.cardRadius,
          boxShadow: [
            BoxShadow(
              color: Color(0x1806469C),
              blurRadius: 14,
              offset: Offset(0, 5),
            ),
          ],
        ),
        child: Material(
          color: Colors.white,
          surfaceTintColor: Colors.transparent,
          shape: const RoundedRectangleBorder(
            borderRadius: ImperialDesign.cardRadius,
            side: BorderSide(color: ImperialDesign.sapphire, width: 1.1),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _openDetails(entry),
            child: Padding(
              padding: const EdgeInsets.all(13),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 43,
                        height: 43,
                        decoration: BoxDecoration(
                          color: const Color(0xFFEAF3FF),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFCCE3FA)),
                        ),
                        child: Icon(
                          _transactionIcon(entry),
                          color: ImperialDesign.blue,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _kind(entry),
                              style: const TextStyle(
                                color: ImperialDesign.navy,
                                fontSize: 14,
                                height: 1.25,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 7),
                            _status(entry.status),
                          ],
                        ),
                      ),
                      const SizedBox(width: 7),
                      Flexible(flex: 0, child: _amount(entry.coins)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Divider(color: Color(0xFFE1EDF8), height: 1),
                  const SizedBox(height: 9),
                  Row(
                    children: [
                      const Icon(
                        Icons.calendar_today_outlined,
                        color: Color(0xFF64748B),
                        size: 14,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _date(context, entry.recordedAt),
                          style: const TextStyle(
                            color: Color(0xFF526B88),
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: ImperialDesign.blue,
                        size: 19,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    return Padding(
      key: ValueKey((entry.id, entry.kind)),
      padding: const EdgeInsets.only(bottom: 11),
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: 1),
        duration: animate
            ? Duration(milliseconds: 320 + (index > 6 ? 6 : index) * 55)
            : Duration.zero,
        curve: Curves.easeOutCubic,
        child: _WalletAnimatedSurface(radius: 20, child: card),
        builder: (context, value, child) {
          return Opacity(
            opacity: value,
            child: Transform.translate(
              offset: Offset(0, 15 * (1 - value)),
              child: child,
            ),
          );
        },
      ),
    );
  }

  Widget _pageButton({
    required String label,
    required IconData icon,
    required VoidCallback? onPressed,
    bool reverse = false,
  }) {
    final enabled = onPressed != null;

    final button = OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: ImperialDesign.blue,
        disabledForegroundColor: const Color(0xFF94A3B8),
        backgroundColor: Colors.white,
        minimumSize: const Size(0, 46),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 9),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
        side: BorderSide(
          color: enabled ? ImperialDesign.sapphire : const Color(0xFFC6D9ED),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (!reverse) Icon(icon, size: 17),
          if (!reverse) const SizedBox(width: 3),
          Flexible(
            child: Text(
              label,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
          if (reverse) const SizedBox(width: 3),
          if (reverse) Icon(icon, size: 17),
        ],
      ),
    );

    return enabled
        ? RoyalGoldEffect(mode: RoyalGoldMode.button, radius: 13, child: button)
        : button;
  }

  Widget _pagination(WalletTransactionPage result) {
    final canPrevious = result.page > 1;

    final canNext = result.page * result.pageSize < result.totalCount;

    final pages = result.pageSize > 0
        ? (result.totalCount / result.pageSize).ceil()
        : 1;

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _pageButton(
                label: 'Previous',
                icon: Icons.chevron_left_rounded,
                onPressed: canPrevious
                    ? () => _goTo(result.page - 1, result.pageSize)
                    : null,
              ),
            ),
            const SizedBox(width: 9),
            Container(
              constraints: const BoxConstraints(minWidth: 45, minHeight: 46),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [ImperialDesign.blue, ImperialDesign.deepBlue],
                ),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: ImperialDesign.sapphire, width: 1.3),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x3006469C),
                    blurRadius: 9,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: Text(
                '${result.page}',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                  fontSize: 18,
                ),
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: _pageButton(
                label: 'Next',
                icon: Icons.chevron_right_rounded,
                reverse: true,
                onPressed: canNext
                    ? () => _goTo(result.page + 1, result.pageSize)
                    : null,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          'Page ${result.page} of ${pages < 1 ? 1 : pages}'
          ' \u2022 ${result.totalCount} records',
          style: const TextStyle(
            color: Color(0xFF64748B),
            fontSize: 11,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  Widget _content(WalletTransactionPage result) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _summary(result),
        const SizedBox(height: 22),
        Row(
          children: [
            Container(
              width: 5,
              height: 24,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(5),
                gradient: const LinearGradient(
                  colors: [ImperialDesign.gold, ImperialDesign.lightGold],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                widget.rewardsOnly ? 'Recent rewards' : 'Recent transactions',
                style: const TextStyle(
                  color: ImperialDesign.navy,
                  fontSize: 19,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Refresh history',
              onPressed: _refresh,
              icon: const Icon(
                Icons.refresh_rounded,
                color: ImperialDesign.blue,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (result.items.isEmpty)
          WayhunterEmptyView(
            title: widget.rewardsOnly
                ? 'No rewards on this page'
                : 'No transactions on this page',
          ),
        for (final (index, entry) in result.items.indexed)
          _liveTransaction(entry, index),
        const SizedBox(height: 12),
        _pagination(result),
        const SizedBox(height: 20),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return _WalletPage(
      title: _title,
      demo: false,
      showHeader: false,
      children: [
        _header(),
        _WalletRead<WalletTransactionPage>(
          key: ValueKey((_page, _revision)),
          label: widget.rewardsOnly ? 'reward history' : 'transaction history',
          read: () => widget.reader.readTransactions(
            page: _page,
            pageSize: _pageSize,
            rewardsOnly: widget.rewardsOnly,
          ),
          content: _content,
        ),
      ],
    );
  }
}

class _TransactionAmount extends StatelessWidget {
  const _TransactionAmount({required this.coins});

  final int coins;

  @override
  Widget build(BuildContext context) {
    final positive = coins > 0;
    return Text(
      '${positive
          ? '+'
          : coins < 0
          ? '−'
          : ''}${formatCoins(coins.abs())} Coins',
      style: Theme.of(context).textTheme.titleMedium?.copyWith(
        color: positive
            ? Theme.of(context).colorScheme.primary
            : Theme.of(context).colorScheme.error,
      ),
    );
  }
}

class _Offers extends StatelessWidget {
  const _Offers({required this.demo, required this.balance});

  final bool demo;
  final Future<WalletBalance?> balance;

  @override
  Widget build(BuildContext context) => _WalletPage(
    title: 'Voucher Offers',
    demo: demo,
    children: [
      if (!demo)
        const WayhunterUnavailableView(title: 'Voucher offers unavailable'),
      if (demo)
        for (final offer in demoOffers)
          _WalletLink(
            title: offer.title,
            icon: Icons.local_offer_outlined,
            subtitle: Text('${formatCoins(offer.cost)} Coins'),
            onTap: () =>
                _open(context, _OfferDetails(offer: offer, balance: balance)),
          ),
    ],
  );
}

class _LiveOffers extends StatelessWidget {
  const _LiveOffers({
    required this.reader,
    this.redemption,
    this.eligibleOnly = false,
  });

  final WalletReader reader;
  final VoucherRedemptionRepository? redemption;
  final bool eligibleOnly;

  bool _eligible(LiveVoucherOffer offer, int spendable) {
    return offer.isEligible &&
        offer.availableStock > 0 &&
        offer.cost > 0 &&
        offer.cost <= spendable &&
        offer.validUntil.isAfter(DateTime.now());
  }

  String _offerStock(LiveVoucherOffer offer) => offer.availableStock == 0
      ? 'Out of stock'
      : 'Available stock: ${offer.availableStock}';

  @override
  Widget build(BuildContext context) {
    return _WalletPage(
      title: 'Voucher Offers',
      demo: false,
      showHeader: false,
      children: [
        const _RedemptionBrand(),
        const _VoucherEntrance(
          child: Text(
            'Voucher Offers',
            style: TextStyle(
              color: ImperialDesign.navy,
              fontSize: 29,
              fontWeight: FontWeight.w900,
              letterSpacing: -.7,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          eligibleOnly
              ? 'Choose a voucher that matches your available coins.'
              : 'Discover your available voucher rewards.',
          style: const TextStyle(
            color: Color(0xFF526B88),
            fontSize: 13,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 14),
        _WalletRead<LiveWalletBalance?>(
          label: 'Available coins',
          read: reader.readBalance,
          content: (balance) {
            if (balance == null) {
              return const WayhunterUnavailableView(
                title: 'Wallet balance unavailable',
              );
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _VoucherEntrance(
                  child: _VoucherPremiumPanel(
                    dark: true,
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'AVAILABLE COINS',
                                style: TextStyle(
                                  color: Color(0xFFEBC76D),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.2,
                                ),
                              ),
                              const SizedBox(height: 9),
                              _VoucherCount(value: balance.spendable),
                              const SizedBox(height: 6),
                              const Text(
                                'WAYHUNTER REWARDS',
                                style: TextStyle(
                                  color: Color(0xFFD5E8FF),
                                  fontSize: 10,
                                  letterSpacing: 1,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const _PremiumWalletCoin(),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                Text(
                  eligibleOnly ? 'Eligible vouchers' : 'Available offers',
                  style: const TextStyle(
                    color: ImperialDesign.navy,
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 12),
                _WalletRead<List<LiveVoucherOffer>>(
                  label: 'voucher offers',
                  read: reader.readOffers,
                  content: (offers) {
                    final visible = eligibleOnly
                        ? offers
                              .where(
                                (offer) => _eligible(offer, balance.spendable),
                              )
                              .toList()
                        : offers;

                    if (visible.isEmpty) {
                      return WayhunterEmptyView(
                        title: eligibleOnly
                            ? 'No eligible vouchers'
                            : 'No voucher offers',
                        message: eligibleOnly
                            ? 'Earn more coins to unlock available rewards.'
                            : 'Available offers will appear here.',
                      );
                    }

                    return Column(
                      children: [
                        for (final offer in visible)
                          _voucherCard(context, offer, balance.spendable),
                      ],
                    );
                  },
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _voucherCard(
    BuildContext context,
    LiveVoucherOffer offer,
    int spendable,
  ) {
    final eligible = _eligible(offer, spendable);

    return Padding(
      key: ValueKey(offer.id),
      padding: const EdgeInsets.only(bottom: 15),
      child: _VoucherEntrance(
        child: _WalletAnimatedSurface(
          shine: false,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(22),
              onTap: () => _open(
                context,
                _WalletPage(
                  title: 'Offer details',
                  demo: false,
                  showHeader: false,
                  children: [
                    const _RedemptionBrand(),
                    const Text(
                      'Voucher Details',
                      style: TextStyle(
                        color: ImperialDesign.navy,
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _WalletRead<LiveVoucherOffer>(
                      label: 'voucher offer',
                      read: () => reader.readOffer(offer.id),
                      content: (detail) => _details(context, detail),
                    ),
                  ],
                ),
              ),
              child: _VoucherPremiumPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const _VoucherTicketIcon(),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            offer.code,
                            style: const TextStyle(
                              color: ImperialDesign.navy,
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        _VoucherEligibility(eligible: eligible),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'LKR ${offer.referenceValueLkr.toStringAsFixed(2)}',
                      style: const TextStyle(
                        color: ImperialDesign.navy,
                        fontSize: 30,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -.8,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Voucher reference value',
                      style: TextStyle(color: Color(0xFF64748B), fontSize: 12),
                    ),
                    const SizedBox(height: 16),
                    const _VoucherTicketDivider(),
                    const SizedBox(height: 16),
                    Text(
                      '${formatCoins(offer.cost)} Coins',
                      style: const TextStyle(
                        color: ImperialDesign.blue,
                        fontSize: 23,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _offerStock(offer),
                      style: const TextStyle(
                        color: Color(0xFF526B88),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 15),
                    Container(
                      padding: const EdgeInsets.all(13),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF081B40), Color(0xFF06469C)],
                        ),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'View voucher',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          SizedBox(width: 8),
                          Icon(
                            Icons.arrow_forward_rounded,
                            color: Color(0xFFEBC76D),
                            size: 19,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _details(BuildContext context, LiveVoucherOffer offer) {
    final localizations = MaterialLocalizations.of(context);
    final expiry = offer.validUntil.toLocal();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _VoucherEntrance(
          child: _VoucherPremiumPanel(
            dark: true,
            child: Column(
              children: [
                const _VoucherTicketIcon(),
                const SizedBox(height: 14),
                Text(
                  offer.code,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFFEBC76D),
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 13),
                Text(
                  'LKR ${offer.referenceValueLkr.toStringAsFixed(2)}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 34,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  '${formatCoins(offer.cost)} Coins',
                  style: const TextStyle(
                    color: Color(0xFFF2CE75),
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 16),
                const Divider(color: Color(0xFF7395C0)),
                Text(
                  _offerStock(offer),
                  style: const TextStyle(color: Colors.white),
                ),
                const SizedBox(height: 8),
                Text(
                  'Valid until: '
                  '${localizations.formatMediumDate(expiry)} '
                  '${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(expiry))}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFFD5E8FF),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 17),
        _WalletRead<LiveWalletBalance?>(
          label: 'Redemption eligibility',
          read: reader.readBalance,
          content: (balance) {
            if (balance == null) {
              return const WayhunterUnavailableView(
                title: 'Wallet balance unavailable',
              );
            }

            final eligible = _eligible(offer, balance.spendable);
            final repository = redemption;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _VoucherEntrance(
                  child: _VoucherPremiumPanel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Redemption Summary',
                                style: TextStyle(
                                  color: ImperialDesign.navy,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            _VoucherEligibility(eligible: eligible),
                          ],
                        ),
                        const SizedBox(height: 17),
                        _summaryRow(
                          'Available coins',
                          formatCoins(balance.spendable),
                        ),
                        _summaryRow('Voucher cost', formatCoins(offer.cost)),
                        const Divider(color: Color(0xFFDCE7F4), height: 25),
                        if (eligible)
                          _summaryRow(
                            'Remaining spendable coins',
                            formatCoins(balance.spendable - offer.cost),
                          ),
                        const SizedBox(height: 12),
                        const Text(
                          'Submitting a request reserves coins while '
                          'awaiting Admin review. Final status and '
                          'balance are determined by the server.',
                          style: TextStyle(
                            color: Color(0xFF526B88),
                            fontSize: 12,
                            height: 1.55,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                if (!eligible)
                  const WayhunterUnavailableView(
                    title: 'You are not eligible for this voucher',
                  )
                else if (repository == null)
                  const WayhunterUnavailableView(
                    title: 'Voucher redemption unavailable',
                  )
                else
                  _VoucherEntrance(
                    child: _WalletAnimatedSurface(
                      shine: false,
                      child: _LiveRedemptionForm(
                        offer: offer,
                        reader: reader,
                        repository: repository,
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _summaryRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: Color(0xFF526B88), fontSize: 13),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            value,
            style: const TextStyle(
              color: ImperialDesign.navy,
              fontSize: 16,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}

class _VoucherPremiumPanel extends StatelessWidget {
  const _VoucherPremiumPanel({required this.child, this.dark = false});

  final Widget child;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: dark ? null : Colors.white,
        gradient: dark
            ? const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF081B40), Color(0xFF06469C)],
              )
            : null,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFD5B15A), width: 1.4),
        boxShadow: const [
          BoxShadow(
            color: Color(0x22C59B31),
            blurRadius: 18,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _VoucherEntrance extends StatelessWidget {
  const _VoucherEntrance({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!_walletAnimationsEnabled(context) ||
        !ImperialDesign.motionEnabled(context)) {
      return child;
    }

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
      child: child,
      builder: (context, value, child) {
        return Opacity(
          opacity: value,
          child: Transform.scale(scale: .96 + .04 * value, child: child),
        );
      },
    );
  }
}

class _VoucherCount extends StatelessWidget {
  const _VoucherCount({required this.value});

  final int value;

  @override
  Widget build(BuildContext context) {
    final animate =
        _walletAnimationsEnabled(context) &&
        ImperialDesign.motionEnabled(context);

    return TweenAnimationBuilder<int>(
      tween: IntTween(begin: animate ? 0 : value, end: value),
      duration: animate ? const Duration(milliseconds: 950) : Duration.zero,
      curve: Curves.easeOutCubic,
      builder: (context, count, child) {
        return Text(
          formatCoins(count),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 34,
            fontWeight: FontWeight.w900,
            letterSpacing: -.8,
          ),
        );
      },
    );
  }
}

class _VoucherTicketIcon extends StatelessWidget {
  const _VoucherTicketIcon();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 53,
      height: 53,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFFFE9AC), Color(0xFFD3A43D)],
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [BoxShadow(color: Color(0x33D4AF37), blurRadius: 12)],
      ),
      child: const Icon(
        Icons.confirmation_number_outlined,
        color: Color(0xFF795615),
        size: 29,
      ),
    );
  }
}

class _VoucherEligibility extends StatelessWidget {
  const _VoucherEligibility({required this.eligible});

  final bool eligible;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: eligible ? const Color(0xFFE4F6EA) : const Color(0xFFFDE9E7),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        eligible ? 'Eligible' : 'Not eligible',
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: eligible ? const Color(0xFF18764B) : const Color(0xFFB42318),
        ),
      ),
    );
  }
}

class _VoucherTicketDivider extends StatelessWidget {
  const _VoucherTicketDivider();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final count = (constraints.maxWidth / 11).floor().clamp(1, 80).toInt();

        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(
            count,
            (_) => const SizedBox(
              width: 5,
              height: 1.5,
              child: ColoredBox(color: Color(0xFFD6B66B)),
            ),
          ),
        );
      },
    );
  }
}

class _OfferDetails extends StatelessWidget {
  const _OfferDetails({required this.offer, required this.balance});

  final VoucherOffer offer;
  final Future<WalletBalance?> balance;

  @override
  Widget build(BuildContext context) => _WalletPage(
    title: 'Offer details',
    demo: true,
    children: [
      WayhunterHeader(title: offer.title),
      Text('Redemption cost · ${formatCoins(offer.cost)} Coins'),
      Text('Minimum spendable balance · ${formatCoins(offer.minimum)} Coins'),
      FutureBuilder<WalletBalance?>(
        future: balance,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const WayhunterLoadingView(
              label: 'Checking demo eligibility',
            );
          }
          final spendable = snapshot.data?.spendable;
          if (spendable == null) return const Text('Eligibility unavailable');
          if (spendable < offer.minimum) {
            return const Text('Insufficient Coins');
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Eligible in this preview'),
              WayhunterButton.primary(
                label: 'Review redemption',
                onPressed: () => showWayhunterConfirmation(
                  context,
                  title: 'DEMO · Confirm redemption preview',
                  message:
                      'A real request would reserve ${formatCoins(offer.cost)} Coins while awaiting Admin review. This preview sends no request.',
                  confirmLabel: 'Close preview',
                ),
              ),
            ],
          );
        },
      ),
    ],
  );
}

class _MyVouchers extends StatefulWidget {
  const _MyVouchers({required this.demo, this.redemption});

  final bool demo;
  final VoucherRedemptionRepository? redemption;

  @override
  State<_MyVouchers> createState() => _MyVouchersState();
}

class _MyVouchersState extends State<_MyVouchers> {
  bool _issuedOnly = false;
  int _revision = 0;

  void _refresh() {
    if (mounted) {
      setState(() => _revision++);
    }
  }

  void _selectFilter(bool value) {
    if (_issuedOnly == value) return;

    setState(() {
      _issuedOnly = value;
    });
  }

  Widget _header() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RoyalGoldEffect(
          mode: RoyalGoldMode.logo,
          child: SizedBox(
            height: 108,
            child: Center(
              child: Image.asset(
                'assets/images/branding/wayhunter_logo.png',
                width: 230,
                height: 100,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.high,
                semanticLabel: 'Official WAYHUNTER logo',
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'My Vouchers',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: ImperialDesign.navy,
            fontSize: 30,
            fontWeight: FontWeight.w900,
            letterSpacing: -0.8,
          ),
        ),
        const SizedBox(height: 10),
        Center(
          child: Container(
            height: 3,
            width: 48,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              gradient: const LinearGradient(
                colors: [
                  ImperialDesign.gold,
                  ImperialDesign.lightGold,
                  ImperialDesign.gold,
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'Your rewards. Your redemption journey.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Color(0xFF526B88), fontSize: 13, height: 1.5),
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _filterTab({required String label, required bool value}) {
    final selected = _issuedOnly == value;
    final animate = ImperialDesign.motionEnabled(context);

    return Expanded(
      child: Semantics(
        selected: selected,
        button: true,
        child: AnimatedContainer(
          duration: animate ? const Duration(milliseconds: 260) : Duration.zero,
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            color: selected ? ImperialDesign.deepBlue : Colors.transparent,
            gradient: selected
                ? const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xFF1266BD),
                      Color(0xFF06469C),
                      Color(0xFF081B40),
                    ],
                  )
                : null,
            border: Border.all(
              color: selected ? ImperialDesign.sapphire : Colors.transparent,
              width: 1.2,
            ),
            boxShadow: selected
                ? const [
                    BoxShadow(
                      color: Color(0x3506469C),
                      blurRadius: 9,
                      offset: Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(24),
            child: InkWell(
              borderRadius: BorderRadius.circular(24),
              onTap: () => _selectFilter(value),
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                padding: const EdgeInsets.symmetric(
                  horizontal: 7,
                  vertical: 10,
                ),
                alignment: Alignment.center,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (selected) ...[
                      const Icon(
                        Icons.check_rounded,
                        color: ImperialDesign.lightGold,
                        size: 17,
                      ),
                      const SizedBox(width: 5),
                    ],
                    Flexible(
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: selected ? Colors.white : ImperialDesign.navy,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _filters() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: ImperialDesign.sapphire, width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1806469C),
            blurRadius: 13,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        children: [
          _filterTab(label: 'All requests', value: false),
          const SizedBox(width: 4),
          _filterTab(label: 'Issued & used', value: true),
        ],
      ),
    );
  }

  Widget _enter(Widget child, {int index = 0}) {
    final animate = ImperialDesign.motionEnabled(context);

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: animate
          ? Duration(milliseconds: 380 + (index > 6 ? 6 : index) * 50)
          : Duration.zero,
      curve: Curves.easeOutCubic,
      child: child,
      builder: (context, value, child) {
        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, 15 * (1 - value)),
            child: child,
          ),
        );
      },
    );
  }

  Widget _emptyState() {
    return _enter(
      RoyalGoldEffect(
        mode: RoyalGoldMode.frame,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 30),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: ImperialDesign.cardRadius,
            border: Border.all(color: ImperialDesign.sapphire, width: 1.2),
            boxShadow: const [
              BoxShadow(
                color: Color(0x2406469C),
                blurRadius: 21,
                offset: Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            children: [
              SizedBox(
                width: 130,
                height: 120,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Positioned(
                      bottom: 10,
                      child: Container(
                        width: 100,
                        height: 24,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(50),
                          gradient: const RadialGradient(
                            colors: [Color(0x55438CD5), Colors.transparent],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 2,
                      right: 20,
                      child: Icon(
                        Icons.auto_awesome_rounded,
                        color: ImperialDesign.gold,
                        size: 21,
                      ),
                    ),
                    Positioned(
                      top: 24,
                      left: 5,
                      child: Icon(
                        Icons.auto_awesome_rounded,
                        color: ImperialDesign.lightGold,
                        size: 17,
                      ),
                    ),
                    RoyalGoldEffect(
                      mode: RoyalGoldMode.logo,
                      child: Container(
                        width: 83,
                        height: 83,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Colors.white, Color(0xFFDCEEFF)],
                          ),
                          borderRadius: BorderRadius.circular(25),
                          border: Border.all(
                            color: ImperialDesign.sapphire.withValues(
                              alpha: 0.4,
                            ),
                          ),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x2506469C),
                              blurRadius: 15,
                              offset: Offset(0, 7),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.inbox_outlined,
                          size: 47,
                          color: ImperialDesign.blue,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Text(
                _issuedOnly
                    ? 'No issued vouchers yet'
                    : 'No vouchers in this list',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: ImperialDesign.navy,
                  fontSize: 21,
                  fontWeight: FontWeight.w900,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                _issuedOnly
                    ? 'Your issued and used vouchers '
                          'will appear here.'
                    : 'Your server-recorded voucher '
                          'activity appears here.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xFF526B88),
                  fontSize: 13,
                  height: 1.7,
                ),
              ),
              const SizedBox(height: 23),
              Container(
                width: 65,
                height: 2,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  gradient: const LinearGradient(
                    colors: [
                      Colors.transparent,
                      ImperialDesign.gold,
                      ImperialDesign.lightGold,
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _statusLabel(VoucherRequestStatus status) {
    return switch (status) {
      VoucherRequestStatus.pending => 'Pending review',
      VoucherRequestStatus.approved => 'Approved',
      VoucherRequestStatus.rejected => 'Rejected',
      VoucherRequestStatus.cancelled => 'Cancelled',
    };
  }

  Color _statusColor(VoucherRequestStatus status) {
    return switch (status) {
      VoucherRequestStatus.pending => const Color(0xFF996B12),
      VoucherRequestStatus.approved => const Color(0xFF18764B),
      VoucherRequestStatus.rejected => const Color(0xFFB42318),
      VoucherRequestStatus.cancelled => const Color(0xFF64748B),
    };
  }

  IconData _statusIcon(VoucherRequestStatus status) {
    return switch (status) {
      VoucherRequestStatus.pending => Icons.schedule_rounded,
      VoucherRequestStatus.approved => Icons.check_circle_outline_rounded,
      VoucherRequestStatus.rejected => Icons.error_outline_rounded,
      VoucherRequestStatus.cancelled => Icons.cancel_outlined,
    };
  }

  Widget _statusBadge(VoucherRequestStatus status) {
    final color = _statusColor(status);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: color.withValues(alpha: 0.18)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(_statusIcon(status), color: color, size: 15),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              _statusLabel(status),
              style: TextStyle(
                color: color,
                fontSize: 11,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _requestDate(DateTime value) {
    final date = value.toLocal();
    final localization = MaterialLocalizations.of(context);

    return '${localization.formatMediumDate(date)}'
        ' \u00b7 '
        '${localization.formatTimeOfDay(TimeOfDay.fromDateTime(date), alwaysUse24HourFormat: MediaQuery.of(context).alwaysUse24HourFormat)}';
  }

  Widget _requestCard({
    required String requestId,
    required VoucherRequestStatus status,
    required int coins,
    required DateTime requestedAt,
    required int index,
    required VoidCallback onTap,
  }) {
    return Padding(
      key: ValueKey(requestId),
      padding: const EdgeInsets.only(bottom: 12),
      child: _enter(
        RoyalGoldEffect(
          mode: RoyalGoldMode.frame,
          child: DecoratedBox(
            decoration: const BoxDecoration(
              borderRadius: ImperialDesign.cardRadius,
              boxShadow: [
                BoxShadow(
                  color: Color(0x1806469C),
                  blurRadius: 16,
                  offset: Offset(0, 6),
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
              child: InkWell(
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 49,
                            height: 49,
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFF3D4),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: ImperialDesign.gold.withValues(
                                  alpha: 0.3,
                                ),
                              ),
                            ),
                            child: const Icon(
                              Icons.confirmation_number_outlined,
                              color: ImperialDesign.darkGold,
                              size: 27,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Voucher Request',
                                  style: TextStyle(
                                    color: ImperialDesign.navy,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                const SizedBox(height: 7),
                                _statusBadge(status),
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.chevron_right_rounded,
                            color: ImperialDesign.blue,
                            size: 22,
                          ),
                        ],
                      ),
                      const SizedBox(height: 15),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEAF3FF),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.monetization_on_outlined,
                              color: ImperialDesign.darkGold,
                              size: 25,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${formatCoins(coins)} Coins',
                                style: const TextStyle(
                                  color: ImperialDesign.blue,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 13),
                      Row(
                        children: [
                          const Icon(
                            Icons.calendar_today_outlined,
                            color: Color(0xFF526B88),
                            size: 15,
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              _requestDate(requestedAt),
                              style: const TextStyle(
                                color: Color(0xFF526B88),
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const Divider(height: 1, color: Color(0xFFE1EDF8)),
                      const SizedBox(height: 10),
                      const Text(
                        'Request ID',
                        style: TextStyle(
                          color: Color(0xFF64748B),
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      SelectableText(
                        requestId,
                        style: const TextStyle(
                          color: Color(0xFF526B88),
                          fontSize: 11,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Text(
                            'View request details',
                            style: TextStyle(
                              color: ImperialDesign.blue,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          SizedBox(width: 5),
                          Icon(
                            Icons.arrow_forward_rounded,
                            color: ImperialDesign.blue,
                            size: 16,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        index: index,
      ),
    );
  }

  Widget _findRequest(VoucherRedemptionRepository repository) {
    return RoyalGoldEffect(
      mode: RoyalGoldMode.frame,
      child: Material(
        color: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: ImperialDesign.cardRadius,
          side: BorderSide(color: ImperialDesign.sapphire, width: 1.2),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _open(context, _VoucherLookup(repository: repository)),
          child: Padding(
            padding: const EdgeInsets.all(15),
            child: Row(
              children: [
                Container(
                  width: 47,
                  height: 47,
                  decoration: BoxDecoration(
                    color: const Color(0xFFEAF3FF),
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(
                      color: ImperialDesign.sapphire.withValues(alpha: 0.25),
                    ),
                  ),
                  child: const Icon(
                    Icons.search_rounded,
                    color: ImperialDesign.blue,
                    size: 28,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Find voucher request',
                        style: TextStyle(
                          color: ImperialDesign.navy,
                          fontSize: 14,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      SizedBox(height: 5),
                      Text(
                        'Track using your request ID',
                        style: TextStyle(
                          color: Color(0xFF64748B),
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: ImperialDesign.blue,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _requestList(VoucherRedemptionRepository repository) {
    return _WalletRead<VoucherRedemptionRequestPage>(
      key: ValueKey((_issuedOnly, _revision)),
      label: 'voucher history',
      read: () =>
          repository.listRequests(pageSize: 50, issuedOnly: _issuedOnly),
      content: (page) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (page.items.isEmpty)
              _emptyState()
            else ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _issuedOnly
                          ? 'Issued & used vouchers'
                          : 'Your voucher requests',
                      style: const TextStyle(
                        color: ImperialDesign.navy,
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  Text(
                    '${page.items.length} shown',
                    style: const TextStyle(
                      color: Color(0xFF526B88),
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              for (final (index, request) in page.items.indexed)
                _requestCard(
                  requestId: request.requestId,
                  status: request.status,
                  coins: request.costCoins,
                  requestedAt: request.requestedAtUtc,
                  index: index,
                  onTap: () async {
                    await _open(
                      context,
                      _VoucherRequestPage(
                        repository: repository,
                        requestId: request.requestId,
                        allowCancellation: false,
                      ),
                    );

                    _refresh();
                  },
                ),
            ],
            const SizedBox(height: 17),
            RoyalGoldButton(label: 'Refresh vouchers', onPressed: _refresh),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final repository = widget.redemption;

    return _WalletPage(
      title: 'My Vouchers',
      demo: widget.demo,
      showHeader: false,
      children: [
        _header(),
        if (!widget.demo)
          if (repository == null)
            const WayhunterUnavailableView(
              title: 'My Vouchers unavailable',
              message:
                  'Voucher history is unavailable '
                  'for this session.',
            )
          else ...[
            _filters(),
            const SizedBox(height: 17),
            _requestList(repository),
            const SizedBox(height: 10),
            _findRequest(repository),
          ],
        if (widget.demo)
          for (final status in RedemptionStatus.values)
            _WalletLink(
              title: status.label,
              icon: Icons.card_giftcard_outlined,
              onTap: () => _open(context, _RedemptionDetails(status: status)),
            ),
        const SizedBox(height: 20),
      ],
    );
  }
}

class _RedemptionDetails extends StatefulWidget {
  const _RedemptionDetails({required this.status});

  final RedemptionStatus status;

  @override
  State<_RedemptionDetails> createState() => _RedemptionDetailsState();
}

class _RedemptionDetailsState extends State<_RedemptionDetails> {
  Future<RedemptionStatus>? _refresh;

  @override
  Widget build(BuildContext context) => _WalletPage(
    title: 'Redemption details',
    demo: true,
    children: [
      const WayhunterHeader(title: 'LKR 100 sample voucher'),
      FutureBuilder<RedemptionStatus>(
        future: _refresh,
        initialData: widget.status,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const WayhunterLoadingView(label: 'Refreshing demo status');
          }
          final status = snapshot.data!;
          if (status == RedemptionStatus.issuanceError) {
            return WayhunterErrorView(
              title: status.label,
              message: status.description,
              onRetry: () {
                final refresh = Future(() => widget.status);
                setState(() {
                  _refresh = refresh;
                });
              },
            );
          }
          return WayhunterSurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  status.label,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                Text(status.description),
                if (status == RedemptionStatus.issued) ...[
                  const SizedBox(height: WayhunterLayout.medium),
                  const ListTile(
                    leading: Icon(Icons.image_outlined),
                    title: Text('Voucher image preview'),
                  ),
                  const ListTile(
                    leading: Icon(Icons.password_outlined),
                    title: Text('Voucher code withheld in preview'),
                  ),
                  const ListTile(
                    leading: Icon(Icons.qr_code),
                    title: Text('QR preview placeholder'),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    ],
  );
}

Future<void> _open(BuildContext context, Widget page) {
  if (ModalRoute.of(context)?.isCurrent == false) return Future.value();
  final session = context
      .getInheritedWidgetOfExactType<FoundationServices>()
      ?.session;
  final openingState = session?.state;
  return Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => session == null
          ? page
          : ListenableBuilder(
              listenable: session,
              builder: (context, _) =>
                  identical(session.state, openingState) &&
                      !session.currentSessionRejected
                  ? page
                  : _WalletPage(
                      title: 'Wallet',
                      demo: false,
                      children: [
                        WayhunterUnavailableView(
                          title: session.currentSessionRejected
                              ? 'Session expired'
                              : 'Wallet session changed',
                        ),
                      ],
                    ),
            ),
    ),
  );
}

class _WalletPage extends StatelessWidget {
  const _WalletPage({
    required this.title,
    required this.demo,
    required this.children,
    this.embedded = false,
    this.showHeader = true,
  });

  final String title;
  final bool demo;
  final List<Widget> children;
  final bool embedded;
  final bool showHeader;

  @override
  Widget build(BuildContext context) {
    final body = Person2Content(
      spacing: WayhunterLayout.medium,
      children: [
        if (showHeader && title != 'Wallet') WayhunterHeader(title: title),
        if (demo)
          const Align(
            alignment: AlignmentDirectional.centerStart,
            child: WayhunterStatusIndicator(
              label: 'DEMO \u00b7 Sample data',
              tone: WayhunterStatusTone.warning,
            ),
          ),
        ...children,
      ],
    );

    if (embedded) return body;

    return WayhunterPageScaffold(appBar: AppBar(), body: body);
  }
}

class _WalletLink extends StatelessWidget {
  const _WalletLink({
    required this.title,
    required this.icon,
    required this.onTap,
    this.subtitle,
  });

  final String title;
  final IconData icon;
  final VoidCallback onTap;
  final Widget? subtitle;

  @override
  Widget build(BuildContext context) => _WalletAnimatedSurface(
    shine: false,
    radius: 18,
    child: RoyalGoldEffect(
      mode: RoyalGoldMode.frame,
      child: WayhunterSurfaceCard(
        padding: EdgeInsets.zero,
        child: ListTile(
          leading: Icon(icon),
          title: Text(title),
          subtitle: subtitle,
          trailing: const Icon(Icons.chevron_right),
          onTap: onTap,
        ),
      ),
    ),
  );
}

bool _walletAnimationsEnabled(BuildContext context) {
  return !const bool.fromEnvironment('WAYHUNTER_STATIC_DECORATIONS') &&
      !(MediaQuery.maybeOf(context)?.disableAnimations ?? false);
}

class _WalletAnimatedSurface extends StatefulWidget {
  const _WalletAnimatedSurface({
    required this.child,
    this.enabled = true,
    this.pressable = true,
    this.shine = false,

    this.radius = 16,
  });

  final Widget child;
  final bool enabled;
  final bool pressable;
  final bool shine;

  final double radius;

  @override
  State<_WalletAnimatedSurface> createState() => _WalletAnimatedSurfaceState();
}

class _WalletAnimatedSurfaceState extends State<_WalletAnimatedSurface> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (mounted && _pressed != value) {
      setState(() => _pressed = value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final animate =
        widget.enabled &&
        _walletAnimationsEnabled(context) &&
        ImperialDesign.motionEnabled(context);

    return Listener(
      onPointerDown: animate && widget.pressable
          ? (_) => _setPressed(true)
          : null,
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: AnimatedScale(
        scale: animate && _pressed && widget.pressable ? 0.97 : 1,
        duration: animate ? const Duration(milliseconds: 140) : Duration.zero,
        curve: Curves.easeOutCubic,
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            widget.child,
            if (animate && widget.shine)
              Positioned.fill(
                child: IgnorePointer(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(widget.radius),
                    child: const _PremiumWalletShine(),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PremiumWalletHeader extends StatelessWidget {
  const _PremiumWalletHeader();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RoyalGoldEffect(
          mode: RoyalGoldMode.logo,
          child: SizedBox(
            width: double.infinity,
            height: 110,
            child: Center(
              child: Image.asset(
                'assets/images/branding/wayhunter_logo.png',
                height: 92,
                width: 210,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.high,
                semanticLabel: 'Official Wayhunter logo',
              ),
            ),
          ),
        ),
        const SizedBox(height: 9),
        const Text(
          'My Wallet',
          style: TextStyle(
            color: Color(0xFF102343),
            fontSize: 28,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Your adventures. Your rewards.',
          style: TextStyle(
            color: Color(0xFF48617E),
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 6),
      ],
    );
  }
}

class _PremiumWalletReveal extends StatelessWidget {
  const _PremiumWalletReveal({required this.order, required this.child});

  final int order;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!_walletAnimationsEnabled(context)) {
      return child;
    }

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: Duration(milliseconds: 420 + order * 110),
      curve: Curves.easeOutCubic,
      child: child,
      builder: (context, value, child) {
        final progress = ((value - order * 0.045) / (1 - order * 0.045))
            .clamp(0.0, 1.0)
            .toDouble();

        return Transform.translate(
          offset: Offset(0, 16 * (1 - progress)),
          child: Opacity(opacity: progress, child: child),
        );
      },
    );
  }
}

class _PremiumWalletPattern extends CustomPainter {
  const _PremiumWalletPattern();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0x20FFE5A0)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    final center = Offset(size.width + 16, -size.height * 0.15);

    for (var i = 0; i < 10; i++) {
      canvas.drawCircle(center, 35 + i * 23.0, paint);
    }

    final dots = Paint()..color = const Color(0x35FFE5A0);

    for (var i = 0; i < 18; i++) {
      final x = size.width * ((i * 37 % 100) / 100);
      final y = size.height * ((i * 53 % 100) / 100);

      canvas.drawCircle(Offset(x, y), i % 3 == 0 ? 1.8 : 0.8, dots);
    }
  }

  @override
  bool shouldRepaint(covariant _PremiumWalletPattern oldDelegate) => false;
}

class _PremiumWalletShine extends StatefulWidget {
  const _PremiumWalletShine();

  @override
  State<_PremiumWalletShine> createState() => _PremiumWalletShineState();
}

class _PremiumWalletShineState extends State<_PremiumWalletShine>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (_walletAnimationsEnabled(context) &&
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
    if (!_walletAnimationsEnabled(context)) {
      return const SizedBox.shrink();
    }

    return RepaintBoundary(
      child: LayoutBuilder(
        builder: (context, constraints) {
          return AnimatedBuilder(
            animation: _controller,
            child: Container(
              width: 80,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.transparent,
                    Color(0x50FFE5A0),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
            builder: (context, child) {
              final progress = ((_controller.value - 0.20) / 0.70)
                  .clamp(0.0, 1.0)
                  .toDouble();

              final x = -150 + progress * (constraints.maxWidth + 300);

              return Stack(
                clipBehavior: Clip.hardEdge,
                children: [
                  Positioned(
                    left: x,
                    top: -40,
                    bottom: -40,
                    child: Transform.rotate(angle: 0.35, child: child),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _PremiumWalletCoin extends StatefulWidget {
  const _PremiumWalletCoin();

  @override
  State<_PremiumWalletCoin> createState() => _PremiumWalletCoinState();
}

class _PremiumWalletCoinState extends State<_PremiumWalletCoin>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (_walletAnimationsEnabled(context) &&
        TickerMode.valuesOf(context).enabled) {
      if (!_controller.isAnimating) {
        _controller.repeat(reverse: true);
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
    final face = Container(
      width: 78,
      height: 78,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFFFF4C6),
            Color(0xFFEBC75E),
            Color(0xFFB8860B),
            Color(0xFFFFE5A0),
          ],
        ),
        border: Border.all(color: const Color(0xFFFFF0B8), width: 2),
        boxShadow: const [
          BoxShadow(color: Color(0x55D4AF37), blurRadius: 20),
          BoxShadow(
            color: Color(0x45000000),
            blurRadius: 9,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: const Color(0xFFAD7C17), width: 2),
        ),
        alignment: Alignment.center,
        child: const Text(
          'W',
          style: TextStyle(
            color: Color(0xFF76500A),
            fontSize: 37,
            fontWeight: FontWeight.w900,
            shadows: [Shadow(color: Color(0xFFFFE5A0), offset: Offset(0, 1))],
          ),
        ),
      ),
    );

    if (!_walletAnimationsEnabled(context)) {
      return face;
    }

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        child: face,
        builder: (context, child) {
          final value = Curves.easeInOut.transform(_controller.value);

          return Transform.translate(
            offset: Offset(0, -5 * value),
            child: Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.003)
                ..rotateY((value - 0.5) * 1.3),
              child: child,
            ),
          );
        },
      ),
    );
  }
}

class _PremiumWalletRedeemButton extends StatelessWidget {
  const _PremiumWalletRedeemButton({
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return _PremiumWalletReveal(
      order: 2,
      child: SizedBox(
        width: double.infinity,
        child: _WalletAnimatedSurface(
          shine: true,
          child: RoyalGoldButton(label: label, onPressed: onPressed),
        ),
      ),
    );
  }
}

class _PremiumWalletActionGrid extends StatelessWidget {
  const _PremiumWalletActionGrid({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final textScale = MediaQuery.textScalerOf(context).scale(1);

        final columns = constraints.maxWidth < 280 || textScale > 1.4 ? 1 : 2;

        const gap = 11.0;

        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;

        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (var i = 0; i < children.length; i++)
              SizedBox(
                width: width,
                child: _PremiumWalletReveal(order: i + 3, child: children[i]),
              ),
          ],
        );
      },
    );
  }
}

class _PremiumWalletAction extends StatefulWidget {
  const _PremiumWalletAction({
    required this.title,
    required this.icon,
    required this.onTap,
  });

  final String title;
  final IconData icon;
  final VoidCallback onTap;

  @override
  State<_PremiumWalletAction> createState() => _PremiumWalletActionState();
}

class _PremiumWalletActionState extends State<_PremiumWalletAction> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final gold =
        widget.title == 'Reward History' || widget.title == 'Voucher Offers';

    final animate = ImperialDesign.motionEnabled(context);

    return _WalletAnimatedSurface(
      shine: false,
      pressable: false,
      radius: 20,
      child: AnimatedScale(
        scale: _pressed && animate ? 0.97 : 1,
        duration: animate ? const Duration(milliseconds: 130) : Duration.zero,
        child: RoyalGoldEffect(
          mode: RoyalGoldMode.frame,
          child: DecoratedBox(
            decoration: const BoxDecoration(
              borderRadius: ImperialDesign.cardRadius,
              boxShadow: [
                BoxShadow(
                  color: Color(0x2006469C),
                  blurRadius: 16,
                  offset: Offset(0, 6),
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
              child: InkWell(
                onTap: widget.onTap,
                onHighlightChanged: (value) {
                  if (mounted && _pressed != value) {
                    setState(() => _pressed = value);
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 17,
                    horizontal: 9,
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          color: gold
                              ? const Color(0xFFFFF4D4)
                              : const Color(0xFFEDF5FF),
                          border: Border.all(
                            color: ImperialDesign.sapphire.withValues(
                              alpha: 0.28,
                            ),
                          ),
                        ),
                        child: Icon(
                          widget.icon,
                          size: 27,
                          color: gold
                              ? ImperialDesign.darkGold
                              : ImperialDesign.blue,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        widget.title,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: ImperialDesign.navy,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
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

class _RedeemMethodScreen extends StatefulWidget {
  const _RedeemMethodScreen({
    required this.reader,
    required this.redemption,
    required this.demo,
    required this.balance,
  });

  final WalletReader? reader;
  final VoucherRedemptionRepository? redemption;
  final bool demo;
  final Future<WalletBalance?> balance;

  @override
  State<_RedeemMethodScreen> createState() => _RedeemMethodScreenState();
}

class _RedeemMethodScreenState extends State<_RedeemMethodScreen> {
  int _revision = 0;

  Future<void> _openVouchers() async {
    final reader = widget.reader;

    await _open(
      context,
      reader != null
          ? _LiveOffers(
              reader: reader,
              redemption: widget.redemption,
              eligibleOnly: true,
            )
          : _Offers(demo: widget.demo, balance: widget.balance),
    );

    if (mounted) {
      setState(() => _revision++);
    }
  }

  Future<void> _openCharity() async {
    await _open(context, const _CharityRedemptionScreen());

    if (mounted) {
      setState(() => _revision++);
    }
  }

  Widget _availableCoins(int coins) {
    final animate = ImperialDesign.motionEnabled(context);

    return RoyalGoldEffect(
      mode: RoyalGoldMode.frame,
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF081B40), Color(0xFF06469C), Color(0xFF146BC0)],
          ),
          borderRadius: ImperialDesign.cardRadius,
          border: Border.all(color: ImperialDesign.sapphire, width: 1.3),
          boxShadow: const [
            BoxShadow(
              color: Color(0x3506469C),
              blurRadius: 20,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'AVAILABLE BALANCE',
                    style: TextStyle(
                      color: ImperialDesign.lightGold,
                      fontSize: 10,
                      letterSpacing: 1.4,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TweenAnimationBuilder<int>(
                    tween: IntTween(begin: animate ? 0 : coins, end: coins),
                    duration: animate
                        ? const Duration(milliseconds: 850)
                        : Duration.zero,
                    curve: Curves.easeOutCubic,
                    builder: (context, value, child) {
                      return Text(
                        formatCoins(value),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 38,
                          fontWeight: FontWeight.w900,
                        ),
                      );
                    },
                  ),
                  const Text(
                    'Spendable Coins',
                    style: TextStyle(color: Color(0xFFD5E8FF), fontSize: 12),
                  ),
                ],
              ),
            ),
            const _PremiumWalletCoin(),
          ],
        ),
      ),
    );
  }

  Widget _balanceView() {
    final reader = widget.reader;

    if (reader != null) {
      return _WalletRead<LiveWalletBalance?>(
        key: ValueKey((reader, _revision)),
        label: 'Available coins',
        read: reader.readBalance,
        content: (balance) => balance == null
            ? const WayhunterEmptyView(title: 'No Coins wallet found')
            : _availableCoins(balance.spendable),
      );
    }

    return FutureBuilder<WalletBalance?>(
      future: widget.balance,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const WayhunterLoadingView(label: 'Loading balance');
        }

        if (snapshot.hasError || snapshot.data == null) {
          return const WayhunterUnavailableView(
            title: 'Wallet balance unavailable',
          );
        }

        return _availableCoins(snapshot.data!.spendable);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return _WalletPage(
      title: 'Redeem Method',
      demo: widget.demo,
      showHeader: false,
      children: [
        const _RedemptionBrand(),
        const Text(
          'Redeem Method',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w900,
            color: ImperialDesign.navy,
            letterSpacing: -0.7,
          ),
        ),
        const Text(
          'Choose how you want to use your rewards.',
          style: TextStyle(color: Color(0xFF526B88), fontSize: 13, height: 1.5),
        ),
        const SizedBox(height: 5),
        _balanceView(),
        const SizedBox(height: 12),
        const Text(
          'Choose your redemption method',
          style: TextStyle(
            color: ImperialDesign.navy,
            fontSize: 19,
            fontWeight: FontWeight.w900,
          ),
        ),
        _RedemptionMethodCard(
          title: 'Redeem Vouchers',
          subtitle: 'Exchange your coins for available rewards.',
          buttonLabel: 'Explore Vouchers',
          icon: Icons.confirmation_number_outlined,
          gold: false,
          onPressed: _openVouchers,
        ),
        const SizedBox(height: 9),
        _RedemptionMethodCard(
          title: 'Donate to Charity',
          subtitle: 'Turn your adventures into meaningful support.',
          buttonLabel: 'Explore Charities',
          icon: Icons.volunteer_activism_rounded,
          gold: true,
          onPressed: _openCharity,
        ),
        const SizedBox(height: 10),
        const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.verified_user_outlined,
              color: ImperialDesign.darkGold,
              size: 18,
            ),
            SizedBox(width: 7),
            Flexible(
              child: Text(
                'Redemption requests require admin review.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFF526B88), fontSize: 11),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _RedemptionBrand extends StatelessWidget {
  const _RedemptionBrand();

  @override
  Widget build(BuildContext context) {
    return RoyalGoldEffect(
      mode: RoyalGoldMode.logo,
      child: SizedBox(
        height: 110,
        child: Center(
          child: Image.asset(
            'assets/images/branding/wayhunter_logo.png',
            width: 230,
            height: 100,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.high,
            semanticLabel: 'Official WAYHUNTER logo',
          ),
        ),
      ),
    );
  }
}

class _RedemptionMethodCard extends StatelessWidget {
  const _RedemptionMethodCard({
    required this.title,
    required this.subtitle,
    required this.buttonLabel,
    required this.icon,
    required this.gold,
    required this.onPressed,
  });

  final String title;
  final String subtitle;
  final String buttonLabel;
  final IconData icon;
  final bool gold;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return RoyalGoldEffect(
      mode: RoyalGoldMode.frame,
      child: Container(
        padding: const EdgeInsets.all(17),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: ImperialDesign.cardRadius,
          border: Border.all(color: ImperialDesign.sapphire, width: 1.2),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1806469C),
              blurRadius: 16,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    color: gold
                        ? const Color(0xFFFFF3D4)
                        : const Color(0xFFEAF3FF),
                    borderRadius: BorderRadius.circular(17),
                  ),
                  child: Icon(
                    icon,
                    size: 31,
                    color: gold ? ImperialDesign.darkGold : ImperialDesign.blue,
                  ),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: ImperialDesign.navy,
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          color: Color(0xFF526B88),
                          fontSize: 12,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _WalletAnimatedSurface(
              shine: true,
              enabled: onPressed != null,
              child: RoyalGoldButton(label: buttonLabel, onPressed: onPressed),
            ),
          ],
        ),
      ),
    );
  }
}

class _CharityRedemptionScreen extends StatelessWidget {
  const _CharityRedemptionScreen();

  @override
  Widget build(BuildContext context) {
    return const _WalletPage(
      title: 'Donate to Charity',
      demo: false,
      showHeader: false,
      children: [
        _RedemptionBrand(),
        Text(
          'Make a Difference',
          style: TextStyle(
            color: ImperialDesign.navy,
            fontSize: 28,
            fontWeight: FontWeight.w900,
          ),
        ),
        Text(
          'Your adventures can help support communities.',
          style: TextStyle(color: Color(0xFF526B88), fontSize: 13),
        ),
        SizedBox(height: 12),
        _CharityCategoryCard(
          title: "Children's Homes",
          subtitle: 'Support children in need.',
          icon: Icons.child_care_rounded,
        ),
        _CharityCategoryCard(
          title: "Elders' Homes",
          subtitle: 'Support elderly communities.',
          icon: Icons.home_work_outlined,
        ),
        _CharityCategoryCard(
          title: 'Education Trusts',
          subtitle: 'Support educational opportunities.',
          icon: Icons.school_outlined,
        ),
        _CharityCategoryCard(
          title: 'Community Charities',
          subtitle: 'Support vulnerable communities.',
          icon: Icons.volunteer_activism_outlined,
        ),
        SizedBox(height: 12),
        WayhunterUnavailableView(
          title: 'Charity donations are not available yet',
        ),
        Text(
          'These are proposed charity categories. '
          'Verified organizations and donation requests '
          'require an active donation service. '
          'No coins have been reserved or deducted.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Color(0xFF526B88), fontSize: 12, height: 1.6),
        ),
      ],
    );
  }
}

class _CharityCategoryCard extends StatelessWidget {
  const _CharityCategoryCard({
    required this.title,
    required this.subtitle,
    required this.icon,
  });

  final String title;
  final String subtitle;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return RoyalGoldEffect(
      mode: RoyalGoldMode.frame,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: ImperialDesign.cardRadius,
          border: Border.all(color: ImperialDesign.sapphire),
        ),
        child: Row(
          children: [
            Container(
              height: 48,
              width: 48,
              decoration: BoxDecoration(
                color: const Color(0xFFFFF3D4),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: ImperialDesign.darkGold, size: 26),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: ImperialDesign.navy,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: Color(0xFF526B88),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.lock_outline_rounded,
              color: Color(0xFF94A3B8),
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}
