import 'package:flutter/widgets.dart';
import 'package:wayhunter_mobile/core/auth/session_controller.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/services/device_interfaces.dart';
import 'package:wayhunter_mobile/features/memories/data/trip_memory_create_recovery.dart';
import 'package:wayhunter_mobile/features/traveller/active_trip/data/current_trip_session_discovery.dart';
import 'package:wayhunter_mobile/features/traveller/active_trip/data/trip_recovery_store.dart';
import 'package:wayhunter_mobile/features/traveller/planning/data/ai_trip_generator.dart';

class FoundationServices extends InheritedWidget {
  const FoundationServices({
    super.key,
    required this.api,
    required this.session,
    this.permissions = const UnavailableDeviceServices(),
    this.location = const UnavailableDeviceServices(),
    this.maps = const UnavailableDeviceServices(),
    this.capture = const UnavailableDeviceServices(),
    this.uploads = const UnavailableDeviceServices(),
    this.tripRecovery,
    this.memoryRecovery,
    this.tripSessionDiscovery,
    this.aiTripGenerationSource = const PreviewAiTripGenerationSource(),
    this.enableHomeDashboardReads = false,
    this.enableLocalWalletWrites = false,
    required super.child,
  });

  final ApiClient api;
  final SessionController session;
  final DevicePermissions permissions;
  final CurrentLocation location;
  final MapProvider maps;
  final LiveMediaCapture capture;
  final MediaUploadMonitor uploads;
  final TripRecoveryStore? tripRecovery;
  final MemoryCreateRecoveryStore? memoryRecovery;
  final CurrentTripSessionDiscovery? tripSessionDiscovery;
  final AiTripGenerationSource aiTripGenerationSource;
  final bool enableHomeDashboardReads;
  final bool enableLocalWalletWrites;

  static FoundationServices of(BuildContext context) {
    final services = context
        .dependOnInheritedWidgetOfExactType<FoundationServices>();
    if (services == null) {
      throw StateError('Foundation services are not configured.');
    }
    return services;
  }

  @override
  bool updateShouldNotify(FoundationServices oldWidget) =>
      api != oldWidget.api ||
      session != oldWidget.session ||
      permissions != oldWidget.permissions ||
      location != oldWidget.location ||
      maps != oldWidget.maps ||
      capture != oldWidget.capture ||
      uploads != oldWidget.uploads ||
      tripRecovery != oldWidget.tripRecovery ||
      memoryRecovery != oldWidget.memoryRecovery ||
      tripSessionDiscovery != oldWidget.tripSessionDiscovery ||
      aiTripGenerationSource != oldWidget.aiTripGenerationSource ||
      enableHomeDashboardReads != oldWidget.enableHomeDashboardReads ||
      enableLocalWalletWrites != oldWidget.enableLocalWalletWrites;
}
