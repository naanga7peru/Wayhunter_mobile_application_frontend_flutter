import 'dart:async';

import 'package:flutter/material.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_royal_gold.dart';
import 'package:wayhunter_mobile/app/bootstrap/foundation_services.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/network/session_api.dart';
import 'package:wayhunter_mobile/features/auth/presentation/auth_visuals.dart';
import 'package:wayhunter_mobile/features/traveller/planning/data/traveller_places_api.dart';
import 'package:wayhunter_mobile/features/traveller/planning/domain/traveller_place.dart';

class TravellerInlineSearch extends StatefulWidget {
  const TravellerInlineSearch({
    super.key,
    required this.onSelected,
    required this.onClose,
  });

  final Future<void> Function(TravellerPlace place) onSelected;
  final VoidCallback onClose;

  @override
  State<TravellerInlineSearch> createState() => _TravellerInlineSearchState();
}

class _TravellerInlineSearchState extends State<TravellerInlineSearch> {
  final _query = TextEditingController();
  final _focus = FocusNode();

  Timer? _debounce;
  int _request = 0;

  bool _loading = false;
  bool _selecting = false;
  bool _searched = false;

  String? _error;

  List<TravellerPlace> _results = [];

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _focus.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _request++;
    _debounce?.cancel();
    _query.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _close() {
    _request++;
    _debounce?.cancel();
    _focus.unfocus();
    widget.onClose();
  }

  void _changed(String value) {
    _debounce?.cancel();

    final request = ++_request;
    final query = value.trim();

    setState(() {
      _error = null;
      _results = [];
      _searched = false;
      _loading = query.length >= 2;
      _selecting = false;
    });

    if (query.length < 2) return;

    _debounce = Timer(const Duration(milliseconds: 650), () {
      if (!mounted || request != _request) return;

      unawaited(_search(query, request));
    });
  }

  void _submit() {
    _debounce?.cancel();

    final query = _query.text.trim();

    if (query.length < 2) return;

    unawaited(_search(query, ++_request));
  }

  String _errorMessage(ApiException error) {
    if (error.statusCode == 503) {
      return 'Place search provider is unavailable.';
    }

    if (error.statusCode == 429) {
      return 'Search limit reached. Try again later.';
    }

    return switch (error.kind) {
      ApiError.unauthorized => 'Session expired. Please sign in again.',
      ApiError.forbidden => 'Place search access denied.',
      ApiError.network || ApiError.timeout => 'Check your internet connection.',
      ApiError.invalidResponse => 'Invalid location data received.',
      _ => 'Could not search places. Try again.',
    };
  }

