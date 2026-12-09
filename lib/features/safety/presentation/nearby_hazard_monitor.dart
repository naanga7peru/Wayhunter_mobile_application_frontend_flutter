import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:wayhunter_mobile/app/bootstrap/foundation_services.dart';
import 'package:wayhunter_mobile/core/auth/session_controller.dart';
import 'package:wayhunter_mobile/core/services/device_interfaces.dart';
import 'package:wayhunter_mobile/features/safety/data/nearby_hazards_api.dart';

/// Foreground-only, low-frequency proximity monitor. No background delivery.
class NearbyHazardMonitor extends StatefulWidget {
  const NearbyHazardMonitor({super.key, required this.child});
  final Widget child;
  @override
  State<NearbyHazardMonitor> createState() => _NearbyHazardMonitorState();
}

class _NearbyHazardMonitorState extends State<NearbyHazardMonitor>
    with WidgetsBindingObserver {
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(resetOnError: false),
  );
  Timer? _timer;
  bool _busy = false;
  bool _foreground = true;
  NearbyHazard? _alert;
  bool _expanded = false;
  String? _owner;
  final _inside = <String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(
      const Duration(seconds: 90),
      (_) => unawaited(_check()),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_check()));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) unawaited(_check());
  }

  Future<void> _check() async {
    if (!mounted || !_foreground || _busy) return;
    final services = FoundationServices.of(context);
    final session = services.session;
    final owner = session.state.user?.id;
    if (session.state.status != SessionStatus.authenticated || owner == null) {
      _inside.clear();
      _owner = null;
      if (_alert != null) setState(() => _alert = null);
      return;
    }
    if (_owner != owner) {
      _inside.clear();
      _owner = owner;
    }
    _busy = true;
    try {
      if (await services.permissions.check(DevicePermission.location) !=
          DevicePermissionStatus.granted) {
        return;
      }
      final sample = await services.location.read();
      if (!sample.latitude.isFinite ||
          !sample.longitude.isFinite ||
          sample.latitude.abs() > 90 ||
          sample.longitude.abs() > 180) {
        return;
      }
      final hazards = await NearbyHazardsApi(
        services.api,
      ).search(sample.latitude, sample.longitude);
      if (!mounted || session.state.user?.id != owner) return;
      final current = hazards.map((h) => h.id).toSet();
      for (final left in _inside.difference(current)) {
        _inside.remove(left);
        await _storage.write(
          key: 'wayhunter.nearby-hazard.$owner.$left',
          value: 'outside:${DateTime.now().toUtc().toIso8601String()}',
        );
      }
      for (final hazard in hazards) {
        if (_inside.contains(hazard.id)) continue;
        final key = 'wayhunter.nearby-hazard.$owner.${hazard.id}';
        final previous = await _storage.read(key: key);
        if (previous == 'inside') {
          _inside.add(hazard.id);
          continue;
        }
        if (previous?.startsWith('outside:') == true) {
          final leftAt = DateTime.tryParse(previous!.substring(8));
          if (leftAt != null &&
              DateTime.now().toUtc().difference(leftAt) <
                  const Duration(minutes: 10)) {
            _inside.add(hazard.id);
            await _storage.write(key: key, value: 'inside');
            continue;
          }
        }
        _inside.add(hazard.id);
        await _storage.write(key: key, value: 'inside');
        if (mounted) {
          setState(() {
            _alert = hazard;
            _expanded = false;
          });
        }
        break;
      }
      if (_alert != null && !current.contains(_alert!.id)) {
        setState(() => _alert = null);
      }
    } catch (_) {
      // Connectivity and GPS failures do not clear the last known inside state.
    } finally {
      _busy = false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      widget.child,
      if (_alert case final hazard?)
        Positioned(
          top: 38,
          left: 16,
          right: 16,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Material(
              color: const Color(0xFF8B281E),
              elevation: 10,
              borderRadius: BorderRadius.circular(14),
              child: ListTile(
                textColor: Colors.white,
                iconColor: Colors.white,
                leading: const Icon(Icons.warning_amber_rounded),
                title: const Text('Hazard Ahead!'),
                onTap: () => setState(() => _expanded = !_expanded),
                subtitle: Text(
                  'A verified hazard has been reported near your current location. Proceed with caution.\n'
                  '${hazard.distanceMeters.round()} m away · ${hazard.description ?? 'Verified hazard'}\n'
                  '${hazard.latitude.toStringAsFixed(5)}, ${hazard.longitude.toStringAsFixed(5)}'
                  '${_expanded ? '\nPhoto captured: ${hazard.capturedAt.toLocal()}' : '\nTap for details'}',
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(() => _alert = null),
                ),
              ),
            ),
          ),
        ),
    ],
  );
}
