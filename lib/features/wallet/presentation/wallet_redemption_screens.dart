part of 'wallet_screens.dart';

String _redemptionError(Object error) => switch (error) {
  ApiException(kind: ApiError.unauthorized) =>
    'Sign in to access this request.',
  ApiException(kind: ApiError.forbidden) => 'The server denied access.',
  ApiException(kind: ApiError.notFound) =>
    'The request could not be confirmed. You can check its status again.',
  ApiException(kind: ApiError.conflict) =>
    'The request conflicts with current wallet or offer state. Refresh before continuing.',
  ArgumentError() => 'Enter a valid request ID.',
  _ => 'Could not reach or verify the voucher service. Try again.',
};

class _LiveRedemptionForm extends StatefulWidget {
  const _LiveRedemptionForm({
    required this.offer,
    required this.reader,
    required this.repository,
  });

  final LiveVoucherOffer offer;
  final WalletReader reader;
  final VoucherRedemptionRepository repository;

  @override
  State<_LiveRedemptionForm> createState() => _LiveRedemptionFormState();
}

class _LiveRedemptionFormState extends State<_LiveRedemptionForm> {
  VoucherRedemptionIntent? _intent;
  bool _busy = false;
  String? _error;

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_intent == null) {
        final balance = await widget.reader.readBalance();
        if (!mounted) return;
        if (balance == null || balance.spendable < 10100) {
          setState(
            () => _error = 'At least 10,100 spendable Coins are required.',
          );
          return;
        }
        final confirmed = await showWayhunterConfirmation(
          context,
          title: 'Confirm voucher request',
          message:
              'The server reserves 10,000 Coins while Admin reviews the request. Approval finalizes the debit.',
          confirmLabel: 'Request voucher',
        );
        if (!mounted || !confirmed) return;
        _intent = widget.repository.prepareCreate(widget.offer.id);
      } else {
        final request = await widget.repository.readRequest(_intent!.requestId);
        if (mounted) await _showRequest(request);
        return;
      }
      if (!mounted) return;
      final request = await widget.repository.create(_intent!);
      if (mounted) await _showRequest(request);
    } catch (error) {
      if (mounted) setState(() => _error = _redemptionError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showRequest(VoucherRedemptionRequest request) async {
    await _open(
      context,
      _VoucherRequestPage(
        repository: widget.repository,
        requestId: request.requestId,
        initialRequest: request,
        allowCancellation: true,
      ),
    );
    if (mounted) setState(() => _intent = null);
  }

  @override
  Widget build(BuildContext context) {
    final offer = widget.offer;
    final available =
        offer.cost == 10000 &&
        offer.referenceValueLkr == 100 &&
        offer.availableStock > 0 &&
        offer.isEligible &&
        offer.validUntil.isAfter(DateTime.now());
    return PopScope(
      canPop: !_busy,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: WayhunterLayout.small,
        children: [
          const Text('Minimum spendable balance · 10,100 Coins'),
          if (_intent case final intent?)
            SelectableText('Request ID: ${intent.requestId}'),
          if (_error case final error?)
            Semantics(liveRegion: true, child: Text(error)),
          if (_busy)
            const Text('Checking voucher request…')
          else if (available || _intent != null)
            WayhunterButton.primary(
              label: _intent == null
                  ? 'Review redemption'
                  : 'Check request status',
              onPressed: _submit,
            )
          else
            const Text('This offer is unavailable for redemption.'),
        ],
      ),
    );
  }
}

class _VoucherLookup extends StatelessWidget {
  const _VoucherLookup({required this.repository});
  final VoucherRedemptionRepository repository;

  @override
  Widget build(BuildContext context) => _WalletPage(
    title: 'Find voucher request',
    demo: false,
    children: [
      const Text(
        'Enter a request ID to check its status or open an issued voucher.',
      ),
      _VoucherInput(
        label: 'Request ID',
        action: 'Find request',
        validator: (value) => isApiGuid((value ?? '').trim())
            ? null
            : 'Enter a valid request ID.',
        onSubmit: (id) => _open(
          context,
          _VoucherRequestPage(
            repository: repository,
            requestId: id,
            allowCancellation: false,
          ),
        ),
      ),
    ],
  );
}

