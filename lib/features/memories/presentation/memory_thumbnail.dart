import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:wayhunter_mobile/app/bootstrap/foundation_services.dart';
import 'package:wayhunter_mobile/core/auth/session_controller.dart';
import 'package:wayhunter_mobile/features/auth/presentation/auth_visuals.dart';
import 'package:wayhunter_mobile/features/memories/data/trip_memories_api.dart';
import 'package:wayhunter_mobile/features/memories/domain/trip_memory.dart';

class MemoryThumbnail extends StatefulWidget {
  const MemoryThumbnail({
    super.key,
    required this.memory,
    this.api,
    this.size = 66,
  });

  final TripMemory memory;
  final TripMemoriesApi? api;
  final double size;

  @override
  State<MemoryThumbnail> createState() => _MemoryThumbnailState();
}

class _MemoryThumbnailState extends State<MemoryThumbnail> {
  static Future<void> _laneOne = Future<void>.value();
  static Future<void> _laneTwo = Future<void>.value();
  static bool _nextLane = false;

  SessionController? _session;
  SessionState? _ownerState;
  TripMemoriesApi? _api;

  Uint8List? _bytes;

  bool _loading = false;
  bool _failed = false;

  int _generation = 0;

  bool get _isPhoto =>
      widget.memory.media?.contentType.startsWith('image/') ?? false;

  bool get _isVideo => widget.memory.media?.contentType == 'video/mp4';

  bool get _authorized {
    final session = _session;
    final api = _api;

    return session != null &&
        api != null &&
        identical(session.state, _ownerState) &&
        session.state.status == SessionStatus.authenticated &&
        !session.currentSessionRejected &&
        session.state.user?.id == api.owner &&
        api.isCurrentAccount;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final services = context
        .dependOnInheritedWidgetOfExactType<FoundationServices>();

    final session = services?.session;

    if (!identical(session, _session)) {
      _session?.removeListener(_sessionChanged);

      _generation++;
      _clearBytes();

      _session = session;
      _ownerState = session?.state;

      _api =
          widget.api ??
          (services == null
              ? null
              : TripMemoriesApi(services.api, services.session));

      _loading = false;
      _failed = false;

      session?.addListener(_sessionChanged);

      if (_authorized && _isPhoto) {
        _queueDownload();
      }
    }
  }

  void _clearBytes() {
    final bytes = _bytes;
    _bytes = null;

    if (bytes != null) {
      MemoryImage(bytes).evict();
    }
  }

  void _sessionChanged() {
    if (!mounted || _authorized) return;

    _generation++;

    setState(() {
      _clearBytes();
      _loading = false;
      _failed = false;
    });
  }

  @override
  void didUpdateWidget(MemoryThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);

    final changed =
        oldWidget.memory.id != widget.memory.id ||
        oldWidget.memory.updatedAtUtc != widget.memory.updatedAtUtc ||
        oldWidget.memory.media?.contentLength !=
            widget.memory.media?.contentLength ||
        oldWidget.memory.media?.contentType !=
            widget.memory.media?.contentType ||
        oldWidget.api != widget.api;

    if (!changed) return;

    _generation++;
    _clearBytes();

    if (widget.api != null) {
      _api = widget.api;
    }

    _loading = false;
    _failed = false;

    if (_authorized && _isPhoto) {
      _queueDownload();
    }
  }

  void _queueDownload() {
    if (!_authorized || !_isPhoto || _loading) {
      return;
    }

    final generation = ++_generation;

    final api = _api!;
    final memory = widget.memory;

    setState(() {
      _loading = true;
      _failed = false;
    });

    bool current() => mounted && generation == _generation && _authorized;

    Future<void> download() async {
      if (!current()) return;

      try {
        final bytes = await api.downloadMedia(memory.tripPlanId, memory);

        if (!current()) return;

        setState(() => _bytes = bytes);
      } catch (_) {
        if (current()) {
          setState(() => _failed = true);
        }
      } finally {
        if (current()) {
          setState(() => _loading = false);
        }
      }
    }

    _nextLane = !_nextLane;

    if (_nextLane) {
      _laneOne = _laneOne.then((_) => download());
    } else {
      _laneTwo = _laneTwo.then((_) => download());
    }
  }

  @override
  void dispose() {
    _generation++;
    _session?.removeListener(_sessionChanged);
    _clearBytes();
    super.dispose();
  }

  Widget _placeholder(IconData icon) {
    return Center(
      child: Icon(icon, color: AuthBlue.blue, size: widget.size * .42),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_authorized) {
      return SizedBox.square(
        dimension: widget.size,
        child: _placeholder(Icons.lock_outline),
      );
    }

    final bytes = _bytes;

    Widget content;

    if (_loading) {
      content = const Center(
        child: SizedBox.square(
          dimension: 20,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: AuthBlue.blue,
          ),
        ),
      );
    } else if (bytes != null) {
      content = Image.memory(
        bytes,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _placeholder(Icons.broken_image_outlined),
      );
    } else if (_isVideo) {
      content = _placeholder(Icons.play_circle_fill_rounded);
    } else if (_failed) {
      content = _placeholder(Icons.image_not_supported_outlined);
    } else {
      content = _placeholder(Icons.photo_album_outlined);
    }

    return Container(
      width: widget.size,
      height: widget.size,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF4FF),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AuthBlue.gold, width: 1.3),
      ),
      child: ClipRRect(borderRadius: BorderRadius.circular(11), child: content),
    );
  }
}
