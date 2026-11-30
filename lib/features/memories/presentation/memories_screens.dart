import 'package:flutter/material.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_controls.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_states.dart';
import 'package:wayhunter_mobile/features/memories/data/trip_memories_api.dart';
import 'package:wayhunter_mobile/features/memories/data/trip_memory_create_recovery.dart';
import 'package:wayhunter_mobile/features/memories/domain/trip_memory.dart';
import 'package:wayhunter_mobile/features/traveller/planning/presentation/trip_plan_widgets.dart';
import 'package:wayhunter_mobile/shared/domain/models/navigation_refs.dart';

const tripMemoriesRoute = 'traveller.activeTrip.memories';
const tripMemoryCreateRoute = 'traveller.activeTrip.memories.create';
const tripMemoryDetailsRoute = 'traveller.activeTrip.memories.details';

class TripMemoryDetailsArgs {
  const TripMemoryDetailsArgs({required this.plan, required this.memoryId});
  final TripPlanRef plan;
  final String memoryId;
}

String _memoryError(ApiException error) => switch (error.kind) {
  ApiError.unauthorized => 'Sign in again to access trip memories.',
  ApiError.forbidden => 'Your account cannot access this trip memory.',
  ApiError.notFound => 'This trip memory is no longer available.',
  ApiError.unavailable || ApiError.server =>
    'The private trip memory store is unavailable on this backend configuration.',
  ApiError.network || ApiError.timeout =>
    'Could not reach the trip memory service. Check your connection.',
  ApiError.conflict =>
    'This memory operation conflicts with a previous request.',
  ApiError.invalidResponse =>
    'The server returned malformed memory information.',
  _ => 'Trip memories could not be loaded.',
};

class TripMemoriesScreen extends StatefulWidget {
  const TripMemoriesScreen({super.key, required this.plan, required this.api});

  final TripPlanRef plan;
  final TripMemoriesApi api;

  @override
  State<TripMemoriesScreen> createState() => _TripMemoriesScreenState();
}

class _TripMemoriesScreenState extends State<TripMemoriesScreen> {
  late Future<List<TripMemory>> _memories;
  Object? _loadError;
  bool _openingCreate = false;

  @override
  void initState() {
    super.initState();
    _memories = _load();
  }

  Future<List<TripMemory>> _load() async {
    try {
      _loadError = null;
      return await widget.api.list(widget.plan.id);
    } catch (error) {
      _loadError = error;
      return const [];
    }
  }

  void _reload() {
    final memories = _load();
    setState(() {
      _memories = memories;
    });
  }

  Future<void> _create() async {
    if (_openingCreate) return;
    _openingCreate = true;
    try {
      final created = await Navigator.of(
        context,
      ).pushNamed<bool>(tripMemoryCreateRoute, arguments: widget.plan);
      if (created == true && mounted) _reload();
    } finally {
      _openingCreate = false;
    }
  }

  @override
  Widget build(BuildContext context) => TripContent(
    title: 'Trip memories',
    children: [
      const Text(
        'Memories are private to the signed-in trip owner. Photo and video attachments are unavailable until a verified media store and upload provider are configured.',
      ),
      WayhunterButton.primary(label: 'Write a memory', onPressed: _create),
      FutureBuilder<List<TripMemory>>(
        future: _memories,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const WayhunterLoadingView(label: 'Loading trip memories');
          }
          if (snapshot.hasError || _loadError != null) {
            final error = snapshot.error ?? _loadError;
            final message = error is ApiException ? _memoryError(error) : null;
            if (error is ApiException &&
                (error.kind == ApiError.unavailable ||
                    error.kind == ApiError.server)) {
              return WayhunterUnavailableView(
                title: 'Memories unavailable',
                message: message,
                action: WayhunterButton.secondary(
                  label: 'Retry',
                  onPressed: _reload,
                ),
              );
            }
            return WayhunterErrorView(
              title: 'Could not load memories',
              message: message,
              onRetry: _reload,
            );
          }
          final memories = snapshot.requireData;
          if (memories.isEmpty) {
            return const WayhunterEmptyView(
              title: 'No saved memories',
              message: 'Create a private text memory for this trip.',
            );
          }
          return Column(
            children: [
              for (final memory in memories)
                Card(
                  child: ListTile(
                    title: Text(
                      memory.caption.isEmpty
                          ? 'Untitled memory'
                          : memory.caption,
                    ),
                    subtitle: Text(
                      '${memory.visibility.label} · ${memory.createdAtUtc.toLocal()}${memory.media == null ? ' · No media attached' : ' · Media metadata available'}',
                    ),
                    onTap: () => Navigator.of(context)
                        .pushNamed<bool>(
                          tripMemoryDetailsRoute,
                          arguments: TripMemoryDetailsArgs(
                            plan: widget.plan,
                            memoryId: memory.id,
                          ),
                        )
                        .then((deleted) {
                          if (deleted == true && mounted) _reload();
                        }),
                  ),
                ),
            ],
          );
        },
      ),
    ],
  );
}

