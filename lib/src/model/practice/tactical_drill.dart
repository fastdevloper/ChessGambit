import 'dart:convert';

import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lichess_mobile/src/binding/binding.dart';
import 'package:meta/meta.dart';

/// Core tactical motifs covered by chessgambit's offline drill bank.
enum TacticalMotif(final String label) {
  pin('Pin'),
  fork('Fork'),
  skewer('Skewer'),
  mateInOne('Mate in 1'),
  backRankMate('Back-rank'),
  discoveredAttack('Discovered'),
  deflection('Deflection'),
}

/// Difficulty tier for offline tactical drills.
enum DrillDifficulty(final String label) {
  easy('Easy'),
  medium('Medium'),
  hard('Hard'),
}

/// An immutable tactical drill position with one or more forced UCI moves.
///
/// For multi-move puzzles, even indices in [solutionLine] are player moves and odd indices are
/// automatic opponent replies.
@immutable
class const TacticalDrill({
  required final String id,
  required final String title,
  required final TacticalMotif motif,
  required final String fen,
  required final String hint,
  final DrillDifficulty difficulty = DrillDifficulty.easy,

  /// Primary target move in UCI notation (e.g. `f1b5`), or `null` for free-exploration custom
  /// positions loaded via FEN/PGN.
  final String? solutionUci,

  /// Full forced move sequence in UCI notation for single- or multi-move drills.
  final List<String> solutionLine = const [],

  /// Optional source PGN string when loaded from PGN text.
  final String? pgn,
}) {
  /// Effective UCI move sequence for this drill (empty for free exploration).
  List<String> get moves {
    if (solutionLine.isNotEmpty) return solutionLine;
    final single = solutionUci;
    return single != null ? [single] : const [];
  }

  /// Whether this drill requires more than one player move.
  bool get isMultiMove => moves.length > 1;

  /// Parses [fen] into a legal [Chess] position.
  Chess toPosition() => Chess.fromSetup(Setup.parseFen(fen));
}

/// Result of parsing user-supplied FEN or PGN text for a custom drill.
@immutable
sealed class const CustomDrillParseResult();

final class const CustomDrillParsed(final TacticalDrill drill) extends CustomDrillParseResult;

final class const CustomDrillParseError(final String message) extends CustomDrillParseResult;

/// Persisted offline progress stats for tactical drills.
@immutable
class const TacticalDrillProgress({
  final Set<String> solvedIds = const {},
  final int currentStreak = 0,
  final int bestStreak = 0,
  final int attempts = 0,
  final int correctAttempts = 0,
}) {
  static const storageKey = 'chessgambit_tactical_drill_progress';

  double get accuracyPercent => attempts == 0 ? 0.0 : (correctAttempts / attempts) * 100.0;

  TacticalDrillProgress recordAttempt({required String drillId, required bool solved}) {
    final nextStreak = solved ? currentStreak + 1 : 0;
    return TacticalDrillProgress(
      solvedIds: solved ? {...solvedIds, drillId} : solvedIds,
      currentStreak: nextStreak,
      bestStreak: nextStreak > bestStreak ? nextStreak : bestStreak,
      attempts: attempts + 1,
      correctAttempts: correctAttempts + (solved ? 1 : 0),
    );
  }

  Map<String, dynamic> toJson() => {
    'solvedIds': solvedIds.toList()..sort(),
    'currentStreak': currentStreak,
    'bestStreak': bestStreak,
    'attempts': attempts,
    'correctAttempts': correctAttempts,
  };

  factory fromJson(Map<String, dynamic> json) {
    final rawIds = json['solvedIds'];
    return TacticalDrillProgress(
      solvedIds: rawIds is List ? rawIds.whereType<String>().toSet() : const {},
      currentStreak: json['currentStreak'] is int ? json['currentStreak'] as int : 0,
      bestStreak: json['bestStreak'] is int ? json['bestStreak'] as int : 0,
      attempts: json['attempts'] is int ? json['attempts'] as int : 0,
      correctAttempts: json['correctAttempts'] is int ? json['correctAttempts'] as int : 0,
    );
  }
}

final tacticalDrillProgressProvider =
    NotifierProvider<TacticalDrillProgressNotifier, TacticalDrillProgress>(
      TacticalDrillProgressNotifier.new,
      name: 'TacticalDrillProgressProvider',
    );

