import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lichess_mobile/src/model/practice/tactical_drill.dart';

import '../../test_container.dart';

void main() {
  group('kBuiltInTacticalDrills', () {
    test('contains 24 drills across all 7 motifs, both colors, and all difficulty levels', () {
      expect(kBuiltInTacticalDrills, hasLength(24));
      expect(kBuiltInTacticalDrills.where((d) => d.motif == TacticalMotif.pin), hasLength(4));
      expect(kBuiltInTacticalDrills.where((d) => d.motif == TacticalMotif.fork), hasLength(4));
      expect(kBuiltInTacticalDrills.where((d) => d.motif == TacticalMotif.skewer), hasLength(3));
      expect(kBuiltInTacticalDrills.where((d) => d.motif == TacticalMotif.mateInOne), hasLength(4));
      expect(
        kBuiltInTacticalDrills.where((d) => d.motif == TacticalMotif.backRankMate),
        hasLength(3),
      );
      expect(
        kBuiltInTacticalDrills.where((d) => d.motif == TacticalMotif.discoveredAttack),
        hasLength(3),
      );
      expect(
        kBuiltInTacticalDrills.where((d) => d.motif == TacticalMotif.deflection),
        hasLength(3),
      );
      expect(kBuiltInTacticalDrills.where((d) => d.toPosition().turn == Side.white), isNotEmpty);
      expect(kBuiltInTacticalDrills.where((d) => d.toPosition().turn == Side.black), isNotEmpty);
      for (final difficulty in DrillDifficulty.values) {
        expect(kBuiltInTacticalDrills.where((d) => d.difficulty == difficulty), isNotEmpty);
      }
    });

    test('all built-in drills have valid FENs and legal full move sequences', () {
      for (final drill in kBuiltInTacticalDrills) {
        Position position = drill.toPosition();
        expect(drill.moves, isNotEmpty, reason: '${drill.id} must define at least one move');
        for (final uci in drill.moves) {
          final move = Move.parse(uci);
          expect(move, isNotNull, reason: '${drill.id} has unparseable UCI $uci');
          expect(
            position.isLegal(move!),
            isTrue,
            reason: '${drill.id} move $uci is illegal in ${position.fen}',
          );
          position = position.playUnchecked(move);
        }
      }
    });
  });

  group('TacticalDrillProgress', () {
    test('tracks solved IDs, streak, best streak, and accuracy', () async {
      final container = await makeContainer();
      final notifier = container.read(tacticalDrillProgressProvider.notifier);

      expect(container.read(tacticalDrillProgressProvider).solvedIds, isEmpty);
      expect(container.read(tacticalDrillProgressProvider).accuracyPercent, 0.0);

      await notifier.recordCorrect('pin_1');
      await notifier.recordCorrect('fork_1');
      var progress = container.read(tacticalDrillProgressProvider);
      expect(progress.solvedIds, {'pin_1', 'fork_1'});
      expect(progress.currentStreak, 2);
      expect(progress.bestStreak, 2);
      expect(progress.accuracyPercent, 100.0);

      await notifier.recordMistake('skewer_1');
      progress = container.read(tacticalDrillProgressProvider);
      expect(progress.currentStreak, 0);
      expect(progress.bestStreak, 2);
      expect(progress.attempts, 3);
      expect(progress.correctAttempts, 2);

      await notifier.reset();
      progress = container.read(tacticalDrillProgressProvider);
      expect(progress.solvedIds, isEmpty);
      expect(progress.attempts, 0);
      expect(progress.bestStreak, 0);
    });
  });

  group('parseCustomDrillInput', () {
    test('parses valid FEN string into free-exploration drill', () {
      const fen = '4k3/3n4/8/8/8/8/8/4KB2 w - - 0 1';
      final result = parseCustomDrillInput(fen);
      expect(result, isA<CustomDrillParsed>());
      final parsed = result as CustomDrillParsed;
      expect(parsed.drill.fen, fen);
      expect(parsed.drill.solutionUci, isNull);
      expect(parsed.drill.moves, isEmpty);
    });

    test('parses multi-move PGN with FEN header', () {
      const pgn =
          '[Event "Deflection Mate"]\n'
          '[FEN "6k1/5ppp/5q2/8/8/8/3Q1PPP/3R2K1 w - - 0 1"]\n\n'
          '1. Qd8+ Qxd8 2. Rxd8#';
      final result = parseCustomDrillInput(pgn);
      expect(result, isA<CustomDrillParsed>());
      final parsed = result as CustomDrillParsed;
      expect(parsed.drill.title, 'Deflection Mate');
      expect(parsed.drill.moves, ['d2d8', 'f6d8', 'd1d8']);
      expect(parsed.drill.isMultiMove, isTrue);
      expect(parsed.drill.pgn, pgn);
    });

    test('parses valid PGN with FEN header and no moves', () {
      const pgn = '[FEN "4k3/8/4q3/8/8/8/8/3R2K1 w - - 0 1"]';
      final result = parseCustomDrillInput(pgn);
      expect(result, isA<CustomDrillParsed>());
      final parsed = result as CustomDrillParsed;
      expect(parsed.drill.fen, '4k3/8/4q3/8/8/8/8/3R2K1 w - - 0 1');
      expect(parsed.drill.solutionUci, isNull);
    });

    test('rejects empty input and arbitrary prose', () {
      expect(parseCustomDrillInput('   '), isA<CustomDrillParseError>());
      expect(parseCustomDrillInput('not a fen or pgn at all'), isA<CustomDrillParseError>());
    });
  });
}
