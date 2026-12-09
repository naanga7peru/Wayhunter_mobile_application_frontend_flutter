import 'dart:typed_data';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:wayhunter_mobile/features/memories/presentation/memory_thumbnail.dart';
import 'package:wayhunter_mobile/app/bootstrap/foundation_services.dart';
import 'package:wayhunter_mobile/core/auth/session_controller.dart';
import 'package:wayhunter_mobile/features/profile/data/my_profile_api.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_controls.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_states.dart';
import 'package:wayhunter_mobile/features/auth/presentation/auth_visuals.dart';
import 'package:wayhunter_mobile/features/memories/data/trip_memories_api.dart';
import 'package:wayhunter_mobile/features/memories/data/trip_memory_create_recovery.dart';
import 'package:wayhunter_mobile/features/memories/domain/trip_memory.dart';
import 'package:wayhunter_mobile/features/traveller/planning/data/trip_plans_api.dart';
import 'package:wayhunter_mobile/features/traveller/planning/domain/trip_plan.dart';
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
  Widget build(BuildContext context) => AuthBlueBackground(
    child: SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 6, 20, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _MemoryTopBar(),
            const SizedBox(height: 10),
            Text('TRAVELLER', style: _memoryEyebrow),
            const SizedBox(height: 3),
            Text('Trip memories', style: _memoryTitle),
            const Text('Every journey has a story.', style: _memorySub),
            const SizedBox(height: 12),
            const _MemoryTripCard(name: 'Your saved trip'),
            const SizedBox(height: 10),
            _MemoryCreatorCard(api: widget.api),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _create,
                icon: const Icon(Icons.add_a_photo_outlined),
                label: const Text('Add New Memory'),
                style: _memoryPrimary,
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: FutureBuilder<List<TripMemory>>(
                future: _memories,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Center(
                      child: CircularProgressIndicator(color: AuthBlue.blue),
                    );
                  }
                  if (snapshot.hasError || _loadError != null) {
                    final error = snapshot.error ?? _loadError;
                    return _MemoryInfoCard(
                      icon: Icons.cloud_off_outlined,
                      title: 'Could not load memories',
                      message: error is ApiException
                          ? _memoryError(error)
                          : 'Check your connection and retry.',
                      action: TextButton.icon(
                        onPressed: _reload,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Retry'),
                      ),
                    );
                  }
                  final memories = snapshot.requireData;
                  if (memories.isEmpty) {
                    return const _MemoryInfoCard(
                      icon: Icons.photo_album_outlined,
                      title: 'No memories yet',
                      message:
                          'Capture a photo, record a video or add a note to remember your adventure.',
                    );
                  }
                  return ListView.builder(
                    itemCount: memories.length,
                    itemBuilder: (context, index) {
                      final memory = memories[index];
                      return Padding(
                        key: ValueKey(memory.id),
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _MemoryListTile(
                          api: widget.api,
                          memory: memory,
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
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class TripMemoryCreateScreen extends StatefulWidget {
  const TripMemoryCreateScreen({
    super.key,
    required this.plan,
    required this.recovery,
    required this.plans,
  });

  final TripPlanRef plan;
  final TripMemoryCreateRecovery recovery;
  final TripPlansApi plans;

  @override
  State<TripMemoryCreateScreen> createState() => _TripMemoryCreateScreenState();
}

class _TripMemoryCreateScreenState extends State<TripMemoryCreateScreen> {
  final _formKey = GlobalKey<FormState>();
  final _caption = TextEditingController();
  PendingMemoryCreate? _pendingSave;
  String? _selectedMemoryStopId;
  ApiException? _error;
  bool _busy = true;
  bool _storageFailed = false;
  bool _confirmed = false;
  bool _confirmedWithPendingCleanup = false;
  final _picker = ImagePicker();
  XFile? _media;
  bool _video = false;
  late Future<TripPlan> _trip;

  @override
  void initState() {
    super.initState();
    _trip = widget.plans.get(widget.plan.id);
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
        _selectedMemoryStopId = pending.tripStopId;
      } else if (_pendingSave != null) {
        _caption.clear();
        _selectedMemoryStopId = null;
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
        tripStopId: _selectedMemoryStopId,
        mediaBytes: _media == null ? null : await _media!.readAsBytes(),
        mediaContentType: _media == null
            ? null
            : _video
            ? 'video/mp4'
            : (_media!.name.toLowerCase().endsWith('.png')
                  ? 'image/png'
                  : 'image/jpeg'),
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

  Future<void> _capture({
    required bool video,
    ImageSource source = ImageSource.camera,
  }) async {
    if (_busy ||
        _media != null ||
        _confirmed ||
        _storageFailed ||
        !_isCurrent) {
      return;
    }

    setState(() => _busy = true);

    try {
      final file = video
          ? await _picker.pickVideo(source: source)
          : await _picker.pickImage(
              source: source,
              maxWidth: 1920,
              imageQuality: 90,
            );

      if (!mounted || file == null || !_isCurrent) return;

      final length = await file.length();

      if (!mounted || !_isCurrent) return;

      final limit = video ? 16 * 1024 * 1024 : 5 * 1024 * 1024;

      if (length <= 0 || length > limit) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              video
                  ? 'Choose an MP4 video no larger than 16 MB.'
                  : 'Choose a photo no larger than 5 MB.',
            ),
          ),
        );
        return;
      }

      final name = file.name.toLowerCase();

      final supported = video
          ? name.endsWith('.mp4')
          : name.endsWith('.jpg') ||
                name.endsWith('.jpeg') ||
                name.endsWith('.png');

      if (!supported) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Choose a JPEG, PNG or MP4 file.')),
        );
        return;
      }

      setState(() {
        _media = file;
        _video = video;
      });
    } catch (_) {
      if (mounted && _isCurrent) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not select media. Check device permissions.'),
          ),
        );
      }
    } finally {
      if (mounted && _isCurrent) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _openMemoryGallery() async {
    if (_busy ||
        _media != null ||
        _confirmed ||
        _storageFailed ||
        !_isCurrent) {
      return;
    }

    final video = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Choose from Gallery',
                style: TextStyle(
                  color: AuthBlue.navy,
                  fontSize: 23,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 15),
              ListTile(
                leading: const Icon(
                  Icons.photo_library_outlined,
                  color: AuthBlue.blue,
                  size: 30,
                ),
                title: const Text('Choose photo'),
                subtitle: const Text('JPEG or PNG - Max 5 MB'),
                onTap: () => Navigator.of(sheetContext).pop(false),
              ),
              const Divider(),
              ListTile(
                leading: const Icon(
                  Icons.video_library_outlined,
                  color: AuthBlue.blue,
                  size: 30,
                ),
                title: const Text('Choose video'),
                subtitle: const Text('MP4 video - Max 16 MB'),
                onTap: () => Navigator.of(sheetContext).pop(true),
              ),
            ],
          ),
        ),
      ),
    );

    if (!mounted || video == null || !_isCurrent) return;

    await _capture(video: video, source: ImageSource.gallery);
  }

  void _closeSaved() {
    if (_isCurrent && ModalRoute.of(context)?.isCurrent == true) {
      Navigator.of(context).pop(true);
    }
  }

  Widget _mediaChoice({
    required IconData icon,
    required String label,
    required VoidCallback action,
  }) {
    final enabled =
        !_busy &&
        _media == null &&
        !_confirmed &&
        !_storageFailed &&
        widget.recovery.api.isCurrentAccount;

    return Expanded(
      child: Material(
        color: const Color(0xFFF2F8FF),
        borderRadius: BorderRadius.circular(15),
        child: InkWell(
          onTap: enabled ? action : null,
          borderRadius: BorderRadius.circular(15),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: const Color(0xFFD4AF37)),
            ),
            child: Column(
              children: [
                Icon(
                  icon,
                  color: enabled ? AuthBlue.blue : Colors.grey,
                  size: 29,
                ),
                const SizedBox(height: 8),
                Text(
                  label,
                  style: const TextStyle(
                    color: AuthBlue.navy,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _memoryPanel(Widget child) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(23),
        border: Border.all(color: const Color(0xFFC9DFF4)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1610469C),
            blurRadius: 13,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _memoryLocationPanel() {
    return _memoryPanel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(Icons.location_on_outlined, color: AuthBlue.blue, size: 28),
              SizedBox(width: 9),
              Expanded(
                child: Text(
                  'Memory location',
                  style: TextStyle(
                    color: AuthBlue.navy,
                    fontSize: 21,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          const Text(
            'Attach this moment to a saved location in your journey.',
            style: TextStyle(
              color: Color(0xFF48617E),
              fontSize: 14,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 14),
          FutureBuilder<TripPlan>(
            future: _trip,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const LinearProgressIndicator(color: AuthBlue.blue);
              }

              if (snapshot.hasError || !snapshot.hasData) {
                return const Text(
                  'Saved trip locations could not be loaded.',
                  style: TextStyle(color: Color(0xFFB42335), fontSize: 14),
                );
              }

              final stops = [...snapshot.requireData.stops]
                ..sort((a, b) => a.order.compareTo(b.order));

              final validStops = stops.where((stop) {
                final lat = stop.latitude;
                final lon = stop.longitude;

                return isMemoryGuid(stop.id) &&
                    lat != null &&
                    lon != null &&
                    lat.isFinite &&
                    lon.isFinite &&
                    lat.abs() <= 90 &&
                    lon.abs() <= 180;
              }).toList();

              final selected = _selectedMemoryStopId;

              final available =
                  selected == null ||
                  validStops.any((stop) => stop.id == selected);

              final enabled =
                  !_busy &&
                  !_confirmed &&
                  !_storageFailed &&
                  _pendingSave == null &&
                  widget.recovery.api.isCurrentAccount;

              if (!available && !enabled) {
                return const Text(
                  'The original saved location is retained '
                  'for recovery of this memory.',
                  style: TextStyle(color: AuthBlue.navy, fontSize: 14),
                );
              }

              if (validStops.isEmpty) {
                return const Text(
                  'No saved locations with coordinates are available. '
                  'You can still save your memory without a map pin.',
                  style: TextStyle(color: Color(0xFF64748B), fontSize: 14),
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: available ? selected ?? '' : '',
                    isExpanded: true,
                    decoration: InputDecoration(
                      prefixIcon: const Icon(
                        Icons.map_outlined,
                        color: AuthBlue.blue,
                      ),
                      filled: true,
                      fillColor: const Color(0xFFF3F8FF),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                    ),
                    items: [
                      const DropdownMenuItem(
                        value: '',
                        child: Text('No location attached'),
                      ),
                      for (final stop in validStops)
                        DropdownMenuItem(
                          value: stop.id,
                          child: Text(
                            stop.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: enabled
                        ? (value) {
                            setState(() {
                              _selectedMemoryStopId =
                                  value == null || value.isEmpty ? null : value;
                            });
                          }
                        : null,
                  ),
                  const SizedBox(height: 9),
                  Text(
                    selected == null
                        ? 'Location attachment is optional.'
                        : 'Your memory will be linked to this trip stop.',
                    style: const TextStyle(
                      color: Color(0xFF48617E),
                      fontSize: 13,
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

  Widget _mediaPreview() {
    final media = _media;

    return ClipRRect(
      borderRadius: BorderRadius.circular(17),
      child: Container(
        height: 190,
        color: const Color(0xFFF1F7FF),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (media != null && _video)
              _MemoryVideoPreview(
                key: ValueKey(media.path),
                path: media.path,
                processing: _busy,
              )
            else if (media != null && !_video)
              Image.file(
                File(media.path),
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) =>
                    const Center(child: Text('Preview unavailable')),
              )
            else
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    media == null
                        ? Icons.add_photo_alternate_outlined
                        : Icons.video_file_outlined,
                    color: AuthBlue.blue,
                    size: 48,
                  ),
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text(
                      media == null
                          ? 'Capture your favourite moment'
                          : media.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AuthBlue.navy,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    media == null ? 'Photo or video preview' : 'Video selected',
                    style: const TextStyle(
                      color: Color(0xFF64748B),
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            if (media != null)
              Positioned(
                top: 8,
                right: 8,
                child: IconButton(
                  tooltip: 'Remove selected media',
                  onPressed: _busy || _confirmed
                      ? null
                      : () => setState(() {
                          _media = null;
                          _video = false;
                        }),
                  style: IconButton.styleFrom(backgroundColor: Colors.white),
                  icon: const Icon(Icons.close_rounded, color: AuthBlue.navy),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AuthBlueBackground(
    child: SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 12),
            child: _MemoryTopBar(),
          ),

          Expanded(
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 18),
              children: [
                Text('Add Memories', style: _memoryTitle),
                const SizedBox(height: 12),
                _MemoryCreatorCard(api: widget.recovery.api),

                const SizedBox(height: 7),

                const Text('Capture your adventure.', style: _memorySub),

                const SizedBox(height: 15),

                FutureBuilder<TripPlan>(
                  future: _trip,
                  builder: (context, snapshot) => _MemoryTripCard(
                    name: snapshot.data?.information.name ?? 'Your saved trip',
                  ),
                ),

                const SizedBox(height: 13),

                _memoryPanel(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Choose your media',
                        style: TextStyle(
                          color: AuthBlue.navy,
                          fontSize: 21,
                          fontWeight: FontWeight.w900,
                        ),
                      ),

                      const SizedBox(height: 13),

                      Row(
                        children: [
                          _mediaChoice(
                            icon: Icons.photo_camera_outlined,
                            label: 'Camera',
                            action: () => _capture(video: false),
                          ),
                          const SizedBox(width: 8),
                          _mediaChoice(
                            icon: Icons.videocam_outlined,
                            label: 'Video',
                            action: () => _capture(video: true),
                          ),
                          const SizedBox(width: 8),
                          _mediaChoice(
                            icon: Icons.photo_library_outlined,
                            label: 'Gallery',
                            action: _openMemoryGallery,
                          ),
                        ],
                      ),

                      const SizedBox(height: 14),

                      _mediaPreview(),
                    ],
                  ),
                ),

                const SizedBox(height: 13),

                _memoryPanel(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Row(
                        children: [
                          Icon(
                            Icons.edit_note_rounded,
                            color: AuthBlue.blue,
                            size: 25,
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Memory caption',
                              style: TextStyle(
                                color: AuthBlue.navy,
                                fontSize: 20,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                          Icon(
                            Icons.lock_outline,
                            color: AuthBlue.blue,
                            size: 19,
                          ),
                        ],
                      ),

                      const SizedBox(height: 12),

                      Form(
                        key: _formKey,
                        child: TextFormField(
                          controller: _caption,
                          readOnly:
                              _busy ||
                              _pendingSave != null ||
                              _storageFailed ||
                              _confirmed,
                          maxLength: 1000,
                          minLines: 3,
                          maxLines: 5,
                          style: const TextStyle(
                            color: AuthBlue.navy,
                            fontSize: 16,
                          ),
                          decoration: InputDecoration(
                            hintText: 'Write about this beautiful moment...',
                            filled: true,
                            fillColor: const Color(0xFFF3F8FF),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(15),
                            ),
                          ),
                          validator: (value) =>
                              (value?.trim().length ?? 0) > 1000
                              ? 'Use no more than 1000 characters.'
                              : null,
                        ),
                      ),

                      const Text(
                        'Your memory is private and linked '
                        'to this saved trip.',
                        style: TextStyle(
                          color: Color(0xFF48617E),
                          fontSize: 13,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 13),
                _memoryLocationPanel(),

                if (_confirmedWithPendingCleanup ||
                    _storageFailed ||
                    _error != null ||
                    _pendingSave != null) ...[
                  const SizedBox(height: 12),
                  _memoryPanel(
                    Text(
                      _confirmedWithPendingCleanup
                          ? 'Saved. Recovery record cleanup is pending.'
                          : _storageFailed
                          ? 'Secure recovery storage unavailable.'
                          : _error != null
                          ? _memoryError(_error!)
                          : 'Save pending. Retry uses the same operation.',
                      style: const TextStyle(
                        color: AuthBlue.navy,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),

          Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            color: Colors.white,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_busy) ...[
                  const LinearProgressIndicator(color: AuthBlue.blue),
                  const SizedBox(height: 10),
                ],
                FilledButton.icon(
                  onPressed: _confirmed
                      ? _closeSaved
                      : !_busy &&
                            !_storageFailed &&
                            widget.recovery.api.isCurrentAccount
                      ? _save
                      : null,
                  icon: Icon(
                    _confirmed
                        ? Icons.check_circle_outline
                        : Icons.send_rounded,
                  ),
                  label: Text(
                    _confirmed
                        ? 'Done'
                        : _busy
                        ? 'Processing...'
                        : _pendingSave != null
                        ? 'Retry'
                        : 'Post Memory',
                  ),
                  style: _memoryPrimary.copyWith(
                    minimumSize: const WidgetStatePropertyAll(
                      Size.fromHeight(57),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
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

const _memoryEyebrow = TextStyle(
  color: AuthBlue.blue,
  fontSize: 12,
  letterSpacing: 2,
  fontWeight: FontWeight.w800,
);
const _memoryTitle = TextStyle(
  color: AuthBlue.navy,
  fontSize: 31,
  height: 1.05,
  fontWeight: FontWeight.w900,
);
const _memorySub = TextStyle(
  color: Color(0xFF48617E),
  fontSize: 15,
  height: 1.4,
);
final _memoryPrimary = FilledButton.styleFrom(
  backgroundColor: AuthBlue.blue,
  foregroundColor: Colors.white,
  minimumSize: const Size.fromHeight(52),
  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
  textStyle: const TextStyle(fontWeight: FontWeight.w800),
);

class _MemoryTopBar extends StatelessWidget {
  const _MemoryTopBar();

  @override
  Widget build(BuildContext context) => Row(
    children: [
      IconButton(
        onPressed: Navigator.of(context).maybePop,
        icon: const Icon(Icons.arrow_back_rounded),
        color: AuthBlue.blue,
        tooltip: 'Back',
      ),
      Expanded(
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: .88, end: 1),
          duration: MediaQuery.of(context).disableAnimations
              ? Duration.zero
              : const Duration(milliseconds: 600),
          curve: Curves.easeOutCubic,
          builder: (context, value, child) =>
              Transform.scale(scale: value, child: child),
          child: Image.asset(
            'assets/images/branding/wayhunter_logo.png',
            height: 90,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.high,
            semanticLabel: 'WAYHUNTER',
          ),
        ),
      ),
      const SizedBox(width: 48),
    ],
  );
}

class _MemoryTripCard extends StatelessWidget {
  const _MemoryTripCard({required this.name});
  final String name;

  @override
  Widget build(BuildContext context) => AuthGlassCard(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    child: Row(
      children: [
        const CircleAvatar(
          radius: 21,
          backgroundColor: AuthBlue.mist,
          child: Icon(Icons.route_outlined, color: AuthBlue.blue, size: 22),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AuthBlue.navy,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                'Private · Linked to your saved trip',
                style: const TextStyle(color: AuthBlue.navy, fontSize: 11),
              ),
            ],
          ),
        ),
        const Icon(Icons.lock_outline, color: AuthBlue.blue, size: 19),
      ],
    ),
  );
}

class _MemoryInfoCard extends StatelessWidget {
  const _MemoryInfoCard({
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => AuthGlassCard(
    child: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 46, color: AuthBlue.blue),
            const SizedBox(height: 8),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AuthBlue.navy,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AuthBlue.navy, fontSize: 12),
            ),
            ?action,
          ],
        ),
      ),
    ),
  );
}

class _MemoryListTile extends StatelessWidget {
  const _MemoryListTile({
    required this.api,
    required this.memory,
    required this.onTap,
  });

  final TripMemoriesApi api;
  final TripMemory memory;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => AuthGlassCard(
    padding: EdgeInsets.zero,
    child: Material(
      color: Colors.transparent,
      child: ListTile(
        dense: false,
        onTap: onTap,
        leading: MemoryThumbnail(
          key: ValueKey(memory.id),
          memory: memory,
          api: api,
          size: 58,
        ),
        title: Text(
          memory.caption.isEmpty ? 'Untitled memory' : memory.caption,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: AuthBlue.navy,
            fontWeight: FontWeight.w700,
          ),
        ),
        subtitle: Text(
          '${memory.visibility.label} · ${memory.createdAtUtc.toLocal()}${memory.media == null ? '' : ' · Media attached'}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: AuthBlue.navy, fontSize: 11),
        ),
        trailing: const Icon(Icons.chevron_right, color: AuthBlue.blue),
      ),
    ),
  );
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

  String _formatMemoryDate(DateTime value) {
    final local = value.toLocal();

    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];

    final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;

    final minute = local.minute.toString().padLeft(2, '0');

    final period = local.hour >= 12 ? 'PM' : 'AM';

    return '${local.day} ${months[local.month - 1]} '
        '${local.year} - $hour:$minute $period';
  }

  Widget _storyCard(TripMemory memory) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.white, Color(0xFFF0F7FF)],
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFB9D8F5), width: 1.2),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1510469C),
            blurRadius: 15,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 43,
                height: 43,
                decoration: BoxDecoration(
                  color: const Color(0xFFE1EFFF),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: AuthBlue.gold),
                ),
                child: const Icon(
                  Icons.auto_stories_outlined,
                  color: AuthBlue.blue,
                  size: 24,
                ),
              ),
              const SizedBox(width: 11),
              const Expanded(
                child: Text(
                  'Your memory',
                  style: TextStyle(
                    color: AuthBlue.navy,
                    fontSize: 21,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            memory.caption.trim().isEmpty
                ? 'No caption added.'
                : memory.caption,
            style: const TextStyle(
              color: AuthBlue.navy,
              fontSize: 16,
              height: 1.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          const Divider(color: Color(0xFFD5E6F6)),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.calendar_month_outlined,
                color: AuthBlue.blue,
                size: 21,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Memory created',
                      style: TextStyle(
                        color: Color(0xFF64748B),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _formatMemoryDate(memory.createdAtUtc),
                      style: const TextStyle(
                        color: AuthBlue.navy,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 15),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF5DA),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AuthBlue.gold),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.lock_outline,
                  color: Color(0xFF946600),
                  size: 16,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    memory.visibility.label,
                    style: const TextStyle(
                      color: Color(0xFF946600),
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _deleteButton() {
    return OutlinedButton.icon(
      onPressed: _busy || !widget.api.isCurrentAccount ? null : _delete,
      icon: _busy
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.delete_outline_rounded),
      label: Text(_busy ? 'Deleting...' : 'Delete memory'),
      style: OutlinedButton.styleFrom(
        foregroundColor: const Color(0xFFB93646),
        backgroundColor: Colors.white,
        minimumSize: const Size.fromHeight(54),
        side: const BorderSide(color: Color(0xFFE3A0A0), width: 1.3),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
      ),
    );
  }

  Widget _detailsContent() {
    if (!widget.api.isCurrentAccount) {
      return const _MemoryInfoCard(
        icon: Icons.lock_outline,
        title: 'Private memory',
        message: 'Sign in again to access your memory.',
      );
    }

    return FutureBuilder<TripMemory?>(
      future: _memory,
      builder: (context, snapshot) {
        if (!widget.api.isCurrentAccount) {
          return const SizedBox.shrink();
        }

        if (snapshot.connectionState != ConnectionState.done) {
          return const WayhunterLoadingView(label: 'Loading memory');
        }

        if (snapshot.hasError || _loadError != null) {
          final error = snapshot.error ?? _loadError;

          return _MemoryInfoCard(
            icon: Icons.cloud_off_outlined,
            title: 'Memory unavailable',
            message: error is ApiException
                ? _memoryError(error)
                : 'Check your connection and retry.',
            action: TextButton.icon(
              onPressed: _retry,
              icon: const Icon(Icons.refresh_rounded, color: AuthBlue.blue),
              label: const Text(
                'Retry',
                style: TextStyle(color: AuthBlue.blue),
              ),
            ),
          );
        }

        final memory = snapshot.data;

        if (memory == null) {
          return _MemoryInfoCard(
            icon: Icons.photo_library_outlined,
            title: 'Memory unavailable',
            message: 'This memory could not be loaded.',
            action: TextButton.icon(
              onPressed: _retry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _MemoryCreatorCard(api: widget.api),

            const SizedBox(height: 14),

            if (memory.media != null) ...[
              _SavedMemoryMedia(
                key: ValueKey(memory.id),
                api: widget.api,
                tripId: widget.args.plan.id,
                memory: memory,
              ),
              const SizedBox(height: 14),
            ],

            _storyCard(memory),

            const SizedBox(height: 18),

            _deleteButton(),

            const SizedBox(height: 13),

            const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.shield_outlined, color: AuthBlue.blue, size: 19),
                SizedBox(width: 7),
                Flexible(
                  child: Text(
                    'Private memory - linked to your trip',
                    style: TextStyle(
                      color: Color(0xFF64748B),
                      fontSize: 12,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final services = context
        .dependOnInheritedWidgetOfExactType<FoundationServices>();

    final session = services?.session;

    final content = AuthBlueBackground(
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: _MemoryTopBar(),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(17, 4, 17, 25),
                children: [
                  const Text('TRAVELLER', style: _memoryEyebrow),
                  const SizedBox(height: 5),
                  const Text('Memory details', style: _memoryTitle),
                  const SizedBox(height: 6),
                  const Text(
                    'Relive the moments of your journey.',
                    style: _memorySub,
                  ),
                  const SizedBox(height: 17),
                  if (session != null)
                    ListenableBuilder(
                      listenable: session,
                      builder: (context, _) => _detailsContent(),
                    )
                  else
                    _detailsContent(),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    return Theme(
      data: Theme.of(context).copyWith(
        colorScheme: const ColorScheme.light(
          primary: AuthBlue.blue,
          onPrimary: Colors.white,
          secondary: AuthBlue.gold,
          surface: Colors.white,
          onSurface: AuthBlue.navy,
          error: Color(0xFFB93646),
        ),
      ),
      child: content,
    );
  }
}

class _MemoryVideoPreview extends StatefulWidget {
  const _MemoryVideoPreview({
    super.key,
    required this.path,
    required this.processing,
  });

  final String path;
  final bool processing;

  @override
  State<_MemoryVideoPreview> createState() => _MemoryVideoPreviewState();
}

class _MemoryVideoPreviewState extends State<_MemoryVideoPreview>
    with WidgetsBindingObserver {
  late final VideoPlayerController _controller;
  String? _error;
  bool _ready = false;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addObserver(this);

    _controller = VideoPlayerController.file(File(widget.path));

    _initialize();
  }

  Future<void> _initialize() async {
    try {
      await _controller.initialize();

      if (!mounted) return;

      await _controller.setLooping(false);

      if (!mounted) return;

      setState(() => _ready = true);
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Video preview unavailable on this device.';
        });
      }
    }
  }

  Future<void> _pause() async {
    if (!_ready || !mounted) return;

    try {
      await _controller.pause();
    } catch (_) {
      // Preview failure must not prevent memory submission.
    }
  }

  @override
  void didUpdateWidget(_MemoryVideoPreview oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (widget.processing && !oldWidget.processing) {
      _pause();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _pause();
    }
  }

  Future<void> _togglePlayback() async {
    if (!_ready || widget.processing || !mounted) return;

    try {
      final value = _controller.value;

      if (value.isPlaying) {
        await _controller.pause();
      } else {
        if (value.position >= value.duration) {
          await _controller.seekTo(Duration.zero);
        }

        if (!mounted || widget.processing) return;

        await _controller.play();
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'This video could not be played.';
        });
      }
    }
  }

  String _formatTime(Duration duration) {
    final minutes = duration.inMinutes.toString().padLeft(2, '0');

    final seconds = (duration.inSeconds % 60).toString().padLeft(2, '0');

    return '$minutes:$seconds';
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error case final message?) {
      return ColoredBox(
        color: const Color(0xFFEAF4FF),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.video_file_outlined,
                  color: AuthBlue.blue,
                  size: 38,
                ),
                const SizedBox(height: 9),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AuthBlue.navy,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (!_ready) {
      return const Center(
        child: CircularProgressIndicator(color: AuthBlue.blue),
      );
    }

    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: _controller,
      builder: (context, value, _) {
        if (value.hasError) {
          return const Center(child: Text('Video playback unavailable.'));
        }

        return ColoredBox(
          color: const Color(0xFF102343),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Center(
                child: AspectRatio(
                  aspectRatio: value.aspectRatio > 0
                      ? value.aspectRatio
                      : 16 / 9,
                  child: VideoPlayer(_controller),
                ),
              ),

              Center(
                child: IconButton(
                  tooltip: value.isPlaying ? 'Pause video' : 'Play video',
                  onPressed: widget.processing ? null : _togglePlayback,
                  style: IconButton.styleFrom(
                    backgroundColor: const Color(0xAA102343),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.all(12),
                    side: const BorderSide(color: AuthBlue.gold, width: 1.5),
                  ),
                  icon: Icon(
                    value.isPlaying
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                    size: 35,
                  ),
                ),
              ),

              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(12, 7, 12, 7),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x00102343), Color(0xEE102343)],
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      VideoProgressIndicator(
                        _controller,
                        allowScrubbing: !widget.processing,
                        colors: const VideoProgressColors(
                          playedColor: AuthBlue.gold,
                          bufferedColor: Color(0xFF7197BE),
                          backgroundColor: Color(0xFF334B69),
                        ),
                      ),

                      const SizedBox(height: 5),

                      Row(
                        children: [
                          Text(
                            _formatTime(value.position),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),

                          const Spacer(),

                          const Icon(
                            Icons.videocam_outlined,
                            color: AuthBlue.gold,
                            size: 17,
                          ),

                          const SizedBox(width: 6),

                          Text(
                            _formatTime(value.duration),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _MemoryCreatorCard extends StatefulWidget {
  const _MemoryCreatorCard({required this.api});

  final TripMemoriesApi api;

  @override
  State<_MemoryCreatorCard> createState() => _MemoryCreatorCardState();
}

class _MemoryCreatorCardState extends State<_MemoryCreatorCard> {
  SessionController? _session;
  SessionState? _sessionState;

  MyProfile? _profile;

  bool _loading = false;
  bool _failed = false;

  int _request = 0;

  bool get _canDisplay {
    final session = _session;

    return session != null &&
        session.state.status == SessionStatus.authenticated &&
        !session.currentSessionRejected &&
        identical(session.state, _sessionState) &&
        session.state.user?.id == widget.api.owner &&
        widget.api.isCurrentAccount;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final services = context
        .dependOnInheritedWidgetOfExactType<FoundationServices>();

    final session = services?.session;

    if (!identical(_session, session)) {
      _session?.removeListener(_sessionChanged);

      _request++;
      _profile = null;
      _loading = false;
      _failed = false;

      _session = session;
      _sessionState = session?.state;

      session?.addListener(_sessionChanged);

      if (services != null && _canDisplay) {
        _loadProfile(services);
      }
    }
  }

  @override
  void didUpdateWidget(_MemoryCreatorCard oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.api.owner != widget.api.owner ||
        !widget.api.isCurrentAccount) {
      _request++;
      _profile = null;
      _loading = false;
      _failed = false;
    }
  }

  void _sessionChanged() {
    if (!mounted) return;

    _request++;

    setState(() {
      _profile = null;
      _loading = false;
      _failed = false;
    });
  }

  Future<void> _loadProfile(FoundationServices services) async {
    if (!_canDisplay || _loading) return;

    final request = ++_request;

    setState(() {
      _loading = true;
      _failed = false;
    });

    try {
      final profile = await MyProfileApi(services.api, services.session).read();

      if (!mounted || request != _request || !_canDisplay) {
        return;
      }

      setState(() {
        _profile = profile;
        _failed = profile == null;
      });
    } catch (_) {
      if (mounted && request == _request && _canDisplay) {
        setState(() {
          _failed = true;
        });
      }
    } finally {
      if (mounted && request == _request) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  void _retry() {
    final services = context
        .getInheritedWidgetOfExactType<FoundationServices>();

    if (services != null && _canDisplay) {
      _loadProfile(services);
    }
  }

  @override
  void dispose() {
    _request++;
    _session?.removeListener(_sessionChanged);
    super.dispose();
  }

  Widget _avatar(MyProfile? profile) {
    final url = profile?.avatarUrl;

    const fallback = ColoredBox(
      color: Color(0xFFEAF4FF),
      child: Center(
        child: Icon(Icons.person_rounded, color: AuthBlue.blue, size: 31),
      ),
    );

    return Container(
      width: 58,
      height: 58,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: AuthBlue.gold, width: 1.6),
        color: Colors.white,
      ),
      child: ClipOval(
        child: url == null
            ? fallback
            : Image.network(
                url.toString(),
                fit: BoxFit.cover,
                width: 52,
                height: 52,
                errorBuilder: (_, _, _) => fallback,
                loadingBuilder: (context, child, progress) {
                  if (progress == null) {
                    return child;
                  }

                  return fallback;
                },
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_canDisplay) {
      return const SizedBox.shrink();
    }

    final profile = _profile;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Colors.white, Color(0xFFF1F8FF), Color(0xFFFFF8E7)],
        ),
        borderRadius: BorderRadius.circular(19),
        border: Border.all(color: AuthBlue.gold, width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1410469C),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          _avatar(profile),

          const SizedBox(width: 12),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'MEMORY CREATOR',
                  style: TextStyle(
                    color: Color(0xFF946600),
                    fontSize: 10,
                    letterSpacing: 1.2,
                    fontWeight: FontWeight.w900,
                  ),
                ),

                const SizedBox(height: 5),

                Text(
                  profile?.displayName ??
                      (_loading ? 'Loading profile...' : 'Your account'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AuthBlue.navy,
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                  ),
                ),

                const SizedBox(height: 5),

                const Row(
                  children: [
                    Icon(Icons.lock_outline, color: AuthBlue.blue, size: 14),
                    SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        'Private memory owner',
                        style: TextStyle(
                          color: Color(0xFF48617E),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          if (_loading)
            const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(
                color: AuthBlue.blue,
                strokeWidth: 2,
              ),
            )
          else if (_failed)
            IconButton(
              tooltip: 'Retry creator profile',
              onPressed: _retry,
              icon: const Icon(Icons.refresh_rounded, color: AuthBlue.blue),
            )
          else if (profile != null)
            const Icon(
              Icons.account_circle_outlined,
              color: AuthBlue.blue,
              size: 24,
            ),
        ],
      ),
    );
  }
}

class _SavedMemoryMedia extends StatefulWidget {
  const _SavedMemoryMedia({
    super.key,
    required this.api,
    required this.tripId,
    required this.memory,
  });

  final TripMemoriesApi api;
  final String tripId;
  final TripMemory memory;

  @override
  State<_SavedMemoryMedia> createState() => _SavedMemoryMediaState();
}

class _SavedMemoryMediaState extends State<_SavedMemoryMedia> {
  SessionController? _session;
  SessionState? _ownerState;

  Uint8List? _photo;
  Directory? _videoDirectory;
  String? _videoPath;

  bool _loading = false;
  String? _error;

  int _request = 0;

  bool get _isVideo => widget.memory.media?.contentType == 'video/mp4';

  bool get _authorized {
    final session = _session;

    return session != null &&
        identical(session.state, _ownerState) &&
        session.state.status == SessionStatus.authenticated &&
        !session.currentSessionRejected &&
        session.state.user?.id == widget.api.owner &&
        widget.api.isCurrentAccount;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final services = context
        .dependOnInheritedWidgetOfExactType<FoundationServices>();

    final session = services?.session;

    if (!identical(_session, session)) {
      _session?.removeListener(_sessionChanged);

      _request++;
      _clearMedia();

      _session = session;
      _ownerState = session?.state;
      _loading = false;
      _error = null;

      session?.addListener(_sessionChanged);

      if (_authorized && !_isVideo) {
        _download();
      }
    }
  }

  Future<void> _deleteDirectory(Directory? directory) async {
    if (directory == null) return;

    try {
      if (await directory.exists()) {
        await directory.delete(recursive: true);
      }
    } catch (_) {
      // Temporary-file cleanup is best effort.
    }
  }

  void _clearMedia() {
    final photo = _photo;

    if (photo != null) {
      MemoryImage(photo).evict();
    }

    _photo = null;

    final directory = _videoDirectory;

    _videoDirectory = null;
    _videoPath = null;

    _deleteDirectory(directory);
  }

  void _sessionChanged() {
    if (!mounted) return;

    _request++;

    setState(() {
      _clearMedia();
      _loading = false;
      _error = null;
    });
  }

  Future<void> _download() async {
    if (!_authorized || _loading) return;

    final request = ++_request;

    bool current() => mounted && request == _request && _authorized;

    setState(() {
      _loading = true;
      _error = null;
      _clearMedia();
    });

    Directory? temporary;

    try {
      final bytes = await widget.api.downloadMedia(
        widget.tripId,
        widget.memory,
      );

      if (!current()) return;

      if (_isVideo) {
        temporary = await Directory.systemTemp.createTemp('wayhunter-memory-');

        if (!current()) return;

        final file = File(
          '${temporary.path}${Platform.pathSeparator}memory.mp4',
        );

        await file.writeAsBytes(bytes, flush: true);

        if (!current()) return;

        setState(() {
          _videoDirectory = temporary;
          _videoPath = file.path;
        });

        temporary = null;
      } else {
        setState(() => _photo = bytes);
      }
    } on ApiException catch (error) {
      if (current()) {
        setState(() {
          _error = switch (error.kind) {
            ApiError.unauthorized ||
            ApiError.forbidden => 'You no longer have access to this media.',

            ApiError.notFound => 'The saved media is no longer available.',

            ApiError.timeout ||
            ApiError.network => 'Check your connection and try again.',

            ApiError.invalidResponse =>
              'The downloaded media could not be verified.',

            _ => 'Private media is temporarily unavailable.',
          };
        });
      }
    } catch (_) {
      if (current()) {
        setState(() {
          _error = 'Could not display this memory media.';
        });
      }
    } finally {
      await _deleteDirectory(temporary);

      if (current()) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _openPhoto() async {
    final photo = _photo;
    final session = _session;

    if (photo == null || session == null || !_authorized) {
      return;
    }

    await showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (context) => ListenableBuilder(
        listenable: session,
        builder: (context, _) {
          if (!_authorized) {
            return const Dialog(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('Private media access ended.'),
              ),
            );
          }

          return Dialog.fullscreen(
            backgroundColor: const Color(0xFF102343),
            child: SafeArea(
              child: Column(
                children: [
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'Close photo',
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(
                          Icons.close_rounded,
                          color: Colors.white,
                        ),
                      ),
                      const Expanded(
                        child: Text(
                          'Journey photo',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 19,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      const SizedBox(width: 48),
                    ],
                  ),
                  Expanded(
                    child: InteractiveViewer(
                      minScale: 1,
                      maxScale: 4,
                      child: Center(
                        child: Image.memory(
                          photo,
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) => const Text(
                            'Photo unavailable.',
                            style: TextStyle(color: Colors.white),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.all(14),
                    child: Text(
                      'Pinch to zoom',
                      style: TextStyle(color: Colors.white70),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    _request++;
    _session?.removeListener(_sessionChanged);
    _clearMedia();

    super.dispose();
  }

  Widget _mediaContent() {
    if (_loading) {
      return const SizedBox(
        height: 220,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: AuthBlue.blue),
              SizedBox(height: 14),
              Text(
                'Loading private memory...',
                style: TextStyle(
                  color: AuthBlue.navy,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_error case final message?) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            const Icon(
              Icons.cloud_off_outlined,
              color: AuthBlue.blue,
              size: 43,
            ),
            const SizedBox(height: 10),
            Text(message, textAlign: TextAlign.center),
            TextButton.icon(
              onPressed: _download,
              style: TextButton.styleFrom(
                foregroundColor: AuthBlue.blue,
                textStyle: const TextStyle(fontWeight: FontWeight.w800),
              ),
              icon: const Icon(Icons.refresh),
              label: const Text('Retry media'),
            ),
          ],
        ),
      );
    }

    if (_photo case final bytes?) {
      return Column(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(
              width: double.infinity,
              height: 230,
              child: Image.memory(
                bytes,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) =>
                    const Center(child: Text('Photo could not be displayed.')),
              ),
            ),
          ),
          TextButton.icon(
            onPressed: _openPhoto,
            icon: const Icon(Icons.fullscreen_rounded),
            label: const Text('View full photo'),
          ),
        ],
      );
    }

    if (_videoPath case final path?) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(
          height: 240,
          width: double.infinity,
          child: _MemoryVideoPreview(
            key: ValueKey(path),
            path: path,
            processing: false,
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          const Icon(
            Icons.video_library_outlined,
            color: AuthBlue.blue,
            size: 55,
          ),
          const SizedBox(height: 10),
          const Text(
            'Your saved video',
            style: TextStyle(
              color: AuthBlue.navy,
              fontSize: 19,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 7),
          const Text(
            'Download privately to play.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _download,
            style: _memoryPrimary,
            icon: const Icon(Icons.play_circle_outline),
            label: const Text('Load video'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_authorized) {
      return const SizedBox.shrink();
    }

    final media = widget.memory.media;

    if (media == null) {
      return const SizedBox.shrink();
    }

    final size = (media.contentLength / (1024 * 1024)).toStringAsFixed(2);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AuthBlue.gold, width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1410469C),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                _isVideo ? Icons.videocam_outlined : Icons.photo_outlined,
                color: AuthBlue.blue,
                size: 26,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _isVideo ? 'Saved video' : 'Saved photo',
                  style: const TextStyle(
                    color: AuthBlue.navy,
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              const Icon(
                Icons.lock_outline,
                color: Color(0xFFB8860B),
                size: 19,
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            'Private media - $size MB',
            style: const TextStyle(color: Color(0xFF64748B), fontSize: 12),
          ),
          const SizedBox(height: 12),
          _mediaContent(),
        ],
      ),
    );
  }
}