class TripMemoryCreateScreen extends StatefulWidget {
  const TripMemoryCreateScreen({
    super.key,
    required this.plan,
    required this.recovery,
  });

  final TripPlanRef plan;
  final TripMemoryCreateRecovery recovery;

  @override
  State<TripMemoryCreateScreen> createState() => _TripMemoryCreateScreenState();
}

class _TripMemoryCreateScreenState extends State<TripMemoryCreateScreen> {
  final _formKey = GlobalKey<FormState>();
  final _caption = TextEditingController();
  PendingMemoryCreate? _pendingSave;
  ApiException? _error;
  bool _busy = true;
  bool _storageFailed = false;
  bool _confirmed = false;
  bool _confirmedWithPendingCleanup = false;

  @override
  void initState() {
    super.initState();
    _reloadPending();
  }

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  bool get _isCurrent => mounted && widget.recovery.api.isCurrentAccount;

  Future<void> _restorePending() async {
    try {
      final pending = await widget.recovery.restore(widget.plan.id);
      if (!_isCurrent) return;
      _storageFailed = false;
      if (pending != null) {
        _caption.text = pending.caption;
      } else if (_pendingSave != null) {
        _caption.clear();
      }
      _pendingSave = pending;
    } on MemoryRecoveryStorageException {
      if (_isCurrent) _storageFailed = true;
    } on ApiException catch (error) {
      if (_isCurrent) _error = error;
    }
  }

  Future<void> _reloadPending() async {
    await _restorePending();
    if (_isCurrent) setState(() => _busy = false);
  }

  void _retryStorage() {
    if (_busy || !_isCurrent) return;
    setState(() => _busy = true);
    _reloadPending();
  }

