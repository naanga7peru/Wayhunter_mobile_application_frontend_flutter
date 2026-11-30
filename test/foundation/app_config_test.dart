import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wayhunter_mobile/app/bootstrap/bootstrap.dart';
import 'package:wayhunter_mobile/core/configuration/release_feature_policy.dart';

void main() {
  group('release build configuration', () {
    test(
      'requires an explicit staging or production environment and HTTPS URL',
      () {
        for (final (environment, url) in <(String, String)>[
          ('', 'https://api.example.test'),
          ('development', 'https://api.example.test'),
          ('staging', ''),
          ('production', 'http://api.example.test'),
          ('production', 'not a URL'),
        ]) {
          final config = AppConfig.forBuild(
            configuredEnvironment: environment,
            configuredApiBaseUrl: url,
            releaseBuild: true,
          );
          expect(
            config.configurationError,
            AppConfig.releaseConfigurationError,
          );
        }
      },
    );

    test(
      'accepts explicitly configured staging and production HTTPS origins',
      () {
        for (final environment in ['staging', 'production']) {
          final config = AppConfig.forBuild(
            configuredEnvironment: environment,
            configuredApiBaseUrl: 'https://api.example.test',
            releaseBuild: true,
          );
          expect(config.configurationError, isNull);
          expect(config.environmentLabel, environment);
          expect(config.apiBaseUrl?.scheme, 'https');
        }
      },
    );

    test('release builds safely disable approval-dependent app features', () {
      final config = AppConfig.forBuild(
        configuredEnvironment: 'production',
        configuredApiBaseUrl: 'https://api.example.test',
        releaseBuild: true,
        tripSessionDiscoveryRequested: true,
        liveAiTripGenerationRequested: true,
        homeDashboardReadsRequested: true,
      );
      expect(config.configurationError, isNull);
      expect(config.enableTripSessionDiscovery, isFalse);
      expect(config.enableLiveAiTripGeneration, isFalse);
      expect(config.enableHomeDashboardReads, isFalse);
    });

    test(
      'debug development and explicitly approved staging opts stay unchanged',
      () {
        final development = AppConfig.forBuild(
          configuredEnvironment: 'unrecognized',
          configuredApiBaseUrl: 'http://localhost:7056',
          releaseBuild: false,
        );
        expect(development.configurationError, isNull);
        expect(development.environmentLabel, 'development');
        expect(development.apiBaseUrl, isNull);

        final staging = AppConfig.forBuild(
          configuredEnvironment: 'staging',
          configuredApiBaseUrl: 'https://staging.example.test',
          releaseBuild: false,
          tripSessionDiscoveryRequested: true,
          liveAiTripGenerationRequested: true,
          homeDashboardReadsRequested: true,
        );
        expect(staging.configurationError, isNull);
        expect(staging.enableTripSessionDiscovery, isTrue);
        expect(staging.enableLiveAiTripGeneration, isTrue);
        expect(staging.enableHomeDashboardReads, isTrue);
      },
    );

    test(
      'release feature policy rejects requests but preserves debug opt-in',
      () {
        expect(
          releaseFeatureEnabled(releaseBuild: true, requested: true),
          isFalse,
        );
        expect(
          releaseFeatureEnabled(releaseBuild: true, requested: false),
          isFalse,
        );
        expect(
          releaseFeatureEnabled(releaseBuild: false, requested: true),
          isTrue,
        );
      },
    );

    testWidgets('configuration failure screen shows no endpoint or secret', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(home: ReleaseConfigurationScreen()),
      );
      expect(find.text(AppConfig.releaseConfigurationError), findsOneWidget);
      expect(find.textContaining('https://'), findsNothing);
    });
  });
}