  Future<void> _search(String query, int request) async {
    if (!mounted || request != _request) return;

    if (!TravellerPlace.isValidQuery(query)) {
      setState(() {
        _loading = false;
        _error = 'Enter a valid place name.';
      });
      return;
    }

    final services = context
        .dependOnInheritedWidgetOfExactType<FoundationServices>();

    if (services == null) {
      setState(() {
        _loading = false;
        _error = 'Search service unavailable.';
      });
      return;
    }

    final owner = services.session.state;

    final api = TravellerPlacesApi(SessionApi(services.api, services.session));

    bool active() => mounted && request == _request;

    bool authorized() =>
        api.isCurrent &&
        identical(owner, services.session.state) &&
        !services.session.currentSessionRejected;

    setState(() {
      _loading = true;
      _searched = false;
      _error = null;
      _results = [];
    });

    try {
      if (!authorized()) {
        throw const ApiException(ApiError.unauthorized);
      }

      final results = await api.search(query);

      if (!active()) return;

      if (!authorized()) {
        throw const ApiException(ApiError.unauthorized);
      }

      final unique = <String, TravellerPlace>{};

      for (final place in results) {
        unique[place.id] = place;
      }

      setState(() {
        _results = unique.values.toList(growable: false);
        _searched = true;
      });
    } on ApiException catch (error) {
      if (!active()) return;

      debugPrint(
        '[INLINE SEARCH] kind=${error.kind}, '
        'status=${error.statusCode}',
      );

      setState(() {
        _error = _errorMessage(error);
        _results = [];
      });
    } catch (_) {
      if (!active()) return;

      setState(() {
        _error = 'Could not load search results.';
      });
    } finally {
      if (active()) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _select(TravellerPlace place) async {
    if (_selecting) return;

    final services = context
        .dependOnInheritedWidgetOfExactType<FoundationServices>();

    if (services == null) return;

    final owner = services.session.state;

    final api = TravellerPlacesApi(SessionApi(services.api, services.session));

    final request = ++_request;

    _debounce?.cancel();
    _focus.unfocus();

    setState(() {
      _selecting = true;
      _loading = false;
      _error = null;
    });

    bool active() => mounted && request == _request;

    bool authorized() =>
        api.isCurrent &&
        identical(owner, services.session.state) &&
        !services.session.currentSessionRejected;

    try {
      if (!authorized()) {
        throw const ApiException(ApiError.unauthorized);
      }

      final details = place.id.startsWith('mbt_')
          ? place
          : await api.details(place.id);

      if (!active()) return;

      if (!authorized()) {
        throw const ApiException(ApiError.unauthorized);
      }

      await widget.onSelected(details);

      if (active()) {
        widget.onClose();
      }
    } on ApiException catch (error) {
      if (!active()) return;

      setState(() => _error = _errorMessage(error));
    } catch (_) {
      if (!active()) return;

      setState(() {
        _error = 'Could not open this location.';
      });
    } finally {
      if (active()) {
        setState(() => _selecting = false);
      }
    }
  }

  Widget _placeTile(TravellerPlace place) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _selecting ? null : () => _select(place),
        borderRadius: BorderRadius.circular(13),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 11),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF5FF),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.location_on_outlined,
                  color: AuthBlue.blue,
                  size: 24,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      place.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AuthBlue.navy,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${place.latitude.toStringAsFixed(5)}, '
                      '${place.longitude.toStringAsFixed(5)}',
                      style: const TextStyle(
                        color: Color(0xFF64748B),
                        fontSize: 10,
                      ),
                    ),
                    Text(
                      place.provider,
                      style: const TextStyle(
                        color: Color(0xFF64748B),
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.north_east_rounded,
                color: AuthBlue.blue,
                size: 19,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _status(IconData icon, String message) {
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          Icon(icon, color: AuthBlue.blue, size: 28),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFF64748B), fontSize: 12),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return RoyalGoldEffect(
      mode: RoyalGoldMode.frame,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxHeight = constraints.maxHeight.isFinite
              ? constraints.maxHeight.clamp(0.0, 320.0).toDouble()
              : 320.0;

          return Container(
            constraints: BoxConstraints(maxHeight: maxHeight),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.98),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AuthBlue.gold, width: 1.2),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x33102B53),
                  blurRadius: 20,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.search_rounded,
                            color: AuthBlue.blue,
                            size: 26,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _query,
                              focusNode: _focus,
                              enabled: !_selecting,
                              maxLength: 200,
                              textInputAction: TextInputAction.search,
                              onChanged: _changed,
                              onSubmitted: (_) => _submit(),
                              style: const TextStyle(
                                color: AuthBlue.navy,
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                              decoration: const InputDecoration(
                                hintText: 'Search any place...',
                                hintStyle: TextStyle(
                                  color: Color(0xFF64748B),
                                  fontSize: 13,
                                ),
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                counterText: '',
                                isDense: true,
                              ),
                            ),
                          ),
                          if (_query.text.isNotEmpty)
                            IconButton(
                              tooltip: 'Clear search',
                              onPressed: _selecting
                                  ? null
                                  : () {
                                      _query.clear();
                                      _changed('');
                                      _focus.requestFocus();
                                    },
                              icon: const Icon(
                                Icons.backspace_outlined,
                                color: AuthBlue.blue,
                                size: 18,
                              ),
                            ),
                          IconButton(
                            tooltip: 'Close search',
                            onPressed: _close,
                            icon: const Icon(
                              Icons.close_rounded,
                              color: AuthBlue.navy,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1, color: Color(0xFFE2E8F0)),
                    if (_loading || _selecting) ...[
                      const LinearProgressIndicator(
                        minHeight: 2,
                        color: AuthBlue.gold,
                      ),
                      _status(
                        Icons.travel_explore,
                        _selecting
                            ? 'Opening exact location...'
                            : 'Searching places...',
                      ),
                    ] else if (_error != null) ...[
                      _status(Icons.info_outline, _error!),
                      TextButton(
                        onPressed: _submit,
                        child: const Text('Retry'),
                      ),
                    ] else if (_results.isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 3),
                        child: Text(
                          '${_results.length} PLACES FOUND',
                          style: const TextStyle(
                            color: AuthBlue.blue,
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ),
                      for (final place in _results) ...[
                        _placeTile(place),
                        const Divider(
                          height: 1,
                          indent: 12,
                          endIndent: 12,
                          color: Color(0xFFE2E8F0),
                        ),
                      ],
                    ] else if (_searched)
                      _status(
                        Icons.location_off_outlined,
                        'No matching places found. '
                        'Try a nearby village, street or landmark.',
                      )
                    else
                      _status(
                        Icons.travel_explore_rounded,
                        'Search cities, villages, streets, '
                        'shops, temples and landmarks.',
                      ),
                    const Padding(
                      padding: EdgeInsets.all(9),
                      child: Text(
                        'WAYHUNTER PLACE SEARCH',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Color(0xFF64748B),
                          fontSize: 9,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
