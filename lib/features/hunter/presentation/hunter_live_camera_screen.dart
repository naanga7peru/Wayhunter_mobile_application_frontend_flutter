import 'dart:async';
import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

class HunterLiveCameraScreen extends StatefulWidget {
  const HunterLiveCameraScreen({
    super.key,
    required this.videoMode,
    this.purpleTheme = false,
    this.screenLabel = 'LOCATION HUNTER',
  });
  final bool videoMode;
  final bool purpleTheme;
  final String screenLabel;
  @override
  State<HunterLiveCameraScreen> createState() => _HunterLiveCameraScreenState();
}

class _HunterLiveCameraScreenState extends State<HunterLiveCameraScreen> {
  CameraController? _controller;
  List<CameraDescription> _cameras = const [];
  int _index = 0;
  Timer? _timer;
  int _seconds = 0;
  bool _recording = false;
  bool _busy = true;
  String? _error;
  String? _capturedPath;
  VideoPlayerController? _videoPreview;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    try {
      _cameras = await availableCameras();
      if (_cameras.isEmpty) {
        throw CameraException('no_camera', 'No camera is available.');
      }
      final back = _cameras.indexWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
      );
      _index = back < 0 ? 0 : back;
      await _openCamera(_index);
    } on CameraException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.description ?? 'Camera access is unavailable.';
          _busy = false;
        });
      }
    } on Exception {
      if (mounted) {
        setState(() {
          _error = 'Camera access is unavailable. Check camera permission.';
          _busy = false;
        });
      }
    }
  }

  Future<void> _openCamera(int index) async {
    final old = _controller;
    _controller = null;
    await old?.dispose();
    final next = CameraController(
      _cameras[index],
      ResolutionPreset.high,
      enableAudio: false,
    );
    _controller = next;
    await next.initialize();
    if (mounted) {
      setState(() {
        _index = index;
        _busy = false;
        _error = null;
      });
    }
  }

  Future<void> _flip() async {
    if (_busy || _recording || _cameras.length < 2) return;
    setState(() => _busy = true);
    try {
      await _openCamera((_index + 1) % _cameras.length);
    } on CameraException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.description ?? 'Could not switch camera.';
          _busy = false;
        });
      }
    }
  }

  Future<void> _photo() async {
    final camera = _controller;
    if (_busy ||
        camera == null ||
        !camera.value.isInitialized ||
        camera.value.isTakingPicture) {
      return;
    }
    setState(() => _busy = true);
    try {
      final file = await camera.takePicture();
      await camera.dispose();
      _controller = null;
      if (mounted) {
        setState(() {
          _capturedPath = file.path;
          _busy = false;
        });
      }
    } on CameraException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.description ?? 'Could not take photo.';
          _busy = false;
        });
      }
    }
  }

  Future<void> _toggleRecording() async {
    final camera = _controller;
    if (_busy || camera == null || !camera.value.isInitialized) return;
    if (!_recording) {
      setState(() {
        _busy = true;
        _error = null;
      });
      try {
        await camera.startVideoRecording();
        _seconds = 0;
        _timer = Timer.periodic(const Duration(seconds: 1), (_) {
          if (mounted) setState(() => _seconds++);
        });
        if (mounted) {
          setState(() {
            _recording = true;
            _busy = false;
          });
        }
      } on CameraException catch (e) {
        if (mounted) {
          setState(() {
            _error = e.description ?? 'Could not start recording.';
            _busy = false;
          });
        }
      }
      return;
    }
    setState(() => _busy = true);
    _timer?.cancel();
    try {
      final file = await camera.stopVideoRecording();
      await camera.dispose();
      _controller = null;
      final preview = VideoPlayerController.file(File(file.path));
      _videoPreview = preview;
      await preview.initialize();
      if (mounted) {
        setState(() {
          _capturedPath = file.path;
          _recording = false;
          _busy = false;
        });
      }
    } on CameraException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.description ?? 'Could not save video.';
          _recording = false;
          _busy = false;
        });
      }
    }
  }

  Future<void> _retake() async {
    final oldPreview = _videoPreview;
    _videoPreview = null;
    await oldPreview?.dispose();
    if (!mounted) return;
    setState(() {
      _capturedPath = null;
      _busy = true;
      _error = null;
    });
    try {
      await _openCamera(_index);
    } on CameraException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.description ?? 'Could not reopen camera.';
          _busy = false;
        });
      }
    }
  }

  void _useCapture() {
    final path = _capturedPath;
    if (path != null) Navigator.of(context).pop(path);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _videoPreview?.dispose();
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final video = widget.videoMode;
    final background = widget.purpleTheme
        ? const Color(0xFF281747)
        : const Color(0xFF08294F);
    final accent = widget.purpleTheme
        ? const Color(0xFF8E5BD1)
        : const Color(0xFF1678B5);
    final cameraSurface = widget.purpleTheme
        ? const Color(0xFF170D2B)
        : const Color(0xFF04172E);
    if (_capturedPath != null) return _reviewCapture(video);
    final camera = _controller;
    return Scaffold(
      backgroundColor: background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  _action(Icons.close, () => Navigator.of(context).pop()),
                  const Spacer(),
                  _action(Icons.flip_camera_android_outlined, _flip),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                widget.screenLabel,
                style: TextStyle(
                  color: Color(0xFF9ED8FF),
                  letterSpacing: 2,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                video
                    ? 'Capture 360 Video'
                    : widget.screenLabel == 'GAME PLAYER'
                    ? 'Capture Proof Photo'
                    : 'Take Place Photo',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                  fontSize: 27,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                video
                    ? 'Step 1 of 2 - Rotate slowly and record a complete view.'
                    : widget.screenLabel == 'GAME CREATOR'
                    ? 'Capture a live cover photo for your challenge.'
                    : widget.screenLabel == 'GAME PLAYER'
                    ? 'Find the place using the clue and capture a live photo.'
                    : 'Step 2 of 2 - Capture a clear live photo.',
                style: const TextStyle(color: Color(0xFFD7EDFF), fontSize: 15),
              ),
              if (video) ...[
                const SizedBox(height: 12),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    color: Color(0xFF17466F),
                    borderRadius: BorderRadius.all(Radius.circular(14)),
                  ),
                  child: Padding(
                    padding: EdgeInsets.all(12),
                    child: Text(
                      'Keep the place in view and rotate steadily.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: ColoredBox(
                    color: cameraSurface,
                    child: _busy && camera == null
                        ? const Center(
                            child: CircularProgressIndicator(
                              color: Colors.white,
                            ),
                          )
                        : camera != null && camera.value.isInitialized
                        ? Stack(
                            fit: StackFit.expand,
                            children: [
                              CameraPreview(camera),
                              const IgnorePointer(
                                child: CustomPaint(
                                  painter: _CameraGridPainter(),
                                ),
                              ),
                              Center(
                                child: Container(
                                  width: 82,
                                  height: 82,
                                  decoration: BoxDecoration(
                                    border: Border.all(
                                      color: Colors.white,
                                      width: 2,
                                    ),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                              ),
                            ],
                          )
                        : Center(
                            child: Padding(
                              padding: const EdgeInsets.all(20),
                              child: Text(
                                _error ?? 'Opening camera...',
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: Colors.white),
                              ),
                            ),
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                _recording
                    ? 'REC  ${(_seconds ~/ 60).toString().padLeft(2, '0')}:${(_seconds % 60).toString().padLeft(2, '0')}'
                    : _error ??
                          (video
                              ? 'Ready to record - live camera only'
                              : 'Ready to capture - live camera only'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Center(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(230, 54),
                  ),
                  onPressed: _busy || camera == null
                      ? null
                      : video
                      ? _toggleRecording
                      : _photo,
                  icon: Icon(
                    video
                        ? (_recording ? Icons.stop : Icons.fiber_manual_record)
                        : Icons.camera_alt_outlined,
                  ),
                  label: Text(
                    video
                        ? (_recording ? 'Stop recording' : 'Start recording')
                        : 'Take photo',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _reviewCapture(bool video) => Scaffold(
    backgroundColor: widget.purpleTheme
        ? const Color(0xFF281747)
        : const Color(0xFF08294F),
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                _action(Icons.close, () => Navigator.of(context).pop()),
                const Spacer(),
                _action(Icons.flip_camera_android_outlined, _retake),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              widget.screenLabel,
              style: TextStyle(
                color: Color(0xFF9ED8FF),
                letterSpacing: 2,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              video
                  ? 'Review 360 Video'
                  : widget.screenLabel == 'GAME CREATOR'
                  ? 'Review cover photo'
                  : widget.screenLabel == 'GAME PLAYER'
                  ? 'Review Proof Photo'
                  : 'Review Place Photo',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
                fontSize: 27,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              video
                  ? 'Check your recording before adding a photo.'
                  : widget.screenLabel == 'GAME CREATOR'
                  ? 'Use this photo as the game cover.'
                  : widget.screenLabel == 'GAME PLAYER'
                  ? 'Check this live photo before submitting stage proof.'
                  : 'Use this live photo as evidence.',
              style: const TextStyle(color: Color(0xFFD7EDFF), fontSize: 15),
            ),
            if (video) ...[
              const SizedBox(height: 12),
              const DecoratedBox(
                decoration: BoxDecoration(
                  color: Color(0xFF17466F),
                  borderRadius: BorderRadius.all(Radius.circular(14)),
                ),
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: Text(
                    'Hunter evidence - Step 1 of 2',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: ColoredBox(
                  color: widget.purpleTheme
                      ? const Color(0xFF170D2B)
                      : const Color(0xFF04172E),
                  child: video
                      ? _videoReview()
                      : Image.file(File(_capturedPath!), fit: BoxFit.contain),
                ),
              ),
            ),
            const SizedBox(height: 14),
            if (video)
              Text(
                'Video captured - ${_seconds}s',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              )
            else
              const SizedBox(height: 22),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: BorderSide(
                        color: widget.purpleTheme
                            ? const Color(0xFFCAB1EB)
                            : const Color(0xFF8EC9F0),
                      ),
                      minimumSize: const Size.fromHeight(52),
                    ),
                    onPressed: _retake,
                    icon: const Icon(Icons.replay),
                    label: Text(video ? 'Record again' : 'Retake'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: widget.purpleTheme
                          ? const Color(0xFF8E5BD1)
                          : const Color(0xFF1678B5),
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(52),
                    ),
                    onPressed: _useCapture,
                    icon: const Icon(Icons.check),
                    label: Text(video ? 'Use video' : 'Use photo'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );

  Widget _videoReview() {
    final preview = _videoPreview;
    if (preview == null || !preview.value.isInitialized) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.white),
      );
    }
    return Stack(
      alignment: Alignment.center,
      children: [
        Center(
          child: AspectRatio(
            aspectRatio: preview.value.aspectRatio,
            child: VideoPlayer(preview),
          ),
        ),
        IconButton.filledTonal(
          style: IconButton.styleFrom(
            backgroundColor: const Color(0xCC08294F),
            foregroundColor: Colors.white,
          ),
          iconSize: 48,
          onPressed: () => setState(
            () => preview.value.isPlaying ? preview.pause() : preview.play(),
          ),
          icon: Icon(
            preview.value.isPlaying ? Icons.pause_circle : Icons.play_circle,
          ),
        ),
      ],
    );
  }

  Widget _action(IconData icon, VoidCallback onPressed) =>
      IconButton.filledTonal(
        style: IconButton.styleFrom(
          backgroundColor: widget.purpleTheme
              ? const Color(0xFF513875)
              : const Color(0xFF17466F),
          foregroundColor: Colors.white,
          side: BorderSide(
            color: widget.purpleTheme
                ? const Color(0xFFCAB1EB)
                : const Color(0xFF6EA6CE),
          ),
        ),
        onPressed: onPressed,
        icon: Icon(icon),
      );
}

class _CameraGridPainter extends CustomPainter {
  const _CameraGridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: .3)
      ..strokeWidth = 1;
    for (var i = 1; i < 3; i++) {
      final x = size.width * i / 3;
      final y = size.height * i / 3;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _CameraGridPainter oldDelegate) => false;
}