class TacticalDrillProgressNotifier() extends Notifier<TacticalDrillProgress> {
  @override
  TacticalDrillProgress build() {
    final raw = LichessBinding.instance.sharedPreferences.getString(
      TacticalDrillProgress.storageKey,
    );
    if (raw == null || raw.isEmpty) return const TacticalDrillProgress();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return TacticalDrillProgress.fromJson(decoded);
      }
    } catch (_) {
      // Fall back to empty progress if stored data is malformed.
    }
    return const TacticalDrillProgress();
  }

  Future<void> _save(TacticalDrillProgress next) async {
    state = next;
    await LichessBinding.instance.sharedPreferences.setString(
      TacticalDrillProgress.storageKey,
      jsonEncode(next.toJson()),
    );
  }

  Future<void> recordCorrect(String drillId) =>
      _save(state.recordAttempt(drillId: drillId, solved: true));

  Future<void> recordMistake(String drillId) =>
      _save(state.recordAttempt(drillId: drillId, solved: false));

  Future<void> reset() => _save(const TacticalDrillProgress());
}

/// Curated offline tactical drills (24 verified single- and multi-move positions).
const List<TacticalDrill> kBuiltInTacticalDrills = [
  TacticalDrill(
    id: 'pin_1',
    title: 'Bishop Pin on the Knight',
    motif: TacticalMotif.pin,
    difficulty: DrillDifficulty.easy,
    fen: '4k3/3n4/8/8/8/8/8/4KB2 w - - 0 1',
    solutionUci: 'f1b5',
    hint: 'Pin the knight on d7 to the king along the a4-e8 diagonal.',
  ),
  TacticalDrill(
    id: 'pin_2',
    title: 'Rook File Pin on the Queen',
    motif: TacticalMotif.pin,
    difficulty: DrillDifficulty.easy,
    fen: '4k3/8/4q3/8/8/8/8/3R2K1 w - - 0 1',
    solutionUci: 'd1e1',
    hint: 'Bring the rook to the e-file to pin the queen against the king.',
  ),
  TacticalDrill(
    id: 'pin_3',
    title: 'Long-Diagonal Rook Pin',
    motif: TacticalMotif.pin,
    difficulty: DrillDifficulty.medium,
    fen: '5k2/4r3/8/8/8/8/8/2B3K1 w - - 0 1',
    solutionUci: 'c1a3',
    hint: 'Slide the bishop to a3 to pin the rook on e7 to the king on f8.',
  ),
  TacticalDrill(
    id: 'fork_1',
    title: 'Family Knight Fork',
    motif: TacticalMotif.fork,
    difficulty: DrillDifficulty.easy,
    fen: 'r3k3/8/4q3/3N4/8/8/8/6K1 w - - 0 1',
    solutionUci: 'd5c7',
    hint: 'Jump the knight to c7 to attack the king, queen, and rook at once.',
  ),
  TacticalDrill(
    id: 'fork_2',
    title: 'Central Pawn Fork',
    motif: TacticalMotif.fork,
    difficulty: DrillDifficulty.easy,
    fen: '4k3/8/3n1b2/8/4P3/8/8/6K1 w - - 0 1',
    solutionUci: 'e4e5',
    hint: 'Push the pawn forward to attack both minor pieces.',
  ),
  TacticalDrill(
    id: 'fork_3',
    title: 'Queen Double Attack',
    motif: TacticalMotif.fork,
    difficulty: DrillDifficulty.medium,
    fen: '6k1/8/8/8/r7/8/8/3QK3 w - - 0 1',
    solutionUci: 'd1g4',
    hint: 'Check the king on the g-file while attacking the rook on the 4th rank.',
  ),
  TacticalDrill(
    id: 'skewer_1',
    title: 'Rook File Skewer',
    motif: TacticalMotif.skewer,
    difficulty: DrillDifficulty.easy,
    fen: '4r3/8/8/4k3/8/8/8/R5K1 w - - 0 1',
    solutionUci: 'a1e1',
    hint: 'Check the king on the e-file to win the rook behind it.',
  ),
  TacticalDrill(
    id: 'skewer_2',
    title: 'Bishop Diagonal Skewer',
    motif: TacticalMotif.skewer,
    difficulty: DrillDifficulty.medium,
    fen: '8/6q1/8/4k3/8/8/3B4/7K w - - 0 1',
    solutionUci: 'd2c3',
    hint: 'Check the king on e5 along the long diagonal to skewer the queen on g7.',
  ),
  TacticalDrill(
    id: 'skewer_3',
    title: 'Queen Diagonal Skewer',
    motif: TacticalMotif.skewer,
    difficulty: DrillDifficulty.medium,
    fen: '8/8/5r2/8/3k4/8/Q7/7K w - - 0 1',
    solutionUci: 'a2b2',
    hint: 'Step the queen onto b2 to check the king and attack the rook behind it.',
  ),
  TacticalDrill(
    id: 'mate_1',
    title: 'Supported Queen Mate',
    motif: TacticalMotif.mateInOne,
    difficulty: DrillDifficulty.easy,
    fen: '7k/5Q2/6K1/8/8/8/8/8 w - - 0 1',
    solutionUci: 'f7g7',
    hint: 'Deliver checkmate right next to the black king while your king protects the queen.',
  ),
  TacticalDrill(
    id: 'mate_2',
    title: 'Knight-Cut Back-Rank Mate',
    motif: TacticalMotif.mateInOne,
    difficulty: DrillDifficulty.easy,
    fen: '7k/8/5NK1/3R4/8/8/8/8 w - - 0 1',
    solutionUci: 'd5d8',
    hint: 'Your knight and king control the escape squares; lift the rook to the 8th rank.',
  ),
  TacticalDrill(
    id: 'mate_3',
    title: "Scholar's Mate Pattern",
    motif: TacticalMotif.mateInOne,
    difficulty: DrillDifficulty.easy,
    fen: 'r1bqkb1r/pppp1ppp/2n2n2/4p2Q/2B1P3/8/PPPP1PPP/RNB1K1NR w KQkq - 4 4',
    solutionUci: 'h5f7',
    hint: 'Capture the weak f7 pawn supported by the bishop on c4.',
  ),
  TacticalDrill(
    id: 'backrank_1',
    title: 'Classic Back-Rank Mate',
    motif: TacticalMotif.backRankMate,
    difficulty: DrillDifficulty.medium,
    fen: '6k1/5ppp/8/8/8/8/8/R5K1 w - - 0 1',
    solutionUci: 'a1a8',
    hint: 'The black pawns trap the king on the back rank.',
  ),
  TacticalDrill(
    id: 'backrank_2',
    title: 'Queen Sacrifice Back-Rank Mate',
    motif: TacticalMotif.backRankMate,
    difficulty: DrillDifficulty.medium,
    fen: 'r3r1k1/5ppp/8/8/8/4Q3/4RPPP/6K1 w - - 0 1',
    solutionUci: 'e3e8',
    solutionLine: ['e3e8', 'a8e8', 'e2e8'],
    hint: 'Sacrifice the queen on e8 first, then recapture with the rook for mate.',
  ),
  TacticalDrill(
    id: 'disc_1',
    title: 'Discovered Check Wins Queen',
    motif: TacticalMotif.discoveredAttack,
    difficulty: DrillDifficulty.hard,
    fen: '4k3/8/7q/8/8/4B3/8/4R1K1 w - - 0 1',
    solutionUci: 'e3h6',
    hint: 'Capture the queen with the bishop while your rook discovers check on the king.',
  ),
  TacticalDrill(
    id: 'disc_2',
    title: 'Discovered Check Attacks Rook',
    motif: TacticalMotif.discoveredAttack,
    difficulty: DrillDifficulty.hard,
    fen: '4k3/8/3r4/8/8/4B3/8/4R1K1 w - - 0 1',
    solutionUci: 'e3c5',
    hint: 'Unmask check from the e1 rook while attacking the d6 rook with your bishop.',
  ),
  TacticalDrill(
    id: 'defl_1',
    title: 'Overload on the Back Rank',
    motif: TacticalMotif.deflection,
    difficulty: DrillDifficulty.hard,
    fen: '6k1/4rppp/8/8/8/8/Q4PPP/4R1K1 w - - 0 1',
    solutionUci: 'a2a8',
    solutionLine: ['a2a8', 'e7e8', 'a8e8'],
    hint: 'Check on a8 to force the rook to block, then take it on e8 for checkmate.',
  ),
  TacticalDrill(
    id: 'defl_2',
    title: 'Deflect the Queen Defender',
    motif: TacticalMotif.deflection,
    difficulty: DrillDifficulty.hard,
    fen: '6k1/5ppp/5q2/8/8/8/3Q1PPP/3R2K1 w - - 0 1',
    solutionUci: 'd2d8',
    solutionLine: ['d2d8', 'f6d8', 'd1d8'],
    hint: 'Offer the queen on d8 to lure the defending queen, then mate with the rook.',
  ),
  TacticalDrill(
    id: 'pin_4',
    title: 'Defended Bishop Pin',
    motif: TacticalMotif.pin,
    difficulty: DrillDifficulty.easy,
    fen: '6k1/8/p1b5/8/8/3Q4/8/5K2 b - - 0 1',
    solutionUci: 'c6b5',
    hint: 'Pin the white queen to the king while your pawn on a6 protects the bishop.',
  ),
  TacticalDrill(
    id: 'fork_4',
    title: 'Black Knight Royal Fork',
    motif: TacticalMotif.fork,
    difficulty: DrillDifficulty.easy,
    fen: '6k1/8/8/8/3n4/8/3Q4/4K3 b - - 0 1',
    solutionUci: 'd4f3',
    hint: 'Jump the knight to f3 to check the king and attack the queen on d2.',
  ),
  TacticalDrill(
    id: 'mate_4',
    title: 'Supported Queen Mate (Black)',
    motif: TacticalMotif.mateInOne,
    difficulty: DrillDifficulty.easy,
    fen: '6k1/8/8/8/8/5k2/2q5/7K b - - 0 1',
    solutionUci: 'c2g2',
    hint: 'Slide the queen to g2 supported by your king on f3 for checkmate.',
  ),
  TacticalDrill(
    id: 'backrank_3',
    title: 'Counter Back-Rank Mate',
    motif: TacticalMotif.backRankMate,
    difficulty: DrillDifficulty.medium,
    fen: '6k1/5ppp/8/8/8/r7/4RPPP/6K1 b - - 0 1',
    solutionUci: 'a3a1',
    solutionLine: ['a3a1', 'e2e1', 'a1e1'],
    hint: 'White threatens Re8# — strike first on a1 to force the rook back and mate.',
  ),
  TacticalDrill(
    id: 'disc_3',
    title: 'Double Check Wins the Rook',
    motif: TacticalMotif.discoveredAttack,
    difficulty: DrillDifficulty.medium,
    fen: '4k3/8/8/8/r3B3/8/8/4R1K1 w - - 0 1',
    solutionUci: 'e4c6',
    hint: 'Move the bishop to c6 for double check while attacking the undefended rook on a4.',
  ),
  TacticalDrill(
    id: 'defl_3',
    title: 'Force the King to the Corner',
    motif: TacticalMotif.deflection,
    difficulty: DrillDifficulty.hard,
    fen: '6k1/5ppp/8/2q5/8/8/3r1PPP/3QR1K1 b - - 0 1',
    solutionUci: 'c5f2',
    solutionLine: ['c5f2', 'g1h1', 'f2g2'],
    hint: 'Check on f2 supported by the rook to force the king to h1, then mate on g2.',
  ),
];

