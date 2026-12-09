import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:wayhunter_mobile/app/bootstrap/foundation_services.dart';
import 'package:wayhunter_mobile/app/wayhunter_app.dart';
import 'package:wayhunter_mobile/core/auth/session_controller.dart';
import 'package:wayhunter_mobile/core/configuration/release_feature_policy.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/network/api_http_client.dart';
import 'package:wayhunter_mobile/core/network/package_http_transport.dart';
import 'package:wayhunter_mobile/core/services/android_location_services.dart';
import 'package:wayhunter_mobile/core/services/android_map_provider.dart';
import 'package:wayhunter_mobile/core/services/device_interfaces.dart';
import 'package:wayhunter_mobile/core/storage/android_credential_store.dart';
import 'package:wayhunter_mobile/core/storage/credential_store.dart';
import 'package:wayhunter_mobile/features/memories/data/trip_memory_create_recovery.dart';
import 'package:wayhunter_mobile/features/traveller/active_trip/data/current_trip_session_discovery.dart';
import 'package:wayhunter_mobile/features/traveller/active_trip/data/trip_recovery_store.dart';
import 'package:wayhunter_mobile/features/traveller/planning/data/ai_trip_generator.dart';

class AppConfig {
  const AppConfig({
    this.environmentLabel = 'development',
    this.apiBaseUrl,
    this.allowEmulatorHttp = false,
    this.enableLocalWalletWrites = false,
    this.enableTripSessionDiscovery = false,
    this.enableLiveAiTripGeneration = false,
    this.enableHomeDashboardReads = false,
    this.configurationError,
  });

  static const _configuredEnvironment = String.fromEnvironment('WAYHUNTER_ENV');

  factory AppConfig.fromEnvironment() {
    const label = _configuredEnvironment;
    const apiUrl = String.fromEnvironment('WAYHUNTER_API_BASE_URL');
    return AppConfig.forBuild(
      configuredEnvironment: label,
      configuredApiBaseUrl: apiUrl,
      releaseBuild: kReleaseMode,
      debugBuild: kDebugMode,
      localWalletWritesRequested: const bool.fromEnvironment(
        'WAYHUNTER_ENABLE_LOCAL_WALLET_WRITES',
      ),
      emulatorHttpRequested: const bool.fromEnvironment(
        'WAYHUNTER_ALLOW_EMULATOR_HTTP',
      ),
      tripSessionDiscoveryRequested: const bool.fromEnvironment(
        'WAYHUNTER_ENABLE_TRIP_SESSION_DISCOVERY',
      ),
      liveAiTripGenerationRequested: const bool.fromEnvironment(
        'WAYHUNTER_ENABLE_LIVE_AI_TRIP_GENERATION',
      ),
      homeDashboardReadsRequested: const bool.fromEnvironment(
        'WAYHUNTER_ENABLE_HOME_DASHBOARD_READS',
      ),
    );
  }

  factory AppConfig.forBuild({
    required String configuredEnvironment,
    required String configuredApiBaseUrl,
    required bool releaseBuild,
    bool debugBuild = false,
    bool emulatorHttpRequested = false,
    bool localWalletWritesRequested = false,
    bool tripSessionDiscoveryRequested = false,
    bool liveAiTripGenerationRequested = false,
    bool homeDashboardReadsRequested = false,
  }) {
    final allowEmulatorHttp =
        debugBuild &&
        !releaseBuild &&
        configuredEnvironment == 'development' &&
        emulatorHttpRequested;
    final baseUrl = ApiClient.validatedBaseUrl(
      Uri.tryParse(configuredApiBaseUrl),
      allowEmulatorHttp: allowEmulatorHttp,
    );
    final environment = switch (configuredEnvironment) {
      'development' || 'staging' || 'production' => configuredEnvironment,
      _ => 'development',
    };
    final releaseConfigInvalid =
        releaseBuild &&
        (!{'staging', 'production'}.contains(configuredEnvironment) ||
            baseUrl == null);
    return AppConfig(
      environmentLabel: environment,
      apiBaseUrl: baseUrl,
      allowEmulatorHttp: allowEmulatorHttp && baseUrl?.scheme == 'http',
      enableLocalWalletWrites:
          debugBuild &&
          !releaseBuild &&
          configuredEnvironment == 'development' &&
          baseUrl != null &&
          ((allowEmulatorHttp && baseUrl.scheme == 'http') ||
              (localWalletWritesRequested &&
                  baseUrl.scheme == 'https' &&
                  const {
                    'localhost',
                    '127.0.0.1',
                    '10.0.2.2',
                    '::1',
                  }.contains(baseUrl.host))),
      enableTripSessionDiscovery: releaseFeatureEnabled(
        releaseBuild: releaseBuild,
        requested: tripSessionDiscoveryRequested,
      ),
      enableLiveAiTripGeneration: releaseFeatureEnabled(
        releaseBuild: releaseBuild,
        requested: liveAiTripGenerationRequested,
      ),
      enableHomeDashboardReads: releaseFeatureEnabled(
        releaseBuild: releaseBuild,
        requested: homeDashboardReadsRequested,
      ),
      configurationError: releaseConfigInvalid
          ? releaseConfigurationError
          : null,
    );
  }

