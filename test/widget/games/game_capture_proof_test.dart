import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wayhunter_mobile/features/games/data/game_attempt_adapter.dart';
import 'package:wayhunter_mobile/features/games/domain/game_attempt_recovery.dart';
import 'package:wayhunter_mobile/features/games/domain/games_reader.dart';
import 'package:wayhunter_mobile/features/games/presentation/game_read_screens.dart';

void main() {
  testWidgets('active attempt shows server clue and live capture action', (
    tester,
  ) async {
    final now = DateTime.now().toUtc();
    const reference = GameAttemptPreviewArgs(
      'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee',
      attemptId: '11111111-2222-3333-4444-555555555555',
    );
    final reader = _Reader(
      attempt: (
        id: reference.attemptId!,
        gameId: reference.gameId,
        startedAt: now.subtract(const Duration(minutes: 3)),
        deadline: now.add(const Duration(minutes: 12)),
        status: GameAttemptStatus.inProgress,
        isVerifiedWinner: false,
        rewardCoins: null,
        currentStepNumber: 2,
        totalSteps: 3,
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: GameAttemptPreviewScreen(
          reference: reference,
          adapter: GameAttemptAdapter(reader),
          readCurrentStage: (_) async => (
            attemptId: reference.attemptId!,
            gameId: reference.gameId,
            currentStepNumber: 2,
            totalSteps: 3,
            progressStatus: 'InProgress',
            deadline: now.add(const Duration(minutes: 12)),
            textHints: ['Look beside the old fort.'],
            hasPhotoHint: false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Capture Proof'), findsOneWidget);
    expect(find.text('Stage 2 of 3'), findsOneWidget);
    expect(find.text('Look beside the old fort.'), findsOneWidget);
    expect(find.text('Capture live photo'), findsOneWidget);
    expect(find.text('Submit Proof'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Submit Proof'),
          )
          .onPressed,
      isNull,
    );
    expect(find.text('Proof submission is not available yet'), findsOneWidget);
  });
}

class _Reader implements GamesReader {
  _Reader({required this.attempt});

  final MyGameAttempt attempt;

  @override
  Future<List<PublicGame>> readGames({String? district}) async => const [];

  @override
  Future<PublicGameDetails?> readGame(String id) async => null;

  @override
  Future<List<MyGameAttempt>> readMyAttempts() async => [attempt];

  @override
  Future<List<CreatedGameSummary>> readMyGames() async => const [];
}