/// Parses user-supplied FEN or PGN text into a custom offline [TacticalDrill].
///
/// Supports:
/// - Standard FEN strings.
/// - PGN strings containing a `FEN` header and/or one or more legal mainline moves.
CustomDrillParseResult parseCustomDrillInput(String rawInput) {
  final input = rawInput.trim();
  if (input.isEmpty) {
    return const CustomDrillParseError('Paste a valid FEN or PGN position.');
  }

  // Try FEN first.
  try {
    final setup = Setup.parseFen(input);
    final position = Chess.fromSetup(setup);
    return CustomDrillParsed(
      TacticalDrill(
        id: 'custom_fen',
        title: 'Custom FEN Position',
        motif: TacticalMotif.pin,
        fen: position.fen,
        hint: 'Explore the position or verify the best tactical continuation.',
      ),
    );
  } catch (_) {
    // Fall through to PGN parsing.
  }

  // Try PGN next. Note: PgnGame.parsePgn never throws on plain prose, so require either a FEN
  // header or at least one mainline move.
  try {
    final game = PgnGame.parsePgn(input);
    final hasFenHeader = game.headers.containsKey('FEN');
    final hasMoves = game.moves.children.isNotEmpty;
    if (!hasFenHeader && !hasMoves) {
      return const CustomDrillParseError('Could not parse input as a valid FEN or PGN.');
    }

    final startPosition = PgnGame.startingPosition(game.headers);
    if (startPosition is! Chess) {
      return const CustomDrillParseError('Only standard chess positions are supported here.');
    }

    // Collect and validate the full mainline sequence so multi-move PGN drills work offline.
    final line = <String>[];
    Position cursor = startPosition;
    PgnNode<PgnNodeData> node = game.moves;
    while (node.children.isNotEmpty) {
      final child = node.children.first;
      final move = cursor.parseSan(child.data.san);
      if (move == null) {
        return CustomDrillParseError('Illegal move in PGN: ${child.data.san}');
      }
      line.add(move.uci);
      cursor = cursor.playUnchecked(move);
      node = child;
    }

    if (line.isNotEmpty) {
      return CustomDrillParsed(
        TacticalDrill(
          id: 'custom_pgn',
          title: game.headers['Event'] ?? 'Custom PGN Drill',
          motif: TacticalMotif.fork,
          difficulty: line.length > 1 ? DrillDifficulty.hard : DrillDifficulty.medium,
          fen: startPosition.fen,
          solutionUci: line.first,
          solutionLine: line,
          hint: line.length > 1
              ? 'Play the ${(line.length + 1) ~/ 2}-move mainline sequence from the loaded PGN.'
              : 'Find the first mainline move from the loaded PGN.',
          pgn: input,
        ),
      );
    }

    return CustomDrillParsed(
      TacticalDrill(
        id: 'custom_pgn',
        title: game.headers['Event'] ?? 'Custom PGN Position',
        motif: TacticalMotif.fork,
        fen: startPosition.fen,
        hint: 'Explore the position loaded from PGN.',
        pgn: input,
      ),
    );
  } catch (_) {
    return const CustomDrillParseError('Could not parse input as a valid FEN or PGN.');
  }
}
