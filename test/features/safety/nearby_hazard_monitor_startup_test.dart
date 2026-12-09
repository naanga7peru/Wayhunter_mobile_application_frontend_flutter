import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wayhunter_mobile/app/bootstrap/foundation_services.dart';
import 'package:wayhunter_mobile/core/auth/session_controller.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/storage/credential_store.dart';
import 'package:wayhunter_mobile/features/safety/presentation/nearby_hazard_monitor.dart';

class _Store implements CredentialStore {
  @override
  Future<SessionCredential?> read() async => null;
  @override
  Future<void> write(SessionCredential credential) async {}
  @override
  Future<void> clear() async {}
}

class _Transport implements HttpTransport {
  @override
  Future<TransportResponse> send(TransportRequest request) async =>
      throw StateError('Signed-out startup must not request nearby hazards.');
}

void main() {
  testWidgets(
    'monitor starts once below MaterialApp Directionality and disposes',
    (tester) async {
      final session = SessionController(_Store());
      final api = ApiClient(
        baseUrl: Uri.https('example.invalid'),
        transport: _Transport(),
        tokens: session,
      );
      await tester.pumpWidget(
        FoundationServices(
          api: api,
          session: session,
          child: MaterialApp(
            builder: (context, child) =>
                NearbyHazardMonitor(child: child ?? const SizedBox.shrink()),
            home: const Scaffold(body: Text('Home')),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(NearbyHazardMonitor), findsOneWidget);
      expect(find.text('Home'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      expect(tester.takeException(), isNull);
      session.dispose();
    },
  );
}