  Future<void> _save() async {
    if (_busy ||
        _storageFailed ||
        _confirmed ||
        !_isCurrent ||
        !_formKey.currentState!.validate()) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final cleared = await widget.recovery.save(
        widget.plan.id,
        caption: _caption.text.trim(),
        retry: _pendingSave,
      );
      if (!_isCurrent) return;
      _confirmed = true;
      _confirmedWithPendingCleanup = !cleared;
      if (cleared) _closeSaved();
    } on MemoryRecoveryStorageException {
      if (_isCurrent) _storageFailed = true;
    } on ApiException catch (error) {
      if (!_isCurrent) return;
      _error = error;
      await _restorePending();
    } finally {
      if (_isCurrent) setState(() => _busy = false);
    }
  }

  void _closeSaved() {
    if (_isCurrent && ModalRoute.of(context)?.isCurrent == true) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) => TripContent(
    title: 'Write a trip memory',
    children: [
      Form(
        key: _formKey,
        child: TextFormField(
          controller: _caption,
          readOnly:
              _busy || _pendingSave != null || _storageFailed || _confirmed,
          maxLength: 1000,
          maxLines: 5,
          decoration: const InputDecoration(
            labelText: 'Memory',
            hintText: 'Write a note about this trip',
          ),
          validator: (value) => (value?.trim().length ?? 0) > 1000
              ? 'Use no more than 1000 characters.'
              : null,
        ),
      ),
      const Text('Visibility: Private'),
      const WayhunterUnavailableView(
        title: 'Media attachments unavailable',
        message:
            'This backend has no configured private media store or upload provider. No media upload will be attempted.',
      ),
      if (_confirmedWithPendingCleanup)
        const Text(
          'Memory saved. The device could not clear its recovery record. If it reappears, Retry verifies the same save.',
        )
      else if (_storageFailed)
        WayhunterUnavailableView(
          title: 'Memory recovery storage unavailable',
          message: 'Restore secure storage access before saving or retrying.',
          action: WayhunterButton.primary(
            label: 'Retry',
            onPressed: _busy ? null : _retryStorage,
          ),
        )
      else if (_error case final error?)
        WayhunterUnavailableView(
          title: 'Memory was not confirmed',
          message: _pendingSave == null
              ? _memoryError(error)
              : '${_memoryError(error)} Retrying sends the same note and operation.',
          action: _pendingSave == null
              ? null
              : WayhunterButton.primary(
                  label: 'Retry',
                  onPressed: _busy ? null : _save,
                ),
        )
      else if (_pendingSave != null)
        WayhunterUnavailableView(
          title: 'Memory save pending',
          message: 'Retry sends the same note and operation.',
          action: WayhunterButton.primary(
            label: 'Retry',
            onPressed: _busy ? null : _save,
          ),
        ),
      if (_confirmed)
        WayhunterButton.primary(label: 'Done', onPressed: _closeSaved)
      else if (_pendingSave == null && !_storageFailed)
        WayhunterButton.primary(
          label: _busy ? 'Please wait…' : 'Save private memory',
          onPressed: _busy ? null : _save,
        ),
    ],
  );
}

class TripMemoryDetailsScreen extends StatefulWidget {
  const TripMemoryDetailsScreen({
    super.key,
    required this.args,
    required this.api,
  });

  final TripMemoryDetailsArgs args;
  final TripMemoriesApi api;

  @override
  State<TripMemoryDetailsScreen> createState() =>
      _TripMemoryDetailsScreenState();
}

class _TripMemoryDetailsScreenState extends State<TripMemoryDetailsScreen> {
  late Future<TripMemory?> _memory;
  Object? _loadError;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _memory = _load();
  }

  Future<TripMemory?> _load() async {
    try {
      _loadError = null;
      return await widget.api.get(widget.args.plan.id, widget.args.memoryId);
    } catch (error) {
      _loadError = error;
      return null;
    }
  }

  void _retry() => setState(() => _memory = _load());

  Future<void> _delete() async {
    if (_busy) return;
    final confirmed = await showWayhunterConfirmation(
      context,
      title: 'Delete memory?',
      message: 'The server will hide this memory from your trip history.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.api.delete(widget.args.plan.id, widget.args.memoryId);
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(_memoryError(error))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => TripContent(
    title: 'Memory details',
    children: [
      FutureBuilder<TripMemory?>(
        future: _memory,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const WayhunterLoadingView(label: 'Loading memory');
          }
          if (snapshot.hasError || _loadError != null) {
            final error = snapshot.error ?? _loadError;
            return WayhunterErrorView(
              title: 'Memory unavailable',
              message: error is ApiException ? _memoryError(error) : null,
              onRetry: _retry,
            );
          }
          final memory = snapshot.data;
          if (memory == null) return const SizedBox.shrink();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(memory.visibility.label),
              Text(memory.caption),
              Text('Created ${memory.createdAtUtc.toLocal()}'),
              if (memory.media != null)
                Text(
                  'Media metadata: ${memory.media!.contentType}, ${memory.media!.contentLength} bytes',
                ),
              const Text('Media content is not served by this mobile API.'),
              WayhunterButton.primary(
                label: _busy ? 'Deleting…' : 'Delete memory',
                onPressed: _busy ? null : _delete,
              ),
            ],
          );
        },
      ),
    ],
  );
}