class _VoucherRequestPage extends StatefulWidget {
  const _VoucherRequestPage({
    required this.repository,
    required this.requestId,
    required this.allowCancellation,
    this.initialRequest,
  });

  final VoucherRedemptionRepository repository;
  final String requestId;
  final bool allowCancellation;
  final VoucherRedemptionRequest? initialRequest;

  @override
  State<_VoucherRequestPage> createState() => _VoucherRequestPageState();
}

class _VoucherRequestPageState extends State<_VoucherRequestPage> {
  int _readVersion = 0;
  bool _cancelling = false;
  String? _error;

  void _refresh() => setState(() {
    _readVersion++;
  });

  Future<void> _cancel(String reason) async {
    if (_cancelling) return;
    setState(() {
      _cancelling = true;
      _error = null;
    });
    try {
      final confirmed = await showWayhunterConfirmation(
        context,
        title: 'Cancel voucher request?',
        message:
            'The server releases the reservation when it accepts the cancellation.',
        confirmLabel: 'Cancel request',
      );
      if (!mounted || !confirmed) return;
      await widget.repository.cancel(widget.requestId, reason);
      if (mounted) _refresh();
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = _redemptionError(error));
      _refresh();
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_cancelling,
    child: _WalletPage(
      title: 'Redemption details',
      demo: false,
      children: [
        if (_error case final error?)
          Semantics(liveRegion: true, child: Text(error)),
        _WalletRead<VoucherRedemptionRequest>(
          key: ValueKey(_readVersion),
          label: 'voucher request',
          initialData: _readVersion == 0 ? widget.initialRequest : null,
          refreshLabel: _cancelling ? null : 'Refresh status',
          notFoundTitle: 'Voucher request unavailable',
          notFoundMessage:
              'Check the request ID and use the account that made the request.',
          read: () => widget.repository.readRequest(widget.requestId),
          content: (request) {
            final status = switch (request.status) {
              VoucherRequestStatus.pending => 'Pending Admin review',
              VoucherRequestStatus.approved => 'Approved',
              VoucherRequestStatus.rejected => 'Rejected',
              VoucherRequestStatus.cancelled => 'Cancelled',
            };
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: WayhunterLayout.small,
              children: [
                _VoucherEntrance(
                  child: _VoucherPremiumPanel(
                    dark: true,
                    child: Column(
                      children: [
                        TweenAnimationBuilder<double>(
                          tween: Tween(
                            begin: _walletAnimationsEnabled(context)
                                ? .65
                                : 1.0,
                            end: 1.0,
                          ),
                          duration: _walletAnimationsEnabled(context)
                              ? const Duration(milliseconds: 600)
                              : Duration.zero,
                          curve: Curves.easeOutBack,
                          builder: (context, scale, child) =>
                              Transform.scale(scale: scale, child: child),
                          child: Container(
                            width: 84,
                            height: 84,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                colors: [Color(0xFFFFE9AC), Color(0xFFD0A13B)],
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Color(0x55EBC76D),
                                  blurRadius: 20,
                                  spreadRadius: 4,
                                ),
                              ],
                            ),
                            child: Icon(
                              switch (request.status) {
                                VoucherRequestStatus.pending =>
                                  Icons.access_time_rounded,
                                VoucherRequestStatus.approved =>
                                  Icons.check_circle_rounded,
                                VoucherRequestStatus.rejected =>
                                  Icons.cancel_outlined,
                                VoucherRequestStatus.cancelled =>
                                  Icons.block_rounded,
                              },
                              size: 44,
                              color: const Color(0xFF795615),
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        Text(
                          status,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Color(0xFFF4D681),
                            fontSize: 24,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          switch (request.status) {
                            VoucherRequestStatus.pending =>
                              'Your request is awaiting Admin approval.',
                            VoucherRequestStatus.approved =>
                              'Your redemption request is approved.',
                            VoucherRequestStatus.rejected =>
                              'Your request has been rejected.',
                            VoucherRequestStatus.cancelled =>
                              'Your request has been cancelled.',
                          },
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Color(0xFFD5E8FF),
                            fontSize: 13,
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: 18),
                        const Divider(color: Color(0xFF7294BE)),
                        const SizedBox(height: 12),
                        _VoucherCount(value: request.costCoins),
                        const Text(
                          'COINS',
                          style: TextStyle(
                            color: Color(0xFFEBC76D),
                            fontSize: 12,
                            letterSpacing: 2,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                _VoucherEntrance(
                  child: _VoucherPremiumPanel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Request Progress',
                          style: TextStyle(
                            color: ImperialDesign.navy,
                            fontSize: 19,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 18),
                        _PremiumRedemptionStep(
                          title: 'Request submitted',
                          subtitle: _voucherDate(
                            context,
                            request.requestedAtUtc,
                          ),
                          icon: Icons.check_circle_rounded,
                          color: const Color(0xFF18764B),
                        ),
                        _PremiumRedemptionStep(
                          title: 'Admin review',
                          subtitle: status,
                          icon: switch (request.status) {
                            VoucherRequestStatus.pending =>
                              Icons.access_time_rounded,
                            VoucherRequestStatus.approved =>
                              Icons.check_circle_rounded,
                            _ => Icons.cancel_outlined,
                          },
                          color: switch (request.status) {
                            VoucherRequestStatus.pending => const Color(
                              0xFFAD801E,
                            ),
                            VoucherRequestStatus.approved => const Color(
                              0xFF18764B,
                            ),
                            _ => const Color(0xFFB42318),
                          },
                        ),
                        _PremiumRedemptionStep(
                          title: 'Voucher issuance',
                          subtitle: switch (request.status) {
                            VoucherRequestStatus.approved =>
                              'Check issuance status',
                            VoucherRequestStatus.pending => 'Awaiting approval',
                            _ => 'Not applicable',
                          },
                          icon: Icons.confirmation_number_outlined,
                          color: const Color(0xFF64748B),
                        ),
                        const Divider(),
                        const SizedBox(height: 8),
                        const Text(
                          'REQUEST ID',
                          style: TextStyle(
                            fontSize: 11,
                            color: Color(0xFF64748B),
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1,
                          ),
                        ),
                        const SizedBox(height: 8),
                        SelectableText(
                          request.requestId,
                          style: const TextStyle(
                            fontSize: 12,
                            color: ImperialDesign.navy,
                          ),
                        ),
                        if (request.decidedAtUtc case final date?)
                          Text('Decision: ${_voucherDate(context, date)}'),
                        if (request.decisionReason case final reason?)
                          Text(reason),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                if (_cancelling) const Text('Checking cancellation…'),
                if (widget.allowCancellation &&
                    request.status == VoucherRequestStatus.pending &&
                    !_cancelling)
                  _VoucherInput(
                    label: 'Cancellation reason',
                    action: 'Review cancellation',
                    onSubmit: _cancel,
                  ),
                if (request.status == VoucherRequestStatus.approved)
                  WayhunterButton.primary(
                    label: 'Check voucher issuance',
                    onPressed: () => _open(
                      context,
                      _WalletPage(
                        title: 'Issued voucher',
                        demo: false,
                        children: [
                          _WalletRead<IssuedVoucher>(
                            label: 'voucher issuance',
                            refreshLabel: 'Refresh issuance',
                            notFoundTitle: 'Voucher issuance unavailable',
                            notFoundMessage:
                                'Issuance details are unavailable. Check the request status again later.',
                            read: () => widget.repository.readIssuedVoucher(
                              request.requestId,
                            ),
                            content: _IssuedVoucherContent.new,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    ),
  );
}

class _VoucherInput extends StatefulWidget {
  const _VoucherInput({
    required this.label,
    required this.action,
    required this.onSubmit,
    this.validator,
  });

  final String label;
  final String action;
  final Future<void> Function(String) onSubmit;
  final FormFieldValidator<String>? validator;

  @override
  State<_VoucherInput> createState() => _VoucherInputState();
}

class _VoucherInputState extends State<_VoucherInput> {
  final _form = GlobalKey<FormState>();
  final _value = TextEditingController();

  @override
  void dispose() {
    _value.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: WayhunterLayout.small,
      children: [
        TextFormField(
          decoration: InputDecoration(labelText: widget.label),
          controller: _value,
          autocorrect: false,
          enableSuggestions: false,
          validator:
              widget.validator ??
              (value) => value == null || value.trim().isEmpty
                  ? 'Enter ${widget.label.toLowerCase()}.'
                  : null,
        ),
        WayhunterButton.secondary(
          label: widget.action,
          onPressed: () {
            if (!_form.currentState!.validate()) return;
            FocusScope.of(context).unfocus();
            widget.onSubmit(_value.text.trim());
          },
        ),
      ],
    ),
  );
}

class _IssuedVoucherContent extends StatelessWidget {
  const _IssuedVoucherContent(this.voucher);

  final IssuedVoucher voucher;

  static const _navy = Color(0xFF071F43);
  static const _blue = Color(0xFF104A91);
  static const _gold = Color(0xFFD4AF37);
  static const _muted = Color(0xFF64748B);

  @override
  Widget build(BuildContext context) {
    final issued = voucher.status == VoucherIssuanceStatus.issued;

    final status = switch (voucher.status) {
      VoucherIssuanceStatus.unissued => 'Awaiting issuance',
      VoucherIssuanceStatus.failed => 'Issuance failed',
      VoucherIssuanceStatus.issued => 'Voucher issued',
      VoucherIssuanceStatus.used => 'Voucher used',
      VoucherIssuanceStatus.expired => 'Voucher expired',
    };

    final description = switch (voucher.status) {
      VoucherIssuanceStatus.unissued =>
        'Your approved voucher is waiting for issuance. Refresh to check its status.',
      VoucherIssuanceStatus.failed =>
        'Your approved Coin debit remains recorded. Admin can retry without charging again.',
      VoucherIssuanceStatus.issued =>
        'Your academic demo voucher has been successfully issued.',
      VoucherIssuanceStatus.used =>
        'This voucher has already been marked as used.',
      VoucherIssuanceStatus.expired => 'This voucher is no longer valid.',
    };

    final statusColor = switch (voucher.status) {
      VoucherIssuanceStatus.issued => const Color(0xFF18764B),
      VoucherIssuanceStatus.unissued => const Color(0xFFAD801E),
      VoucherIssuanceStatus.failed => const Color(0xFFB42318),
      _ => _muted,
    };

    final statusIcon = switch (voucher.status) {
      VoucherIssuanceStatus.issued => Icons.verified_rounded,
      VoucherIssuanceStatus.unissued => Icons.hourglass_top_rounded,
      VoucherIssuanceStatus.failed => Icons.error_outline_rounded,
      VoucherIssuanceStatus.used => Icons.check_circle_outline_rounded,
      VoucherIssuanceStatus.expired => Icons.timer_off_outlined,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 10),

        const Text(
          'WAYHUNTER REWARDS',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: _navy,
            fontSize: 12,
            fontWeight: FontWeight.w900,
            letterSpacing: 2.5,
          ),
        ),

        const SizedBox(height: 18),

        // Premium status hero.
        _IssuedVoucherReveal(
          delay: 0.0,
          child: Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [_navy, _blue, Color(0xFF061B38)],
              ),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: _gold, width: 1.2),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x30071F43),
                  blurRadius: 24,
                  offset: Offset(0, 9),
                ),
              ],
            ),
            child: Column(
              children: [
                TweenAnimationBuilder<double>(
                  tween: Tween(
                    begin: _walletAnimationsEnabled(context) ? 0.55 : 1.0,
                    end: 1.0,
                  ),
                  duration: _walletAnimationsEnabled(context)
                      ? const Duration(milliseconds: 850)
                      : Duration.zero,
                  curve: Curves.easeOutBack,
                  builder: (context, scale, child) =>
                      Transform.scale(scale: scale, child: child),
                  child: Container(
                    width: 82,
                    height: 82,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: [
                          Color(0xFFFFEFC2),
                          Color(0xFFD4AF37),
                          Color(0xFFBA861E),
                        ],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Color(0x65D4AF37),
                          blurRadius: 24,
                          spreadRadius: 3,
                        ),
                      ],
                    ),
                    child: Icon(statusIcon, color: _navy, size: 46),
                  ),
                ),

                const SizedBox(height: 18),

                Text(
                  issued ? 'Voucher Issued Successfully' : status,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFFFFE4A0),
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    height: 1.25,
                  ),
                ),

                const SizedBox(height: 10),

                Text(
                  description,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFFD9E9FC),
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),

                const SizedBox(height: 20),

                const Divider(color: Color(0x668DB4E3)),

                const SizedBox(height: 12),

                const Text(
                  'VOUCHER VALUE',
                  style: TextStyle(
                    color: Color(0xFFEBD18C),
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 2,
                  ),
                ),

                const SizedBox(height: 8),

                TweenAnimationBuilder<double>(
                  tween: Tween<double>(
                    begin: _walletAnimationsEnabled(context)
                        ? 0.0
                        : voucher.referenceValueLkr.toDouble(),
                    end: voucher.referenceValueLkr.toDouble(),
                  ),
                  duration: _walletAnimationsEnabled(context)
                      ? const Duration(milliseconds: 1100)
                      : Duration.zero,
                  curve: Curves.easeOutCubic,
                  builder: (context, amount, child) => Text(
                    'LKR ${amount.toStringAsFixed(2)}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 34,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.8,
                    ),
                  ),
                ),

                const SizedBox(height: 6),

                const Text(
                  'ACADEMIC DEMO VOUCHER',
                  style: TextStyle(
                    color: Color(0xFFC2D5EE),
                    fontSize: 10,
                    letterSpacing: 1.2,
                  ),
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 20),

        // Voucher information card.
        _IssuedVoucherReveal(
          delay: 0.15,
          child: _VoucherPremiumPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.confirmation_number_outlined,
                      color: _gold,
                      size: 26,
                    ),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Voucher Summary',
                        style: TextStyle(
                          color: _navy,
                          fontSize: 19,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 15),
                const Divider(),

                _summaryRow(
                  Icons.payments_outlined,
                  'Voucher value',
                  'LKR ${voucher.referenceValueLkr.toStringAsFixed(2)}',
                ),

                if (voucher.issuedAtUtc case final date?)
                  _summaryRow(
                    Icons.calendar_today_outlined,
                    'Issue date',
                    _fullDate(context, date),
                  ),

                if (voucher.expiresAtUtc case final date?)
                  _summaryRow(
                    Icons.event_available_outlined,
                    'Expiry date',
                    _fullDate(context, date),
                  ),

                if (voucher.usedAtUtc case final date?)
                  _summaryRow(
                    Icons.event_note_outlined,
                    'Used date',
                    _fullDate(context, date),
                  ),

                const SizedBox(height: 12),

                Row(
                  children: [
                    Icon(statusIcon, color: statusColor, size: 23),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'Status',
                        style: TextStyle(
                          color: _navy,
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          status,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: statusColor,
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),

        if (issued) ...[
          if (voucher.voucherCode case final code?) ...[
            const SizedBox(height: 20),

            // Actual backend voucher code.
            _IssuedVoucherReveal(
              delay: 0.30,
              child: _VoucherPremiumPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.key_rounded, color: _gold, size: 23),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Your Voucher Code',
                            style: TextStyle(
                              color: _navy,
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 15),

                    Container(
                      padding: const EdgeInsets.all(17),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF2F7FF),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFCFDDF0)),
                      ),
                      child: SelectableText(
                        code,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: _navy,
                          fontSize: 15,
                          height: 1.6,
                          letterSpacing: 0.8,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),

                    const SizedBox(height: 10),

                    const Text(
                      'Keep your voucher code private.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: _muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
          ],

          if (voucher.qrPayload case final payload?) ...[
            const SizedBox(height: 20),

            // Actual backend QR payload.
            _IssuedVoucherReveal(
              delay: 0.45,
              child: _VoucherPremiumPanel(
                child: Column(
                  children: [
                    const Icon(
                      Icons.qr_code_scanner_rounded,
                      color: _navy,
                      size: 30,
                    ),

                    const SizedBox(height: 10),

                    const Text(
                      'Voucher QR Code',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: _navy,
                        fontWeight: FontWeight.w900,
                        fontSize: 20,
                      ),
                    ),

                    const SizedBox(height: 8),

                    const Text(
                      'Your academic demo voucher QR',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: _muted,
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),

                    const SizedBox(height: 20),

                    TweenAnimationBuilder<double>(
                      tween: Tween(
                        begin: _walletAnimationsEnabled(context) ? 0.9 : 1.0,
                        end: 1.0,
                      ),
                      duration: _walletAnimationsEnabled(context)
                          ? const Duration(milliseconds: 850)
                          : Duration.zero,
                      curve: Curves.easeOutCubic,
                      builder: (context, scale, child) =>
                          Transform.scale(scale: scale, child: child),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: _gold, width: 1.4),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x16071F43),
                              blurRadius: 18,
                              offset: Offset(0, 5),
                            ),
                          ],
                        ),
                        child: QrImageView(
                          data: payload,
                          size: 220,
                          padding: const EdgeInsets.all(12),
                          backgroundColor: Colors.white,
                          semanticsLabel: 'Issued voucher QR code',
                          errorStateBuilder: (_, _) =>
                              const Text('Voucher QR could not be displayed.'),
                        ),
                      ),
                    ),

                    const SizedBox(height: 18),

                    const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.lock_outline_rounded,
                          color: _muted,
                          size: 16,
                        ),
                        SizedBox(width: 7),
                        Flexible(
                          child: Text(
                            'Private voucher information',
                            style: TextStyle(color: _muted, fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],

          const SizedBox(height: 16),

          // Preserve the existing image availability notice.
          _IssuedVoucherReveal(
            delay: 0.60,
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFEAF2FC),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFD0DEEF)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.info_outline_rounded, color: _blue, size: 22),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Protected voucher image unavailable.',
                      style: TextStyle(color: _navy, fontSize: 12, height: 1.5),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],

        const SizedBox(height: 14),
      ],
    );
  }

  static String _fullDate(BuildContext context, DateTime date) =>
      MaterialLocalizations.of(context).formatFullDate(date.toLocal());

  Widget _summaryRow(IconData icon, String label, String value) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 13),
          child: Row(
            children: [
              Icon(icon, color: _gold, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    color: _muted,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  value,
                  textAlign: TextAlign.end,
                  style: const TextStyle(
                    color: _navy,
                    fontSize: 13,
                    height: 1.4,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
      ],
    );
  }
}

// Staggered premium entrance animation.
// Honors the existing reduced-motion preference.
class _IssuedVoucherReveal extends StatelessWidget {
  const _IssuedVoucherReveal({required this.delay, required this.child});

  final double delay;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!_walletAnimationsEnabled(context)) {
      return child;
    }

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 1400),
      builder: (context, progress, child) {
        final normalized = ((progress - delay) / (1.0 - delay))
            .clamp(0.0, 1.0)
            .toDouble();

        final value = Curves.easeOutCubic.transform(normalized);

        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, 14 * (1.0 - value)),
            child: Transform.scale(scale: 0.97 + (0.03 * value), child: child),
          ),
        );
      },
      child: child,
    );
  }
}

String _voucherDate(BuildContext context, DateTime value) =>
    MaterialLocalizations.of(context).formatMediumDate(value.toLocal());

class _PremiumRedemptionStep extends StatelessWidget {
  const _PremiumRedemptionStep({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: color.withValues(alpha: .10),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 25),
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
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: color,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