  static const releaseConfigurationError =
      'This release needs an explicitly selected staging or production '
      'environment and an approved HTTPS backend URL.';

  final String environmentLabel;
  final Uri? apiBaseUrl;
  final bool allowEmulatorHttp;
  final bool enableLocalWalletWrites;
  final bool enableTripSessionDiscovery;
  final bool enableLiveAiTripGeneration;
  final bool enableHomeDashboardReads;
  final String? configurationError;
}

void bootstrap() {
  WidgetsFlutterBinding.ensureInitialized();
  final config = AppConfig.fromEnvironment();
  runApp(
    config.configurationError == null
        ? _FoundationRoot(config: config)
        : const ReleaseConfigurationScreen(),
  );
}

class ReleaseConfigurationScreen extends StatelessWidget {
  const ReleaseConfigurationScreen({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    home: Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              AppConfig.releaseConfigurationError,
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    ),
  );
}

class _FoundationRoot extends StatefulWidget {
  const _FoundationRoot({required this.config});

  final AppConfig config;

  @override
  State<_FoundationRoot> createState() => _FoundationRootState();
}

class _FoundationRootState extends State<_FoundationRoot> {
  late final _locationServices =
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? const AndroidLocationServices()
      : null;
  late final http.Client _http = createApiHttpClient(
    isDebug: kDebugMode,
    environment: AppConfig._configuredEnvironment,
    apiBaseUrl: widget.config.apiBaseUrl,
    certificateDerBase64: kDebugMode
        ? const String.fromEnvironment('WAYHUNTER_LOCAL_HTTPS_CERT_DER_BASE64')
        : '',
  );
  late final String? _storageNamespace =
      _locationServices != null && widget.config.apiBaseUrl != null
      ? base64Url.encode(
          utf8.encode(
            '${widget.config.environmentLabel}|${widget.config.apiBaseUrl}',
          ),
        )
      : null;
  late final TripRecoveryStore? _tripRecovery = _storageNamespace == null
      ? null
      : SecureTripRecoveryStore(_storageNamespace);
  late final MemoryCreateRecoveryStore? _memoryRecovery =
      _storageNamespace == null
      ? null
      : SecureMemoryCreateRecoveryStore(_storageNamespace);
  late final SessionController _session = SessionController(_credentialStore());
  late final ApiClient _api = ApiClient(
    baseUrl: widget.config.apiBaseUrl,
    allowEmulatorHttp: widget.config.allowEmulatorHttp,
    transport: PackageHttpTransport(_http),
    tokens: _session,
    captureUnauthorizedHandler: _session.captureUnauthorizedHandler,
  );
  late final CurrentTripSessionDiscovery? _tripSessionDiscovery =
      widget.config.enableTripSessionDiscovery
      ? HttpCurrentTripSessionDiscovery(_api)
      : null;
  late final AiTripGenerationSource _aiTripGenerationSource =
      widget.config.enableLiveAiTripGeneration
      ? HttpAiTripGenerationSource(_api, _session)
      : const PreviewAiTripGenerationSource();

  CredentialStore _credentialStore() {
    final namespace = _storageNamespace;
    return namespace == null
        ? const UnavailableCredentialStore()
        : AndroidCredentialStore(namespace: namespace);
  }

  @override
  Widget build(BuildContext context) => FoundationServices(
    api: _api,
    session: _session,
    permissions: _locationServices ?? const UnavailableDeviceServices(),
    location: _locationServices ?? const UnavailableDeviceServices(),
    maps: const AndroidMapProvider(),
    tripRecovery: _tripRecovery,
    memoryRecovery: _memoryRecovery,
    tripSessionDiscovery: _tripSessionDiscovery,
    aiTripGenerationSource: _aiTripGenerationSource,
    enableHomeDashboardReads: widget.config.enableHomeDashboardReads,
    enableLocalWalletWrites: widget.config.enableLocalWalletWrites,
    child: WayhunterApp.authenticated(
      environmentLabel: widget.config.environmentLabel,
      apiConfigured: widget.config.apiBaseUrl != null,
    ),
  );

  @override
  void dispose() {
    _http.close();
    _session.dispose();
    super.dispose();
  }
}
